-- Comprovantes de ponto (NSR) prontos e assinados. Quem preenche: o processo do GitHub (chave de servico).
-- Somente ADICIONA uma tabela nova; nao mexe em nenhum dado existente. Pode rodar mais de uma vez.
create table if not exists public.ponto_comprovantes (
    nsr            bigint primary key,
    colaborador_id uuid        not null,
    hash           text        not null,
    arquivo        text        not null,          -- caminho no bucket privado ponto-fiscal
    assinado       boolean     not null default false,
    inpi           text,
    gerado_em      timestamptz not null default now()
);
create index if not exists ponto_comprovantes_colab_idx on public.ponto_comprovantes (colaborador_id, nsr desc);
alter table public.ponto_comprovantes enable row level security;
-- sem policy de proposito: ninguem le/escreve pelo navegador; so a chave de servico (GitHub e Edge Function).
