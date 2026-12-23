-- Cobertura de ponto em OUTRA unidade + aviso diario ao RH (23/12/2026)
-- ---------------------------------------------------------------------------------------------
-- Problema: colaborador da unidade X precisa trabalhar (ex.: hora extra) na unidade Y, as vezes na mesma cidade.
-- No modo quiosque da Y ele nao aparece na lista (so entram os da unidade) e, no celular, bate "fora da unidade".
--
-- Solucao (so ADICIONA coisas novas; nada existente e alterado ou apagado):
--   1) ponto_coberturas             : pedido de cobertura (colaborador, unidade de origem, unidade de destino, de/ate,
--                                     motivo, status Pendente/Aprovada/Recusada/Cancelada). O gestor da unidade do
--                                     colaborador pede; o RH (Admin) aprova/recusa ou lanca direto ja aprovado.
--                                     Com a cobertura APROVADA e dentro das datas: o quiosque da unidade de destino passa
--                                     a reconhecer o colaborador, e no celular vale o raio da unidade de destino
--                                     (a batida sai com a unidade de destino, sem alerta de fora do raio).
--   2) ponto_avisos_fora_unidade    : UM aviso por colaborador por dia (nao um por batida) quando ele bate ponto em
--                                     unidade que nao e a dele e NAO ha cobertura aprovada. So o RH (Admin) enxerga.
--                                     Quem grava e a funcao whatsapp-auth (service role); ninguem grava pelo navegador.
--   3) ponto_cobertura_cancelar()   : o gestor cancela o proprio pedido enquanto estiver Pendente.
-- Pode rodar mais de uma vez sem problema.
-- Desfazer: e so nao usar; se quiser, apagar as 2 tabelas novas (nao guardam nada de outras telas).

-- ============================================================================
-- 1) Funcoes de acesso (mesma ideia do modulo Acidente de Trabalho)
-- ============================================================================
create or replace function public.ponto_cob_eh_admin()
returns boolean language sql stable security definer set search_path = public as $$
    select auth.uid() is not null and exists (
        select 1 from public.perfis p
         where p.id = auth.uid()
           and (p.perfil = 'Admin' or p.id = 'fa338e33-18c9-467e-bf3e-34880fd9324e'))
$$;
revoke all on function public.ponto_cob_eh_admin() from public, anon;
grant execute on function public.ponto_cob_eh_admin() to authenticated;

-- gestor com a unidade na lista dele (a coluna unidade pode ter varias, separadas por virgula)
create or replace function public.ponto_cob_na_unidade(p_unidade text)
returns boolean language sql stable security definer set search_path = public as $$
    select p_unidade is not null and exists (
        select 1 from public.perfis p
         where p.id = auth.uid()
           and p.perfil in ('Gestor', 'Admin')
           and exists (select 1 from unnest(string_to_array(coalesce(p.unidade, ''), ',')) u
                        where upper(btrim(u)) = upper(btrim(p_unidade)))
    )
$$;
revoke all on function public.ponto_cob_na_unidade(text) from public, anon;
grant execute on function public.ponto_cob_na_unidade(text) to authenticated;

-- o colaborador informado precisa ser mesmo da unidade de origem informada
create or replace function public.ponto_cob_colab_na_unidade(p_colab uuid, p_unidade text)
returns boolean language sql stable security definer set search_path = public as $$
    select exists (select 1 from public.perfis c
                    where c.id = p_colab
                      and upper(btrim(split_part(coalesce(c.unidade, ''), ',', 1))) = upper(btrim(coalesce(p_unidade, ''))))
$$;
revoke all on function public.ponto_cob_colab_na_unidade(uuid, text) from public, anon;
grant execute on function public.ponto_cob_colab_na_unidade(uuid, text) to authenticated;

-- ============================================================================
-- 2) Pedidos de cobertura
-- ============================================================================
create table if not exists public.ponto_coberturas (
    id                 uuid primary key default gen_random_uuid(),
    criado_em          timestamptz not null default now(),
    criado_por         uuid not null default auth.uid(),
    criado_por_nome    text,
    colaborador_id     uuid not null,
    colaborador_nome   text not null,
    unidade_origem     text not null,           -- unidade do colaborador
    unidade_destino    text not null,           -- onde ele vai trabalhar (nome igual ao de unidades_oficiais)
    data_ini           date not null,
    data_fim           date not null,
    motivo             text not null,
    status             text not null default 'Pendente',
    decidido_por       uuid,
    decidido_por_nome  text,
    decidido_em        timestamptz,
    motivo_recusa      text
);

do $$
begin
    if not exists (select 1 from pg_constraint where conname = 'ponto_coberturas_status_ck') then
        alter table public.ponto_coberturas add constraint ponto_coberturas_status_ck
            check (status in ('Pendente', 'Aprovada', 'Recusada', 'Cancelada'));
    end if;
    if not exists (select 1 from pg_constraint where conname = 'ponto_coberturas_datas_ck') then
        alter table public.ponto_coberturas add constraint ponto_coberturas_datas_ck
            check (data_fim >= data_ini and data_fim - data_ini <= 31);
    end if;
    if not exists (select 1 from pg_constraint where conname = 'ponto_coberturas_unidades_ck') then
        alter table public.ponto_coberturas add constraint ponto_coberturas_unidades_ck
            check (upper(btrim(unidade_origem)) <> upper(btrim(unidade_destino)));
    end if;
end $$;

create index if not exists ponto_coberturas_colab_idx   on public.ponto_coberturas (colaborador_id, status, data_ini, data_fim);
create index if not exists ponto_coberturas_destino_idx on public.ponto_coberturas (unidade_destino, status, data_ini, data_fim);
create index if not exists ponto_coberturas_status_idx  on public.ponto_coberturas (status, criado_em desc);

alter table public.ponto_coberturas enable row level security;

-- Ver: Admin ve todas; gestor ve as das unidades dele (como unidade de origem OU de destino)
drop policy if exists ponto_coberturas_select on public.ponto_coberturas;
create policy ponto_coberturas_select on public.ponto_coberturas for select to authenticated
using (public.ponto_cob_eh_admin() or public.ponto_cob_na_unidade(unidade_origem) or public.ponto_cob_na_unidade(unidade_destino));

-- Pedir/lancar:
--   gestor : so para colaborador da unidade dele, so como Pendente, e so de hoje em diante
--   Admin  : qualquer unidade; pode lancar ja Aprovada (e ai fica registrado quem aprovou); pode lancar datas passadas
drop policy if exists ponto_coberturas_insert on public.ponto_coberturas;
create policy ponto_coberturas_insert on public.ponto_coberturas for insert to authenticated
with check (
    criado_por = auth.uid()
    and public.ponto_cob_colab_na_unidade(colaborador_id, unidade_origem)
    and (
        (public.ponto_cob_eh_admin()
            and ((status = 'Pendente' and decidido_por is null)
                 or (status = 'Aprovada' and decidido_por = auth.uid())))
        or
        (public.ponto_cob_na_unidade(unidade_origem)
            and status = 'Pendente' and decidido_por is null and decidido_em is null and motivo_recusa is null
            and data_ini >= (now() at time zone 'America/Sao_Paulo')::date)
    )
);

-- Decidir/alterar: so Admin (o gestor cancela pela funcao abaixo)
drop policy if exists ponto_coberturas_update on public.ponto_coberturas;
create policy ponto_coberturas_update on public.ponto_coberturas for update to authenticated
using (public.ponto_cob_eh_admin()) with check (public.ponto_cob_eh_admin());
-- (sem policy de delete: nada e apagado)

-- Gestor cancela o proprio pedido enquanto estiver Pendente (Admin cancela qualquer um que nao esteja encerrado)
create or replace function public.ponto_cobertura_cancelar(p_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
    r      public.ponto_coberturas;
    v_nome text;
begin
    if auth.uid() is null then raise exception 'Sem permissão'; end if;
    select * into r from public.ponto_coberturas where id = p_id for update;
    if not found then raise exception 'Pedido não encontrado.'; end if;
    if not (public.ponto_cob_eh_admin() or (r.criado_por = auth.uid() and r.status = 'Pendente')) then
        raise exception 'Sem permissão para cancelar este pedido.';
    end if;
    if r.status not in ('Pendente', 'Aprovada') then raise exception 'Este pedido já está encerrado.'; end if;
    select nome into v_nome from public.perfis where id = auth.uid();
    update public.ponto_coberturas
       set status = 'Cancelada', decidido_por = auth.uid(), decidido_por_nome = coalesce(v_nome, '?'), decidido_em = now()
     where id = p_id;
    return jsonb_build_object('ok', true);
end $$;
revoke all on function public.ponto_cobertura_cancelar(uuid) from public, anon;
grant execute on function public.ponto_cobertura_cancelar(uuid) to authenticated;

-- ============================================================================
-- 3) Aviso diario ao RH: colaborador bateu ponto em unidade que nao e a dele, sem cobertura
-- ============================================================================
create table if not exists public.ponto_avisos_fora_unidade (
    id                uuid primary key default gen_random_uuid(),
    data              date not null,                -- dia da batida (horario de Sao Paulo)
    colaborador_id    uuid not null,
    colaborador_nome  text,
    unidade_origem    text,                         -- unidade do colaborador
    unidade_local     text,                         -- unidade onde bateu (perto de qual unidade, ou o quiosque usado)
    origem            text,                         -- 'app' (celular) ou 'quiosque'
    qtd_fora          integer not null default 0,   -- batidas do dia fora da unidade dele
    qtd_dentro        integer not null default 0,   -- batidas do dia dentro da unidade dele (dia misto merece atencao)
    primeira_em       timestamptz not null default now(),
    atualizado_em     timestamptz not null default now(),
    visto_por         uuid,
    visto_por_nome    text,
    visto_em          timestamptz,
    unique (colaborador_id, data)
);
create index if not exists ponto_avisos_fora_unidade_data_idx on public.ponto_avisos_fora_unidade (data desc, visto_em);

alter table public.ponto_avisos_fora_unidade enable row level security;

drop policy if exists ponto_avisos_fora_unidade_select on public.ponto_avisos_fora_unidade;
create policy ponto_avisos_fora_unidade_select on public.ponto_avisos_fora_unidade for select to authenticated
using (public.ponto_cob_eh_admin());

-- o RH so marca como visto (nao muda o resto)
drop policy if exists ponto_avisos_fora_unidade_update on public.ponto_avisos_fora_unidade;
create policy ponto_avisos_fora_unidade_update on public.ponto_avisos_fora_unidade for update to authenticated
using (public.ponto_cob_eh_admin()) with check (public.ponto_cob_eh_admin());
-- (sem policy de insert/delete: so a funcao whatsapp-auth grava)

-- Conferencia (so leitura): deve mostrar 3 policies na primeira tabela e 2 na segunda
select (select count(*) from pg_policies where tablename = 'ponto_coberturas')            as policies_coberturas,
       (select count(*) from pg_policies where tablename = 'ponto_avisos_fora_unidade')   as policies_avisos;
