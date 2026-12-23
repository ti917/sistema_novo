-- Cobertura de ponto: unidades EXTRAS por UNIDADE (23/12/2026) — substitui a ideia de "extras por gestor"
-- ---------------------------------------------------------------------------------------------
-- Regra: por padrao, ao pedir cobertura, o gestor so enxerga como destino as unidades da MESMA CIDADE da unidade do colaborador.
-- O Admin cadastra aqui que a unidade A tambem pode mandar colaborador para a unidade B (ex.: HMA - AMERICANA -> HMVP - VARZEA PAULISTA).
-- Vale para todo gestor da unidade A. So ADICIONA uma tabela nova; nada existente e alterado ou apagado. Pode rodar mais de uma vez.
-- Depende de ponto_cob_eh_admin() e ponto_cob_na_unidade() (criadas no ponto_cobertura_unidade.sql, que ja foi rodado).
-- (A tabela ponto_cobertura_unidades_extra do SQL anterior nao e mais usada; pode ficar la vazia.)

create table if not exists public.ponto_cobertura_destinos_extra (
    id uuid primary key default gen_random_uuid(),
    criado_em timestamptz not null default now(),
    criado_por uuid default auth.uid(),
    unidade_origem text not null,
    unidade_destino text not null,
    check (upper(btrim(unidade_origem)) <> upper(btrim(unidade_destino))),
    unique (unidade_origem, unidade_destino)
);

alter table public.ponto_cobertura_destinos_extra enable row level security;

-- Admin ve tudo; gestor ve so as regras das unidades dele
drop policy if exists "cob_dest_select" on public.ponto_cobertura_destinos_extra;
create policy "cob_dest_select" on public.ponto_cobertura_destinos_extra
    for select to authenticated
    using (public.ponto_cob_eh_admin() or public.ponto_cob_na_unidade(unidade_origem));

drop policy if exists "cob_dest_insert" on public.ponto_cobertura_destinos_extra;
create policy "cob_dest_insert" on public.ponto_cobertura_destinos_extra
    for insert to authenticated
    with check (public.ponto_cob_eh_admin());

drop policy if exists "cob_dest_delete" on public.ponto_cobertura_destinos_extra;
create policy "cob_dest_delete" on public.ponto_cobertura_destinos_extra
    for delete to authenticated
    using (public.ponto_cob_eh_admin());

grant select, insert, delete on public.ponto_cobertura_destinos_extra to authenticated;
