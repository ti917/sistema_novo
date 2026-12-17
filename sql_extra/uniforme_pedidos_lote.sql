-- =====================================================================
-- UNIFORME: PEDIDO EM LOTE (vários colaboradores) -> FINANCEIRO COTA -> APROVAÇÃO COM VALOR -> COMPRA (17/12/2026)
-- Rodar UMA vez no SQL Editor do Supabase, DEPOIS de uniforme_pedidos_fluxo.sql e uniforme_pedidos_clara.sql.
-- Pode rodar de novo (idempotente). NADA é apagado e nenhum dado existente muda.
--
-- Como fica o caminho de um pedido NOVO:
--   1) O gestor monta o pedido com vários colaboradores (tamanho, quantidade e motivo de cada um) e envia.
--   2) Cai no Financeiro como UM pedido de compra só, com as quantidades SOMADAS por peça e tamanho (sem nome de pessoa) e a unidade.
--   3) O Financeiro cota. Quando o valor está fechado, clica "Enviar para aprovação" (só aí a Clara avisa quem aprova, com o total).
--   4) Quem aprova decide o pedido INTEIRO. Aprovado => o Financeiro libera "Dar OK e enviar pedidos". Recusado => encerra.
--   5) Chegou => o gestor confirma; a entrega com recibo continua uma por colaborador.
--   O banco TRAVA: o Financeiro não consegue marcar a compra como feita sem a aprovação (nem mexer na aprovação por fora).
--   Pedidos antigos (sem lote) continuam funcionando como antes.
--
-- PRA DESFAZER (só o que este arquivo criou):
--   drop trigger if exists trg_compras_pedidos_gate_aprovacao on public.compras_pedidos;
--   drop function if exists public.compras_pedidos_gate_aprovacao();
--   drop function if exists public.uniforme_lote_enviar(jsonb);
--   drop function if exists public.uniforme_lote_pedir_aprovacao(uuid);
--   drop function if exists public.uniforme_lote_decidir(uuid, text, text);
--   drop function if exists public.uniforme_lote_decidir_clara(uuid, uuid, text, text);
--   drop function if exists public.uniforme_lote_cancelar(uuid);
--   alter table public.uniforme_pedidos drop column if exists lote_id;
--   alter table public.compras_pedidos drop column if exists exige_aprovacao, drop column if exists aprovacao_status,
--       drop column if exists aprovacao_valor, drop column if exists aprovacao_por, drop column if exists aprovacao_em, drop column if exists aprovacao_motivo;
--   (e rodar de novo o uniforme_pedidos_clara.sql para voltar a trava sem as regras do lote)
-- =====================================================================

-- 1) Colunas novas
alter table public.uniforme_pedidos add column if not exists lote_id uuid;
create index if not exists uniforme_pedidos_lote_idx on public.uniforme_pedidos (lote_id);
alter table public.compras_pedidos add column if not exists exige_aprovacao text;      -- 'uniforme' = só compra depois da aprovação
alter table public.compras_pedidos add column if not exists aprovacao_status text;     -- null | 'aguardando' | 'aprovado' | 'recusado'
alter table public.compras_pedidos add column if not exists aprovacao_valor numeric;   -- total que o aprovador viu
alter table public.compras_pedidos add column if not exists aprovacao_por text;
alter table public.compras_pedidos add column if not exists aprovacao_em timestamptz;
alter table public.compras_pedidos add column if not exists aprovacao_motivo text;

-- 2) Trava: aprovar/recusar só quem está na lista; marcar "chegou" só em pedido ligado à compra já comprada.
create or replace function public.uniforme_pedidos_guard()
returns trigger language plpgsql security definer set search_path = public
as $$
declare
    v_admin boolean;
begin
    select exists (select 1 from public.perfis p where p.id = public.uniforme_uid() and p.perfil = 'Admin') into v_admin;

    if old.status in ('entregue','cancelado','recusado') and new.status is distinct from old.status then
        raise exception 'Este pedido já foi finalizado (%) e não pode mudar de situação.', old.status;
    end if;

    if old.status = 'pendente' and new.status in ('aprovado','recusado') and not public.uniforme_pode_aprovar() then
        raise exception 'Você não está na lista de quem aprova pedidos de uniforme.';
    end if;

    if not v_admin then
        if new.colaborador_id is distinct from old.colaborador_id
           or new.itens is distinct from old.itens
           or new.tamanhos is distinct from old.tamanhos
           or new.gestor_id is distinct from old.gestor_id
           or new.compra_pedido_id is distinct from old.compra_pedido_id then
            raise exception 'Só o RH pode alterar os dados do pedido.';
        end if;
        if new.status is distinct from old.status
           and not ((old.status = 'pendente' and new.status = 'cancelado')
                 or (old.status = 'aprovado' and new.status = 'entregue')) then
            raise exception 'Você não tem permissão para mudar este pedido de % para %.', old.status, new.status;
        end if;
    end if;

    -- Pedido em LOTE: só é decidido depois que o Financeiro fechou a cotação e pediu a aprovação (compra com o mesmo resultado)
    if new.lote_id is not null and old.status = 'pendente' and new.status in ('aprovado','recusado') then
        if not exists (select 1 from public.compras_pedidos c where c.id = new.compra_pedido_id and c.aprovacao_status = new.status) then
            raise exception 'Este pedido de uniforme só é decidido depois que o Financeiro fecha a cotação.';
        end if;
    end if;
    -- Pedido em LOTE: cancela o pedido inteiro (função uniforme_lote_cancelar), não uma pessoa só
    if new.lote_id is not null and old.status = 'pendente' and new.status = 'cancelado'
       and coalesce(current_setting('app.uniforme_lote', true), '') <> 'on' then
        raise exception 'Cancele o pedido inteiro (todos os colaboradores do pedido).';
    end if;

    if new.chegou_em is distinct from old.chegou_em and new.chegou_em is not null then
        if new.compra_pedido_id is not null and not exists (
            select 1 from public.compras_pedidos c where c.id = new.compra_pedido_id and c.status = 'comprado') then
            raise exception 'O Financeiro ainda não marcou este pedido como comprado.';
        end if;
    end if;
    return new;
end;
$$;



-- 3) Trava na COMPRA: pedido de uniforme não vira "comprado" sem aprovação, e a aprovação só muda pelas funções abaixo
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
        raise exception 'A aprovação do uniforme só muda pelo fluxo de aprovação.';
    end if;
    if new.exige_aprovacao is not null and new.status = 'comprado' and old.status is distinct from 'comprado'
       and coalesce(new.aprovacao_status, '') <> 'aprovado' then
        raise exception 'Este pedido de uniforme ainda não foi aprovado. Envie para aprovação e espere a decisão.';
    end if;
    return new;
end;
$$;
drop trigger if exists trg_compras_pedidos_gate_aprovacao on public.compras_pedidos;
create trigger trg_compras_pedidos_gate_aprovacao before update on public.compras_pedidos
for each row execute function public.compras_pedidos_gate_aprovacao();

-- 4) Gestor/RH envia o pedido com vários colaboradores.
--    p_linhas = [{"colaborador_id":"...","itens":{"camisa":2,"calca":1,"sapato":1,"agasalho":0},"tamanhos":{"camisa":"M","calca":"42","sapato":"40","agasalho":""},"motivo":"...","observacao":"..."}]
create or replace function public.uniforme_lote_enviar(p_linhas jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
    v_uid uuid := auth.uid();
    v_gest text; v_perfil text;
    v_lote uuid := gen_random_uuid();
    v_compra uuid;
    v_l jsonb; v_c record; v_unidade text; v_empresa text; v_n int := 0; v_k text; v_q numeric;
    v_it record; v_txt text; v_vistos uuid[] := '{}';
begin
    if v_uid is null then raise exception 'Faça login novamente.'; end if;
    select nome, perfil into v_gest, v_perfil from public.perfis where id = v_uid;
    if v_perfil not in ('Gestor','Admin') then raise exception 'Só gestor ou RH pede uniforme.'; end if;
    if p_linhas is null or jsonb_typeof(p_linhas) <> 'array' or jsonb_array_length(p_linhas) = 0 then raise exception 'Adicione pelo menos 1 colaborador.'; end if;
    if jsonb_array_length(p_linhas) > 60 then raise exception 'Muitos colaboradores no mesmo pedido (máximo 60).'; end if;

    -- confere cada linha
    for v_l in select * from jsonb_array_elements(p_linhas) loop
        select id, nome, unidade, empresa into v_c from public.perfis where id = (v_l ->> 'colaborador_id')::uuid;
        if not found then raise exception 'Colaborador não encontrado.'; end if;
        if v_c.id = any (v_vistos) then raise exception '% está duas vezes no pedido.', v_c.nome; end if;
        v_vistos := v_vistos || v_c.id;
        if v_unidade is null then v_unidade := coalesce(v_c.unidade, ''); v_empresa := coalesce(v_c.empresa, '');
        elsif coalesce(v_c.unidade, '') <> v_unidade then raise exception 'O pedido é de uma unidade só (%). % é de outra unidade.', v_unidade, v_c.nome; end if;
        if exists (select 1 from public.uniforme_pedidos where colaborador_id = v_c.id and status in ('pendente','aprovado')) then
            raise exception 'Já existe um pedido em andamento para %.', v_c.nome;
        end if;
        if coalesce(btrim(v_l ->> 'motivo'), '') = '' then raise exception 'Falta o motivo de %.', v_c.nome; end if;
        if (select coalesce(sum(greatest(coalesce((v_l -> 'itens' ->> k)::numeric, 0), 0)), 0)
              from unnest(array['camisa','calca','sapato','agasalho']) k) <= 0 then
            raise exception 'Marque pelo menos 1 peça para %.', v_c.nome;
        end if;
    end loop;

    -- 1 pedido de compra no Financeiro, com as quantidades SOMADAS por peça e tamanho (sem nome de pessoa)
    insert into public.compras_pedidos (gestor_id, gestor_nome, empresa, unidade, observacao, status, exige_aprovacao)
    values (v_uid, v_gest, v_empresa, v_unidade,
            'UNIFORME — ' || jsonb_array_length(p_linhas) || ' colaborador(es). Depois da cotação, enviar para aprovação antes de comprar.',
            'enviado', 'uniforme')
    returning id into v_compra;

    for v_it in
        select k, upper(btrim(coalesce(l -> 'tamanhos' ->> k, ''))) as tam, sum((l -> 'itens' ->> k)::numeric) as qtd
        from jsonb_array_elements(p_linhas) l cross join unnest(array['camisa','calca','sapato','agasalho']) k
        where coalesce((l -> 'itens' ->> k)::numeric, 0) > 0
        group by 1, 2 order by 1, 2
    loop
        v_txt := 'UNIFORME - ' || case v_it.k when 'camisa' then 'CAMISETA' when 'calca' then 'CALÇA' when 'sapato' then 'SAPATO (PAR)' else 'AGASALHO' end;
        if v_it.tam <> '' then v_txt := v_txt || case when v_it.k = 'sapato' then ' Nº ' else ' TAM ' end || v_it.tam; end if;
        insert into public.compras_pedido_itens (pedido_id, produto_nome, unidade_pedido, quantidade)
        values (v_compra, v_txt, case when v_it.k = 'sapato' then 'Par(es)' else 'Unidade(s)' end, v_it.qtd);
    end loop;

    -- 1 linha por colaborador (guarda quem, tamanhos e motivo), todas no mesmo lote
    for v_l in select * from jsonb_array_elements(p_linhas) loop
        select id, nome, unidade, empresa into v_c from public.perfis where id = (v_l ->> 'colaborador_id')::uuid;
        insert into public.uniforme_pedidos (gestor_id, gestor_nome, colaborador_id, colaborador_nome, unidade, empresa, itens, tamanhos, motivo, observacao, status, lote_id, compra_pedido_id)
        values (v_uid, v_gest, v_c.id, v_c.nome, v_c.unidade, v_c.empresa,
                jsonb_build_object('camisa', coalesce((v_l -> 'itens' ->> 'camisa')::numeric, 0), 'calca', coalesce((v_l -> 'itens' ->> 'calca')::numeric, 0),
                                   'sapato', coalesce((v_l -> 'itens' ->> 'sapato')::numeric, 0), 'agasalho', coalesce((v_l -> 'itens' ->> 'agasalho')::numeric, 0)),
                coalesce(v_l -> 'tamanhos', '{}'::jsonb), btrim(v_l ->> 'motivo'), nullif(btrim(coalesce(v_l ->> 'observacao', '')), ''),
                'pendente', v_lote, v_compra);
        v_n := v_n + 1;
    end loop;
    return jsonb_build_object('lote_id', v_lote, 'compra_id', v_compra, 'n', v_n, 'unidade', v_unidade);
end;
$$;
revoke all on function public.uniforme_lote_enviar(jsonb) from public, anon;
grant execute on function public.uniforme_lote_enviar(jsonb) to authenticated;

-- 5) Financeiro fechou a cotação (todos os itens com preço) e pede a aprovação. O total é calculado AQUI, não pela tela.
create or replace function public.uniforme_lote_pedir_aprovacao(p_compra uuid)
returns numeric language plpgsql security definer set search_path = public as $$
declare v_c public.compras_pedidos; v_total numeric; v_itens int; v_vals int;
begin
    if not public.eh_usuario_financeiro() then raise exception 'Só o Financeiro pede a aprovação.'; end if;
    select * into v_c from public.compras_pedidos where id = p_compra for update;
    if not found or v_c.exige_aprovacao is distinct from 'uniforme' then raise exception 'Este pedido não é de uniforme.'; end if;
    if v_c.status in ('comprado','recusado','cancelado') then raise exception 'Este pedido já foi encerrado.'; end if;
    if v_c.aprovacao_status = 'aprovado' then raise exception 'Este pedido já foi aprovado.'; end if;
    if v_c.aprovacao_status = 'aguardando' then raise exception 'Este pedido já está aguardando a aprovação.'; end if;
    select count(*) into v_itens from public.compras_pedido_itens where pedido_id = p_compra;
    select count(*), coalesce(sum(valor_total), 0) into v_vals, v_total from public.compras_pedido_valores where pedido_id = p_compra;
    if v_vals < v_itens or v_total <= 0 then raise exception 'Faltam preços: escolha o fornecedor de todos os itens antes de pedir a aprovação.'; end if;
    perform set_config('app.uniforme_lote', 'on', true);
    update public.compras_pedidos set aprovacao_status = 'aguardando', aprovacao_valor = v_total, aprovacao_motivo = null where id = p_compra;
    return v_total;
end;
$$;
revoke all on function public.uniforme_lote_pedir_aprovacao(uuid) from public, anon;
grant execute on function public.uniforme_lote_pedir_aprovacao(uuid) to authenticated;

-- 6) Quem aprova decide o pedido INTEIRO (só depois que o Financeiro pediu a aprovação)
create or replace function public.uniforme_lote_decidir(p_lote uuid, p_decisao text, p_motivo text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_nome text; v_compra uuid; v_n int; v_pend int; v_st text; v_uid uuid := public.uniforme_uid();
begin
    if p_decisao not in ('aprovado','recusado') then raise exception 'Decisão inválida.'; end if;
    if not public.uniforme_pode_aprovar() then raise exception 'Você não está na lista de quem aprova pedidos de uniforme.'; end if;
    if p_decisao = 'recusado' and coalesce(btrim(p_motivo), '') = '' then raise exception 'Escreva o motivo da recusa.'; end if;
    select nome into v_nome from public.perfis where id = v_uid;
    select compra_pedido_id into v_compra from public.uniforme_pedidos where lote_id = p_lote limit 1;
    if v_compra is null then raise exception 'Pedido não encontrado.'; end if;
    perform 1 from public.uniforme_pedidos where lote_id = p_lote for update;
    select count(*), count(*) filter (where status = 'pendente') into v_n, v_pend from public.uniforme_pedidos where lote_id = p_lote;
    if v_pend < v_n or v_pend = 0 then raise exception 'Este pedido já foi decidido ou cancelado por outra pessoa.'; end if;
    select aprovacao_status into v_st from public.compras_pedidos where id = v_compra for update;
    if v_st is distinct from 'aguardando' then raise exception 'O Financeiro ainda não terminou a cotação deste pedido.'; end if;

    perform set_config('app.uniforme_lote', 'on', true);
    if p_decisao = 'aprovado' then
        update public.compras_pedidos set aprovacao_status = 'aprovado', aprovacao_por = coalesce(v_nome, ''), aprovacao_em = now() where id = v_compra;
    else
        update public.compras_pedidos set aprovacao_status = 'recusado', aprovacao_por = coalesce(v_nome, ''), aprovacao_em = now(), aprovacao_motivo = btrim(p_motivo),
               status = 'recusado', motivo_recusa = btrim(p_motivo), etapa = null, decidido_por = coalesce(v_nome, ''), decidido_em = now() where id = v_compra;
        update public.cotacoes set status = 'encerrada' where pedido_compra_id = v_compra and status is distinct from 'encerrada';
    end if;
    update public.uniforme_pedidos
       set status = p_decisao, decidido_por = coalesce(v_nome, ''), decidido_em = now(),
           motivo_recusa = case when p_decisao = 'recusado' then btrim(p_motivo) else null end
     where lote_id = p_lote;
    return jsonb_build_object('lote_id', p_lote, 'status', p_decisao, 'n', v_n, 'compra_id', v_compra, 'decidido_por', coalesce(v_nome, ''));
end;
$$;
revoke all on function public.uniforme_lote_decidir(uuid, text, text) from public, anon;
grant execute on function public.uniforme_lote_decidir(uuid, text, text) to authenticated;

-- 7) Mesma decisão, em nome de quem tocou o botão no WhatsApp (só a função da Clara, com a chave de serviço)
create or replace function public.uniforme_lote_decidir_clara(p_lote uuid, p_aprovador uuid, p_decisao text, p_motivo text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
    if p_aprovador is null or not exists (select 1 from public.perfis where id = p_aprovador) then raise exception 'Aprovador não encontrado.'; end if;
    perform set_config('app.uniforme_decisor', p_aprovador::text, true);
    return public.uniforme_lote_decidir(p_lote, p_decisao, p_motivo);
end;
$$;
revoke all on function public.uniforme_lote_decidir_clara(uuid, uuid, text, text) from public, anon, authenticated;
grant execute on function public.uniforme_lote_decidir_clara(uuid, uuid, text, text) to service_role;

-- 8) Cancelar o pedido inteiro (quem pediu ou Admin), enquanto ninguém decidiu
create or replace function public.uniforme_lote_cancelar(p_lote uuid)
returns int language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_compra uuid; v_dono uuid; v_n int; v_adm boolean;
begin
    select gestor_id, compra_pedido_id into v_dono, v_compra from public.uniforme_pedidos where lote_id = p_lote limit 1;
    if v_dono is null then raise exception 'Pedido não encontrado.'; end if;
    select exists (select 1 from public.perfis p where p.id = v_uid and p.perfil = 'Admin') into v_adm;
    if v_dono <> v_uid and not v_adm then raise exception 'Só quem pediu (ou o RH) cancela este pedido.'; end if;
    if exists (select 1 from public.uniforme_pedidos where lote_id = p_lote and status <> 'pendente') then
        raise exception 'Este pedido já foi decidido e não pode mais ser cancelado.';
    end if;
    if exists (select 1 from public.compras_pedidos where id = v_compra and (status = 'comprado' or aprovacao_status = 'aguardando')) then
        raise exception 'O Financeiro já fez ou já pediu a aprovação deste pedido. Fale com o Financeiro.';
    end if;
    perform set_config('app.uniforme_lote', 'on', true);
    update public.uniforme_pedidos set status = 'cancelado' where lote_id = p_lote and status = 'pendente';
    get diagnostics v_n = row_count;
    update public.compras_pedidos set status = 'cancelado', etapa = null where id = v_compra and status in ('enviado','aprovado') and exige_aprovacao = 'uniforme';
    return v_n;
end;
$$;
revoke all on function public.uniforme_lote_cancelar(uuid) from public, anon;
grant execute on function public.uniforme_lote_cancelar(uuid) to authenticated;

-- Conferência (só leitura): devem existir as funções
-- select proname from pg_proc where proname like 'uniforme_lote_%' order by 1;
