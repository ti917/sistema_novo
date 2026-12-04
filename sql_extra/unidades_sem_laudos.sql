-- 04/12/2026: unidade marcada "NAO tem laudos tecnicos" some da tela Laudos Tecnicos.
-- SO ADICIONA uma coluna (todas as unidades comecam como false = continuam aparecendo). Nao altera nem apaga dados.
-- Desfazer: alter table public.unidades_oficiais drop column sem_laudos;
alter table public.unidades_oficiais add column if not exists sem_laudos boolean not null default false;
notify pgrst, 'reload schema';
