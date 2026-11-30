-- Ciencia do espelho de ponto mensal (Portaria 671 / convencao coletiva): o colaborador confirma
-- no app que viu o espelho do mes. SO ADICIONA uma tabela nova. Nao altera nenhuma existente.
-- Sem policy nenhuma: so a Edge Function (service role) escreve/le; nada de update/delete (trilha).

create table if not exists public.ponto_espelho_ciencia (
  id uuid primary key default gen_random_uuid(),
  colaborador_id uuid not null,
  mes_ano text not null,                 -- 'AAAA-MM'
  ciente_em timestamptz not null default now(),
  origem text not null default 'app',
  unique (colaborador_id, mes_ano)       -- 1 ciencia por colaborador por mes
);

alter table public.ponto_espelho_ciencia enable row level security;
