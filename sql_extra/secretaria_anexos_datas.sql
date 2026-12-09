-- Data de cada anexo na Secretaria (ADITIVO - nao apaga nem muda nada que ja existe)
-- Guarda {"caminho-do-arquivo": "AAAA-MM-DD"}; a coluna "anexos" continua igual.
alter table public.secretaria_lancamentos  add column if not exists anexos_datas jsonb not null default '{}'::jsonb;
alter table public.financeiro_lancamentos  add column if not exists anexos_datas jsonb not null default '{}'::jsonb;
