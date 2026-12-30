-- =====================================================================
-- OPERACIONAL: COMPRA VAI PRIMEIRO AO FINANCEIRO, DEPOIS À APROVAÇÃO DA DANIELA, E VOLTA PARA COMPRAR (30/12/2026)
-- Rodar UMA vez no SQL Editor do Supabase. Pode rodar de novo (idempotente). Nada é apagado.
-- Precisa de: operacional.sql, operacional_opcoes_pedido.sql e uniforme_pedidos_lote.sql (já rodados).
--
-- Caminho novo (só quando a aprovação está LIGADA nas Configurações do Operacional):
--   1) Operacional monta e cota o pedido e clica "Enviar ao Financeiro".
--   2) Financeiro analisa, cota e clica "Enviar para aprovação" (a Clara avisa a Daniela, como hoje).
--   3) Daniela aprova ou reprova no Operacional ou pelo botão da Clara (como hoje).
--   4) Aprovado: volta para o Financeiro, que só então consegue comprar. Reprovado: encerra e avisa quem pediu.
--   O banco TRAVA: o Financeiro não consegue marcar "comprado" sem a aprovação.
--   Pedidos já aprovados antes desta mudança continuam como eram (não passam pela trava).
--
-- PRA DESFAZER (só o que este arquivo criou):
--   drop trigger if exists op_registro_decisao_aprovacao on public.op_registros;
--   drop function if exists public.op_registro_decisao_aprovacao();
--   drop function if exists public.op_pedir_aprovacao(uuid);
--   (e rodar de novo o operacional_opcoes_pedido.sql para voltar o envio ao Financeiro de antes)
-- =====================================================================

-- 1) Trava de compra: mensagem certa para cada tipo (uniforme continua igual)
create or replace function public.compras_pedidos_gate_aprovacao()
returns trigger language plpgsql security definer set search_path = public as $$
begin
    if new.exige_aprovacao is null and old.exige_aprovacao is null then
        return new;   -- pedidos comuns: nada muda
    end if;
    if (new.exige_aprovacao is distinct from old.exige_aprovacao
        or new.aprovacao_status is distinct from old.aprovacao_status
        or new.aprovacao_valor is distinct from old.aprovacao_valor)
       and coalesce(current_setting('app.uniforme_lote', true), '') <> 'on' then
        raise exception 'A aprovação deste pedido só muda pelo fluxo de aprovação.';
    end if;
    if new.exige_aprovacao is not null and new.status = 'comprado' and old.status is distinct from 'comprado'
       and coalesce(new.aprovacao_status, '') <> 'aprovado' then
        if new.exige_aprovacao = 'operacional' then
            raise exception 'Este pedido do Operacional ainda não foi aprovado. Use "Enviar para aprovação" e espere a decisão.';
        end if;
        raise exception 'Este pedido de uniforme ainda não foi aprovado. Envie para aprovação e espere a decisão.';
    end if;
    return new;
end;
$$;

-- 2) Envio do Operacional ao Financeiro (versão do operacional_opcoes_pedido.sql, SEM exigir aprovação antes;
--    quando a aprovação está ligada e o pedido ainda não foi aprovado, o pedido nasce com a trava)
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
    v_ch     jsonb;
    v_op_k   int := 0;
    v_gate   boolean := false;
begin
    -- usuário do sistema com acesso ao Operacional OU a Clara (service_role) enviando um pedido aprovado pelo WhatsApp
    if not (public.eh_admin_operacional() or coalesce(auth.jwt()->>'role', current_setting('request.jwt.claim.role', true), '') = 'service_role') then
        raise exception 'Sem permissão';
    end if;
    select * into r from public.op_registros where id = p_registro and colecao = 'compras';
    if not found then raise exception 'Pedido não encontrado'; end if;
    -- já enviado antes: devolve o mesmo pedido (não duplica)
    if coalesce(r.dados->>'pedido_id', '') <> '' then return (r.dados->>'pedido_id')::uuid; end if;
    select dados into cfg from public.op_registros where colecao = 'config' limit 1;
    -- NOVO FLUXO: com a aprovação ligada, o pedido vai PRIMEIRO ao Financeiro (que cota) e só depois à aprovação.
    -- v_gate = pedido ainda não aprovado: o Financeiro fica impedido de comprar até a aprovação.
    v_gate := coalesce((cfg->>'aprovacao')::boolean, false) and coalesce(r.dados->>'aprovadoEm', '') = '';
    if jsonb_array_length(coalesce(r.dados->'itens', '[]'::jsonb)) = 0 then raise exception 'Pedido sem itens'; end if;

    select empresa into v_empresa from public.unidades_oficiais where nome = r.dados->>'unidade' limit 1;

    if coalesce(r.dados->>'setor', '') <> '' then v_obs := v_obs || 'Setor: ' || (r.dados->>'setor') || '. '; end if;
    v_obs := v_obs || 'Urgência: ' || coalesce(nullif(r.dados->>'urgencia', ''), 'Média') || '. ';
    if coalesce(r.dados->>'prazo', '') <> '' then v_obs := v_obs || 'Prazo: ' || (r.dados->>'prazo') || '. '; end if;
    v_obs := v_obs || 'Origem: Operacional. ';
    if v_gate then v_obs := v_obs || 'Fluxo: o Financeiro cota e envia para a aprovação da Diretoria; só depois compra. '; end if;
    if coalesce(r.dados->>'aprovadoPor', '') <> '' then
        v_obs := v_obs || 'Aprovado por: ' || (r.dados->>'aprovadoPor')
              || case when coalesce(r.dados->>'aprovadoEm', '') <> ''
                      then ' em ' || regexp_replace(r.dados->>'aprovadoEm', '^(\d{4})-(\d{2})-(\d{2}).*$', '\3/\2/\1') else '' end || '. ';
    end if;
    if coalesce(r.dados->>'cotacaoId', '') <> '' then
        v_obs := v_obs || 'Já cotado no Operacional (fornecedores e preços escolhidos vieram preenchidos). ';
    end if;
    if coalesce(r.dados->>'modo', '') ilike 'Eu %' and jsonb_array_length(coalesce(r.dados->'opcoes', '[]'::jsonb)) = 0 and jsonb_array_length(coalesce(r.dados->'cotacoes', '[]'::jsonb)) > 0 then
        v_obs := v_obs || 'Cotações feitas pelo solicitante: ';
        for v_cot in select * from jsonb_array_elements(r.dados->'cotacoes') loop
            v_obs := v_obs || coalesce(v_cot->>'forn', '?') || ' R$ ' || coalesce(v_cot->>'valor', '?')
                  || case when (v_cot->>'esc') = 'true' then ' (escolhida)' else '' end
                  || case when coalesce(v_cot->>'link', '') <> '' then ' ' || (v_cot->>'link') else '' end || '; ';
        end loop;
    end if;
    if jsonb_array_length(coalesce(r.dados->'opcoes', '[]'::jsonb)) > 0 then
        v_obs := v_obs || 'Link e valores informados pelo Operacional (a opção escolhida veio preenchida; as outras estão no quadro de opções do pedido). ';
    elsif coalesce(r.dados->>'cotacaoId', '') = '' and not (coalesce(r.dados->>'modo', '') ilike 'Eu %' and jsonb_array_length(coalesce(r.dados->'cotacoes', '[]'::jsonb)) > 0) then
        v_obs := v_obs || 'Cotação: a cargo do Financeiro.';
    end if;

    insert into public.compras_pedidos (gestor_id, gestor_nome, empresa, unidade, observacao, status)
    values (coalesce(r.criado_por, auth.uid()), coalesce(nullif(r.dados->>'solicitante', ''), 'Operacional'), v_empresa,
            r.dados->>'unidade', v_obs, 'enviado')
    returning id into v_ped;

    -- trava de compra: precisa da aprovação antes de marcar como comprado (se a coluna não existir, o envio falha de propósito)
    if v_gate then
        perform set_config('app.uniforme_lote', 'on', true);
        update public.compras_pedidos set exige_aprovacao = 'operacional' where id = v_ped;
    end if;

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

        -- modo "Tenho link ou valores": a opção escolhida do item vira fornecedor/valor do pedido
        if v_cotid is null and jsonb_array_length(coalesce(r.dados->'opcoes', '[]'::jsonb)) > 0 then
            begin
                select o into v_ch from jsonb_array_elements(r.dados->'opcoes') o
                 where (o->>'idx')::int = v_op_k and coalesce((o->>'esc')::boolean, false) limit 1;
                if v_ch is not null and coalesce((v_ch->>'valor')::numeric, 0) > 0 then
                    insert into public.compras_pedido_valores (item_id, pedido_id, produto_escolhido, fornecedor, medida, valor_unitario, valor_total, origem, escolhido_por)
                    values (v_item, v_ped, coalesce(nullif(v_ch->>'desc', ''), v_it->>'nome'),
                            case when (v_ch->>'tipo') = 'ml' then 'Mercado Livre' else nullif(v_ch->>'forn', '') end,
                            'Unidade', (v_ch->>'valor')::numeric,
                            (v_ch->>'valor')::numeric * greatest(coalesce((v_it->>'qtd')::numeric, 1), 0.0001),
                            'manual', 'Operacional')
                    on conflict (item_id) do nothing;
                end if;
            exception when others then
                raise warning 'op_enviar_ao_financeiro: opção escolhida não carregada (%)', sqlerrm;
            end;
        end if;
        v_op_k := v_op_k + 1;
    end loop;

    -- guarda todas as opções (com a escolhida marcada) para o Financeiro comparar
    if jsonb_array_length(coalesce(r.dados->'opcoes', '[]'::jsonb)) > 0 then
        begin
            update public.compras_pedidos set cotacao_opcoes = r.dados->'opcoes' where id = v_ped;
        exception when others then
            raise warning 'op_enviar_ao_financeiro: opções não guardadas (%)', sqlerrm;
        end;
    end if;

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
grant execute on function public.op_enviar_ao_financeiro(uuid) to service_role;

-- 3) Financeiro fechou a análise e pede a aprovação da Daniela. O total é calculado AQUI, não pela tela.
create or replace function public.op_pedir_aprovacao(p_compra uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
    v_c public.compras_pedidos; v_total numeric; v_itens int; v_vals int; v_reg uuid; v_ja boolean := false;
begin
    if not public.eh_usuario_financeiro() then raise exception 'Só o Financeiro envia para a aprovação.'; end if;
    select * into v_c from public.compras_pedidos where id = p_compra for update;
    if not found or v_c.exige_aprovacao is distinct from 'operacional' then raise exception 'Este pedido não precisa da aprovação do Operacional.'; end if;
    if v_c.status in ('comprado','recusado','cancelado') then raise exception 'Este pedido já foi encerrado.'; end if;
    if v_c.aprovacao_status = 'aprovado' then raise exception 'Este pedido já foi aprovado.'; end if;
    if v_c.aprovacao_status = 'recusado' then raise exception 'Este pedido foi reprovado.'; end if;
    select id into v_reg from public.op_registros where colecao = 'compras' and dados->>'pedido_id' = p_compra::text limit 1;
    if v_reg is null then raise exception 'Não achei o pedido no Operacional.'; end if;
    if v_c.aprovacao_status = 'aguardando' then
        v_ja := true; v_total := v_c.aprovacao_valor;     -- já enviado: só devolve para a Clara avisar de novo
    else
        select count(*) into v_itens from public.compras_pedido_itens where pedido_id = p_compra;
        select count(*), coalesce(sum(valor_total), 0) into v_vals, v_total from public.compras_pedido_valores where pedido_id = p_compra;
        if v_vals < v_itens or v_total <= 0 then raise exception 'Faltam preços: informe o valor de todos os itens antes de enviar para a aprovação.'; end if;
        perform set_config('app.uniforme_lote', 'on', true);
        update public.compras_pedidos set aprovacao_status = 'aguardando', aprovacao_valor = v_total, aprovacao_motivo = null where id = p_compra;
        update public.op_registros
           set dados = (dados - 'avisoClara' - 'aprovadoEm' - 'aprovadoPor')
                       || jsonb_build_object('status', 'Aguardando aprovação',
                                             'envioAprov', to_char(now() at time zone 'America/Sao_Paulo', 'YYYY-MM-DD'),
                                             'aprovadoEm', '', 'aprovadoPor', '', 'valorFinanceiro', v_total)
         where id = v_reg;
    end if;
    return jsonb_build_object('registro_id', v_reg, 'total', v_total, 'ja_enviado', v_ja);
end;
$$;
revoke all on function public.op_pedir_aprovacao(uuid) from public, anon;
grant execute on function public.op_pedir_aprovacao(uuid) to authenticated;

-- 4) Daniela decide (no Operacional OU pelo botão da Clara): a decisão vai para o pedido do Financeiro
create or replace function public.op_registro_decisao_aprovacao()
returns trigger language plpgsql security definer set search_path = public as $$
declare
    v_ped uuid; v_c public.compras_pedidos; v_st text := new.dados->>'status'; v_nome text; v_mot text;
begin
    if new.colecao <> 'compras' then return new; end if;
    if coalesce(old.dados->>'status', '') <> 'Aguardando aprovação' then return new; end if;
    if v_st not in ('Aprovado', 'Enviado ao Financeiro', 'Reprovada') then return new; end if;
    begin v_ped := nullif(new.dados->>'pedido_id', '')::uuid; exception when others then return new; end;
    if v_ped is null then return new; end if;
    select * into v_c from public.compras_pedidos where id = v_ped for update;
    if not found or coalesce(to_jsonb(v_c)->>'exige_aprovacao', '') <> 'operacional'
       or coalesce(to_jsonb(v_c)->>'aprovacao_status', '') <> 'aguardando' then
        return new;
    end if;
    v_nome := coalesce(nullif(new.dados->>'aprovadoPor', ''), nullif(new.dados->>'decididoPor', ''), '');
    perform set_config('app.uniforme_lote', 'on', true);
    if v_st = 'Reprovada' then
        v_mot := coalesce(nullif(btrim(new.dados->>'motivoReprov'), ''), 'sem motivo informado');
        update public.compras_pedidos
           set aprovacao_status = 'recusado', aprovacao_por = v_nome, aprovacao_em = now(), aprovacao_motivo = v_mot,
               status = 'recusado', motivo_recusa = 'Reprovado na aprovação: ' || v_mot, etapa = null,
               decidido_por = v_nome, decidido_em = now()
         where id = v_ped;
        begin
            update public.cotacoes set status = 'encerrada' where pedido_compra_id = v_ped and status is distinct from 'encerrada';
        exception when others then null;
        end;
    else
        update public.compras_pedidos set aprovacao_status = 'aprovado', aprovacao_por = v_nome, aprovacao_em = now() where id = v_ped;
    end if;
    return new;
end;
$$;
drop trigger if exists op_registro_decisao_aprovacao on public.op_registros;
create trigger op_registro_decisao_aprovacao after update on public.op_registros
for each row when (old.dados->>'status' is distinct from new.dados->>'status')
execute function public.op_registro_decisao_aprovacao();
