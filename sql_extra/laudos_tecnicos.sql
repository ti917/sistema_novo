-- Laudos Tecnicos (PCMSO / LTCAT / PGR) por unidade — SO ADMIN do RH (04/12/2026)
-- SO CRIA uma tabela nova. Nao altera nem apaga nada que ja existe. Gestor nao enxerga (RLS so deixa perfil Admin).
-- Desfazer (se precisar): drop table public.laudos_tecnicos;
create table if not exists public.laudos_tecnicos (
  id uuid primary key default gen_random_uuid(),
  unidade_id uuid not null,
  unidade_nome text,
  empresa text,
  tipo text not null check (tipo in ('PCMSO','LTCAT','PGR')),
  vigencia_inicio date,
  vigencia_fim date,
  arquivo_url text not null,
  nome_arquivo_original text,
  tamanho_bytes bigint,
  observacao text,
  historico jsonb not null default '[]'::jsonb,
  criado_por uuid,
  criado_por_nome text,
  criado_em timestamptz not null default now()
);
create index if not exists idx_laudos_unidade on public.laudos_tecnicos (unidade_id, tipo);
alter table public.laudos_tecnicos enable row level security;
drop policy if exists "laudos_admin_select" on public.laudos_tecnicos;
create policy "laudos_admin_select" on public.laudos_tecnicos for select to authenticated
  using (exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin'));
drop policy if exists "laudos_admin_insert" on public.laudos_tecnicos;
create policy "laudos_admin_insert" on public.laudos_tecnicos for insert to authenticated
  with check (exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin'));
drop policy if exists "laudos_admin_update" on public.laudos_tecnicos;
create policy "laudos_admin_update" on public.laudos_tecnicos for update to authenticated
  using (exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin'))
  with check (exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin'));
drop policy if exists "laudos_admin_delete" on public.laudos_tecnicos;
create policy "laudos_admin_delete" on public.laudos_tecnicos for delete to authenticated
  using (exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin'));
notify pgrst, 'reload schema';
