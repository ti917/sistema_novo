-- Laudos Tecnicos (PCMSO / LTCAT / PGR) por unidade — SO ADMIN do RH (04/12/2026)
-- SO CRIA uma tabela nova. Nao altera nem apaga nada que ja existe. Gestor nao enxerga (RLS so deixa perfil Admin).
-- Desfazer (se precisar): drop table public.laudos_tecnicos;
create table if not exists public.laudos_tecnicos (
  id uuid primary key default gen_random_uuid(),
  unidade_id text not null, -- id da unidade (unidades_oficiais.id e numero): guardado como texto
  unidade_nome text,
  empresa text,
  tipo text not null check (tipo in ('PCMSO','LTCAT','PGR','INSALUBRIDADE')),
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


-- 04/12/2026: novo tipo INSALUBRIDADE. So AMPLIA a lista aceita (laudos ja salvos continuam validos).
alter table public.laudos_tecnicos drop constraint if exists laudos_tecnicos_tipo_check;
alter table public.laudos_tecnicos add constraint laudos_tecnicos_tipo_check check (tipo in ('PCMSO','LTCAT','PGR','INSALUBRIDADE'));
notify pgrst, 'reload schema';

-- 04/12/2026: marca o laudo ANTIGO que foi substituido por um arquivo novo (fica guardado em "Anteriores guardados").
alter table public.laudos_tecnicos add column if not exists substituido_em timestamptz;
notify pgrst, 'reload schema';

-- 04/12/2026: corrige o tipo de unidade_id (era uuid, mas unidades_oficiais.id e numero). Tabela estava vazia.
-- (ja executado no Supabase) alter table public.laudos_tecnicos alter column unidade_id type text using unidade_id::text;


-- 04/12/2026: "esta unidade nao precisa deste laudo" (sai da contagem de "Faltando laudo"). SO CRIA tabela nova; nao mexe em nada existente.
-- Desfazer: drop table public.laudos_dispensas;
create table if not exists public.laudos_dispensas (
  id uuid primary key default gen_random_uuid(),
  unidade_id text not null,
  unidade_nome text,
  tipo text not null check (tipo in ('PCMSO','LTCAT','PGR','INSALUBRIDADE')),
  criado_por uuid,
  criado_por_nome text,
  criado_em timestamptz not null default now(),
  unique (unidade_id, tipo)
);
alter table public.laudos_dispensas enable row level security;
drop policy if exists "laudos_disp_admin_all" on public.laudos_dispensas;
create policy "laudos_disp_admin_all" on public.laudos_dispensas for all to authenticated
  using (exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin'))
  with check (exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin'));
notify pgrst, 'reload schema';


-- 04/12/2026: novo tipo PERICULOSIDADE. So AMPLIA a lista aceita (laudos e dispensas ja salvos continuam validos).
alter table public.laudos_tecnicos drop constraint if exists laudos_tecnicos_tipo_check;
alter table public.laudos_tecnicos add constraint laudos_tecnicos_tipo_check check (tipo in ('PCMSO','LTCAT','PGR','INSALUBRIDADE','PERICULOSIDADE'));
alter table public.laudos_dispensas drop constraint if exists laudos_dispensas_tipo_check;
alter table public.laudos_dispensas add constraint laudos_dispensas_tipo_check check (tipo in ('PCMSO','LTCAT','PGR','INSALUBRIDADE','PERICULOSIDADE'));
notify pgrst, 'reload schema';
