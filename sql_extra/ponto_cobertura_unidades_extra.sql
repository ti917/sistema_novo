-- Cobertura de ponto: unidades EXTRAS que um gestor pode escolher como destino (23/12/2026)
-- ---------------------------------------------------------------------------------------------
-- Regra: por padrao o gestor so enxerga, como destino da cobertura, as unidades da MESMA CIDADE do colaborador.
-- O Admin pode liberar unidades extras para um gestor (ex.: gestor de Americana tambem enxerga Varzea Paulista).
-- So ADICIONA uma tabela nova; nada existente e alterado ou apagado. Pode rodar mais de uma vez.
-- Depende da funcao ponto_cob_eh_admin() criada no ponto_cobertura_unidade.sql (que ja foi rodado).

create table if not exists public.ponto_cobertura_unidades_extra (
    id uuid primary key default gen_random_uuid(),
    criado_em timestamptz not null default now(),
    criado_por uuid default auth.uid(),
    gestor_id uuid not null,
    unidade text not null,
    unique (gestor_id, unidade)
);

alter table public.ponto_cobertura_unidades_extra enable row level security;

-- Admin ve tudo; o gestor ve so as proprias linhas (para montar a lista dele)
drop policy if exists "cob_extra_select" on public.ponto_cobertura_unidades_extra;
create policy "cob_extra_select" on public.ponto_cobertura_unidades_extra
    for select to authenticated
    using (public.ponto_cob_eh_admin() or gestor_id = auth.uid());

-- Somente o Admin libera e retira
drop policy if exists "cob_extra_insert" on public.ponto_cobertura_unidades_extra;
create policy "cob_extra_insert" on public.ponto_cobertura_unidades_extra
    for insert to authenticated
    with check (public.ponto_cob_eh_admin());

drop policy if exists "cob_extra_delete" on public.ponto_cobertura_unidades_extra;
create policy "cob_extra_delete" on public.ponto_cobertura_unidades_extra
    for delete to authenticated
    using (public.ponto_cob_eh_admin());

grant select, insert, delete on public.ponto_cobertura_unidades_extra to authenticated;
