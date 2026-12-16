-- =====================================================================
-- OPERACIONAL -> FINANCEIRO: pedido que já foi COTADO no Operacional chega pronto (16/12/2026)
-- Rodar UMA vez no SQL Editor do Supabase. Pode rodar de novo (idempotente).
-- Depende de: operacional.sql, operacional_cotacao.sql e compras_cotacao_fluxo.sql (já rodados).
--
-- O que muda: SÓ substitui a função op_enviar_ao_financeiro (create or replace). Nada é apagado.
--   Se o pedido do Operacional tem cotação com escolha salva, ao enviar ao Financeiro o pedido leva junto:
--     - a cotação ligada ao pedido (cotacoes.pedido_compra_id / compras_pedidos.cotacao_id)
--     - cada item ligado ao item da cotação (cotacao_itens.pedido_item_id)
--     - fornecedor e preço escolhidos por item (compras_pedido_valores), para o Financeiro só conferir e aprovar
--   Se algo disso falhar, o pedido É ENVIADO do mesmo jeito (sem a cotação) e o Financeiro cota como antes.
--   Pedido sem cotação do Operacional: comportamento igual ao de antes.
--
-- PRA DESFAZER: rode de novo o trecho "op_enviar_ao_financeiro" do sql_extra/operacional.sql.
-- =====================================================================

create or replace function public.op_enviar_ao_financeiro(p_registro uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
    r        public.op_registros;
    cfg      jsonb;
    v_ped    uuid;
    v_it     jsonb;
    v_obs    text := '';
    v_cot    jsonb;
    v_empresa text;
    v_cotid  uuid;
    v_item   uuid;
    v_k      int := 0;
    v_ci     record;
    v_win    record;
    v_forn   text;
    v_vu     numeric;
    v_qtd    numeric;
    v_ml     jsonb;
    v_achou  int := 0;
begin
    if not public.eh_admin_operacional() then raise exception 'Sem permissão'; end if;
    select * into r from public.op_registros where id = p_registro and colecao = 'compras';
    if not found then raise exception 'Pedido não encontrado'; end if;
    -- já enviado antes: devolve o mesmo pedido (não duplica)
    if coalesce(r.dados->>'pedido_id', '') <> '' then return (r.dados->>'pedido_id')::uuid; end if;
    select dados into cfg from public.op_registros where colecao = 'config' limit 1;
    if coalesce((cfg->>'aprovacao')::boolean, false) and coalesce(r.dados->>'aprovadoEm', '') = '' then
        raise exception 'Pedido ainda não foi aprovado';
    end if;
    if jsonb_array_length(coalesce(r.dados->'itens', '[]'::jsonb)) = 0 then raise exception 'Pedido sem itens'; end if;

    select empresa into v_empresa from public.unidades_oficiais where nome = r.dados->>'unidade' limit 1;

    if coalesce(r.dados->>'setor', '') <> '' then v_obs := v_obs || 'Setor: ' || (r.dados->>'setor') || '. '; end if;
    v_obs := v_obs || 'Urgência: ' || coalesce(nullif(r.dados->>'urgencia', ''), 'Média') || '. ';
    if coalesce(r.dados->>'prazo', '') <> '' then v_obs := v_obs || 'Prazo: ' || (r.dados->>'prazo') || '. '; end if;
    v_obs := v_obs || 'Origem: Operacional. ';
    if coalesce(r.dados->>'cotacaoId', '') <> '' then
        v_obs := v_obs || 'Já cotado no Operacional (fornecedores e preços escolhidos vieram preenchidos). ';
    end if;
    if coalesce(r.dados->>'modo', '') ilike 'Eu %' and jsonb_array_length(coalesce(r.dados->'cotacoes', '[]'::jsonb)) > 0 then
        v_obs := v_obs || 'Cotações feitas pelo solicitante: ';
        for v_cot in select * from jsonb_array_elements(r.dados->'cotacoes') loop
            v_obs := v_obs || coalesce(v_cot->>'forn', '?') || ' R$ ' || coalesce(v_cot->>'valor', '?')
                  || case when (v_cot->>'esc') = 'true' then ' (escolhida)' else '' end
                  || case when coalesce(v_cot->>'link', '') <> '' then ' ' || (v_cot->>'link') else '' end || '; ';
        end loop;
    elsif coalesce(r.dados->>'cotacaoId', '') = '' then
        v_obs := v_obs || 'Cotação: a cargo do Financeiro.';
    end if;

    insert into public.compras_pedidos (gestor_id, gestor_nome, empresa, unidade, observacao, status)
    values (coalesce(r.criado_por, auth.uid()), coalesce(nullif(r.dados->>'solicitante', ''), 'Operacional'), v_empresa,
            r.dados->>'unidade', v_obs, 'enviado')
    returning id into v_ped;

    -- "motivo da compra" só existe se o SQL compras_variacoes já foi rodado
    begin
        execute 'update public.compras_pedidos set motivo_compra = $1 where id = $2'
            using coalesce(nullif(r.dados->>'motivo', ''), 'Pedido do Operacional'), v_ped;
    exception when undefined_column then null;
    end;

    -- cotação do Operacional (se houver): liga ao pedido
    v_cotid := null;
    begin
        if coalesce(r.dados->>'cotacaoId', '') <> '' then v_cotid := (r.dados->>'cotacaoId')::uuid; end if;
    exception when others then v_cotid := null;
    end;

    for v_it in select * from jsonb_array_elements(r.dados->'itens') loop
        insert into public.compras_pedido_itens (pedido_id, catalogo_id, produto_nome, unidade_pedido, quantidade)
        values (v_ped, null, v_it->>'nome', 'Unidade(s)', greatest(coalesce((v_it->>'qtd')::numeric, 1), 0.0001))
        returning id into v_item;

        -- o Operacional só põe na cotação os itens com nome e quantidade > 0, na mesma ordem
        if v_cotid is not null and coalesce(v_it->>'nome', '') <> '' and coalesce((v_it->>'qtd')::numeric, 0) > 0 then
            begin
                select ci.* into v_ci from public.cotacao_itens ci where ci.cotacao_id = v_cotid and ci.ordem = v_k limit 1;
                if found then
                    update public.cotacao_itens set pedido_item_id = v_item where id = v_ci.id;
                    v_qtd := coalesce(v_ci.quantidade, 0);
                    v_forn := null; v_vu := null;
                    select cv.valor_unitario, c.fornecedor_nome into v_win
                      from public.cotacao_vencedores cv join public.cotacao_convites c on c.id = cv.convite_id
                     where cv.cotacao_id = v_cotid and cv.item_id = v_ci.id limit 1;
                    if found then
                        v_vu := v_win.valor_unitario; v_forn := v_win.fornecedor_nome;
                    else
                        v_ml := r.dados->'ml'->(v_ci.id::text);
                        if v_ml is not null and (r.dados->'escML') @> to_jsonb(v_ci.id::text)
                           and coalesce((v_ml->>'valor')::numeric, 0) > 0 then
                            v_vu := (v_ml->>'valor')::numeric; v_forn := 'Mercado Livre';
                        end if;
                    end if;
                    if v_vu is not null then
                        insert into public.compras_pedido_valores (item_id, pedido_id, produto_escolhido, fornecedor, medida, valor_unitario, valor_total, origem, escolhido_por)
                        values (v_item, v_ped, v_it->>'nome', v_forn, 'Unidade', v_vu, v_vu * v_qtd, 'manual', 'Operacional')
                        on conflict (item_id) do nothing;
                        v_achou := v_achou + 1;
                    end if;
                end if;
            exception when others then
                raise warning 'op_enviar_ao_financeiro: item sem cotação carregada (%)', sqlerrm;
            end;
            v_k := v_k + 1;
        end if;
    end loop;

    if v_cotid is not null then
        begin
            update public.cotacoes set pedido_compra_id = v_ped where id = v_cotid;
            update public.compras_pedidos set cotacao_id = v_cotid where id = v_ped;
        exception when others then
            raise warning 'op_enviar_ao_financeiro: cotação não ligada ao pedido (%)', sqlerrm;
        end;
    end if;

    return v_ped;
end $$;
revoke all on function public.op_enviar_ao_financeiro(uuid) from public, anon;
grant execute on function public.op_enviar_ao_financeiro(uuid) to authenticated;
