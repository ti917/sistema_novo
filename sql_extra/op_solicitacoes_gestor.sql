-- =====================================================================
-- SOLICITAÇÕES DOS GESTORES AO OPERACIONAL — 30/12/2026
-- Rodar UMA vez no SQL Editor do Supabase. Pode rodar de novo (idempotente). Só cria coisas NOVAS,
-- não mexe em nenhuma tabela que já existe.
--
-- O que cria:
--   op_solicitacoes            pedidos que o gestor (ou admin) faz ao Operacional: compra de material,
--                              serviço, equipamento, outros. Cai na aba "Solicitações" do Operacional,
--                              que cota e manda ao Financeiro.
--   trigger de aviso           ao chegar uma solicitação, o sino avisa quem tem acesso ao Operacional;
--                              ao mudar o status, o sino avisa o gestor que pediu.
--
-- Quem vê o quê:
--   gestor/admin   só as solicitações que ele mesmo fez; pode cancelar enquanto estiver "Enviada"
--   Operacional    vê todas e muda o status (quem tem o Operacional liberado, Admin e o Super Admin)
--
-- PRA DESFAZER: drop trigger if exists op_solic_aviso_ins on public.op_solicitacoes;
--               drop trigger if exists op_solic_aviso_upd on public.op_solicitacoes;
--               drop function if exists public.op_solic_aviso_ins();
--               drop function if exists public.op_solic_aviso_upd();
--               drop table if exists public.op_solicitacoes cascade;
-- =====================================================================

create table if not exists public.op_solicitacoes (
    id              uuid primary key default gen_random_uuid(),
    solicitante_id  uuid not null default auth.uid(),
    solicitante_nome text,
    unidade         text,
    empresa         text,
    categoria       text not null default 'Compra de material',
    titulo          text not null,
    descricao       text,
    itens           jsonb not null default '[]'::jsonb,
    urgencia        text not null default 'Média',
    prazo           date,
    status          text not null default 'Enviada',
    resposta        text,
    respondido_por  text,
    compra_id       uuid,
    pedido_id       uuid,
    criado_em       timestamptz not null default now(),
    atualizado_em   timestamptz not null default now()
);
create index if not exists op_solic_solicitante_idx on public.op_solicitacoes (solicitante_id);
create index if not exists op_solic_status_idx on public.op_solicitacoes (status);
alter table public.op_solicitacoes enable row level security;

-- reaproveita eh_admin_operacional() criada no operacional.sql
drop policy if exists op_solic_select on public.op_solicitacoes;
create policy op_solic_select on public.op_solicitacoes for select to authenticated
    using (solicitante_id = auth.uid() or public.eh_admin_operacional());

drop policy if exists op_solic_insert on public.op_solicitacoes;
create policy op_solic_insert on public.op_solicitacoes for insert to authenticated
    with check (solicitante_id = auth.uid() and status = 'Enviada');

drop policy if exists op_solic_update_op on public.op_solicitacoes;
create policy op_solic_update_op on public.op_solicitacoes for update to authenticated
    using (public.eh_admin_operacional()) with check (public.eh_admin_operacional());

-- o gestor só consegue cancelar a própria solicitação enquanto ninguém do Operacional pegou
drop policy if exists op_solic_update_cancela on public.op_solicitacoes;
create policy op_solic_update_cancela on public.op_solicitacoes for update to authenticated
    using (solicitante_id = auth.uid() and status = 'Enviada')
    with check (solicitante_id = auth.uid() and status = 'Cancelada');

-- ---------------------------------------------------------------------
-- Avisos no sino (tabela notificacoes: colaborador_id, nome, unidade, lida, tipo, referencia_id)
-- ---------------------------------------------------------------------
create or replace function public.op_solic_aviso_ins()
returns trigger language plpgsql security definer set search_path = public as $$
begin
    -- UM aviso por pedido: o sino é compartilhado (cada pessoa com acesso ao Operacional vê o mesmo aviso)
    insert into public.notificacoes (colaborador_id, nome, unidade, lida, tipo, referencia_id)
    values (new.solicitante_id,
            left(coalesce(new.titulo, ''), 120) || ' (' || coalesce(new.solicitante_nome, 'gestor') || ')',
            new.unidade, false, 'Operacional_Solicitacao', new.id);
    return new;
exception when others then
    return new;   -- aviso nunca pode impedir o pedido de ser salvo
end $$;

drop trigger if exists op_solic_aviso_ins on public.op_solicitacoes;
--               drop trigger if exists op_solic_aviso_upd on public.op_solicitacoes;
--               drop function if exists public.op_solic_aviso_ins();
--               drop function if exists public.op_solic_aviso_upd();
--               drop table if exists public.op_solicitacoes cascade;
-- =====================================================================

create table if not exists public.op_solicitacoes (
    id              uuid primary key default gen_random_uuid(),
    solicitante_id  uuid not null default auth.uid(),
    solicitante_nome text,
    unidade         text,
    empresa         text,
    categoria       text not null default 'Compra de material',
    titulo          text not null,
    descricao       text,
    itens           jsonb not null default '[]'::jsonb,
    urgencia        text not null default 'Média',
    prazo           date,
    status          text not null default 'Enviada',
    resposta        text,
    respondido_por  text,
    compra_id       uuid,
    pedido_id       uuid,
    criado_em       timestamptz not null default now(),
    atualizado_em   timestamptz not null default now()
);
create index if not exists op_solic_solicitante_idx on public.op_solicitacoes (solicitante_id);
create index if not exists op_solic_status_idx on public.op_solicitacoes (status);
alter table public.op_solicitacoes enable row level security;

-- reaproveita eh_admin_operacional() criada no operacional.sql
drop policy if exists op_solic_select on public.op_solicitacoes;
create policy op_solic_select on public.op_solicitacoes for select to authenticated
    using (solicitante_id = auth.uid() or public.eh_admin_operacional());

drop policy if exists op_solic_insert on public.op_solicitacoes;
create policy op_solic_insert on public.op_solicitacoes for insert to authenticated
    with check (solicitante_id = auth.uid() and status = 'Enviada');

drop policy if exists op_solic_update_op on public.op_solicitacoes;
create policy op_solic_update_op on public.op_solicitacoes for update to authenticated
    using (public.eh_admin_operacional()) with check (public.eh_admin_operacional());

-- o gestor só consegue cancelar a própria solicitação enquanto ninguém do Operacional pegou
drop policy if exists op_solic_update_cancela on public.op_solicitacoes;
create policy op_solic_update_cancela on public.op_solicitacoes for update to authenticated
    using (solicitante_id = auth.uid() and status = 'Enviada')
    with check (solicitante_id = auth.uid() and status = 'Cancelada');

-- ---------------------------------------------------------------------
-- Avisos no sino (tabela notificacoes: colaborador_id, nome, unidade, lida, tipo, referencia_id)
-- ---------------------------------------------------------------------
create or replace function public.op_solic_aviso_ins()
returns trigger language plpgsql security definer set search_path = public as $$
declare
    v_txt text;
begin
    v_txt := 'Nova solicitação ao Operacional: ' || left(coalesce(new.titulo, ''), 120)
          || ' (' || coalesce(new.solicitante_nome, 'gestor') || coalesce(' · ' || new.unidade, '') || ')';
    insert into public.notificacoes (colaborador_id, nome, unidade, lida, tipo, referencia_id)
    select p.id, v_txt, new.unidade, false, 'Operacional_Solicitacao', new.id
      from public.perfis p
     where p.id = 'fa338e33-18c9-467e-bf3e-34880fd9324e'
        or coalesce(p.permissoes->>'operacional_liberado', '') = 'true';
    return new;
exception when others then
    return new;   -- aviso nunca pode impedir o pedido de ser salvo
end $$;

drop trigger if exists op_solic_aviso_ins on public.op_solicitacoes;
create trigger op_solic_aviso_ins after insert on public.op_solicitacoes
    for each row execute function public.op_solic_aviso_ins();

create or replace function public.op_solic_aviso_upd()
returns trigger language plpgsql security definer set search_path = public as $$
declare
    v_txt text;
begin
    if new.status is distinct from old.status and new.status <> 'Cancelada' then
        v_txt := '"' || left(coalesce(new.titulo, ''), 100) || '": ' || new.status
              || case when coalesce(new.resposta, '') <> '' then ' — ' || left(new.resposta, 140) else '' end;
        insert into public.notificacoes (colaborador_id, nome, unidade, lida, tipo, referencia_id)
        values (new.solicitante_id, v_txt, new.unidade, false, 'Operacional_Andamento', new.id);
    end if;
    new.atualizado_em := now();
    return new;
exception when others then
    new.atualizado_em := now();
    return new;
end $$;

drop trigger if exists op_solic_aviso_upd on public.op_solicitacoes;
create trigger op_solic_aviso_upd before update on public.op_solicitacoes
    for each row execute function public.op_solic_aviso_upd();
