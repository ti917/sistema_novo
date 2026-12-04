-- Contratos (Financeiro e Comercial): início e fim da vigência de cada contrato anexado (04/12/2026)
-- So ADICIONA 2 colunas opcionais (nada e apagado nem alterado). Contratos antigos ficam com as datas em branco.
-- Desfazer (se precisar): alter table public.contratos_arquivos drop column if exists vigencia_inicio, drop column if exists vigencia_fim;
alter table public.contratos_arquivos add column if not exists vigencia_inicio date;
alter table public.contratos_arquivos add column if not exists vigencia_fim date;
-- Conferir: select column_name, data_type from information_schema.columns where table_name='contratos_arquivos' and column_name like 'vigencia%';
