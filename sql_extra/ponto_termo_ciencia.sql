-- =====================================================================
-- Ciência do Aviso de Privacidade (LGPD) do app de ponto — parecer da advogada, 15/12/2026.
-- Guarda: quem deu ciência, quando (hora do servidor), de qual versão do termo e de qual aparelho.
-- SÓ CRIA uma tabela nova; não altera nem apaga nada que já existe. Pode rodar mais de uma vez.
-- Quem grava é a Edge Function app-termo-lgpd (service role). O app não grava direto na tabela.
-- =====================================================================
create table if not exists public.ponto_termo_ciencia (
  id uuid primary key default gen_random_uuid(),
  colaborador_id uuid not null,
  versao text not null,
  aceito_em timestamptz not null default now(),
  origem text not null default 'app',      -- 'app' (tela no aplicativo) | 'papel' (assinou no RH, quem só usa o quiosque)
  aparelho text,
  unique (colaborador_id, versao)
);

create index if not exists ponto_termo_ciencia_colab_idx on public.ponto_termo_ciencia (colaborador_id);

alter table public.ponto_termo_ciencia enable row level security;

-- RH/Admin podem consultar (quem ainda não deu ciência, comprovante da data/hora/versão). Ninguém altera pelo navegador.
drop policy if exists ptc_admin_select on public.ponto_termo_ciencia;
create policy ptc_admin_select on public.ponto_termo_ciencia for select to authenticated
  using (exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin'));

notify pgrst, 'reload schema';
