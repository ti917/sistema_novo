-- =====================================================================
-- OPERACIONAL (operacional.html) — 16/12/2026
-- Rodar UMA vez no SQL Editor do Supabase. Pode rodar de novo (idempotente). Só cria coisas NOVAS.
--
-- O que cria:
--   op_registros                 uma tabela só, guarda compras, manutenções, retornos, tarefas, projetos,
--                                uniformes, crachás, postos (colaboradores em contrato) e a configuração
--   eh_admin_operacional()       quem pode usar: perfil Admin ou o Super Admin
--   op_enviar_ao_financeiro(id)  cria o pedido na fila do Suprimentos (compras_pedidos) a partir do pedido
--                                do Operacional. Se a aprovação estiver LIGADA e o pedido não foi aprovado, recusa.
--
-- Configuração da aprovação (ligar/desligar e quem aprova) só o Super Admin altera.
--
-- PRA DESFAZER: drop function if exists public.op_enviar_ao_financeiro(uuid);
--               drop table if exists public.op_registros cascade;
-- =====================================================================

create table if not exists public.op_registros (
    id            uuid primary key default gen_random_uuid(),
    colecao       text not null,
    dados         jsonb not null default '{}'::jsonb,
    unidade       text,
    criado_por    uuid default auth.uid(),
    criado_em     timestamptz not null default now(),
    atualizado_em timestamptz not null default now()
);
create index if not exists op_registros_colecao_idx on public.op_registros (colecao);
create index if not exists op_registros_unidade_idx on public.op_registros (unidade);
alter table public.op_registros enable row level security;

create or replace function public.eh_admin_operacional()
returns boolean language sql stable security definer set search_path = public as $$
    select exists (select 1 from public.perfis p
                   where p.id = auth.uid()
                     and (p.perfil = 'Admin' or p.id = 'fa338e33-18c9-467e-bf3e-34880fd9324e'
                          or coalesce(p.permissoes->>'operacional_liberado','') = 'true'))
$$;
revoke all on function public.eh_admin_operacional() from public, anon;
grant execute on function public.eh_admin_operacional() to authenticated;

drop policy if exists op_reg_select on public.op_registros;
create policy op_reg_select on public.op_registros for select to authenticated
    using (public.eh_admin_operacional());

drop policy if exists op_reg_insert on public.op_registros;
create policy op_reg_insert on public.op_registros for insert to authenticated
    with check ((colecao <> 'config' and public.eh_admin_operacional())
             or (colecao = 'config' and auth.uid() = 'fa338e33-18c9-467e-bf3e-34880fd9324e'));

drop policy if exists op_reg_update on public.op_registros;
create policy op_reg_update on public.op_registros for update to authenticated
    using ((colecao <> 'config' and public.eh_admin_operacional())
        or (colecao = 'config' and auth.uid() = 'fa338e33-18c9-467e-bf3e-34880fd9324e'))
    with check ((colecao <> 'config' and public.eh_admin_operacional())
             or (colecao = 'config' and auth.uid() = 'fa338e33-18c9-467e-bf3e-34880fd9324e'));

drop policy if exists op_reg_delete on public.op_registros;
create policy op_reg_delete on public.op_registros for delete to authenticated
    using (colecao <> 'config' and public.eh_admin_operacional());

-- Envia o pedido de compra do Operacional para a fila do Suprimentos (mesma fila do "Pedir Compras" do RH)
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
    if coalesce(r.dados->>'modo', '') ilike 'Eu %' and jsonb_array_length(coalesce(r.dados->'cotacoes', '[]'::jsonb)) > 0 then
        v_obs := v_obs || 'Cotações feitas pelo solicitante: ';
        for v_cot in select * from jsonb_array_elements(r.dados->'cotacoes') loop
            v_obs := v_obs || coalesce(v_cot->>'forn', '?') || ' R$ ' || coalesce(v_cot->>'valor', '?')
                  || case when (v_cot->>'esc') = 'true' then ' (escolhida)' else '' end
                  || case when coalesce(v_cot->>'link', '') <> '' then ' ' || (v_cot->>'link') else '' end || '; ';
        end loop;
    else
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

    for v_it in select * from jsonb_array_elements(r.dados->'itens') loop
        insert into public.compras_pedido_itens (pedido_id, catalogo_id, produto_nome, unidade_pedido, quantidade)
        values (v_ped, null, v_it->>'nome', 'Unidade(s)', greatest(coalesce((v_it->>'qtd')::numeric, 1), 0.0001));
    end loop;

    return v_ped;
end $$;
revoke all on function public.op_enviar_ao_financeiro(uuid) from public, anon;
grant execute on function public.op_enviar_ao_financeiro(uuid) to authenticated;
