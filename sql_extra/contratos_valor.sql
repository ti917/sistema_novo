-- Contratos (Financeiro e Comercial): valor de cada contrato (23/12/2026)
-- So ADICIONA 2 colunas opcionais (nada e apagado nem alterado). Contratos antigos ficam sem valor.
-- Desfazer (se precisar): alter table public.contratos_arquivos drop column if exists valor, drop column if exists valor_tipo;
alter table public.contratos_arquivos add column if not exists valor numeric(14,2);
alter table public.contratos_arquivos add column if not exists valor_tipo text;  -- 'mensal' ou 'total'
-- Conferir: select column_name, data_type from information_schema.columns where table_name='contratos_arquivos' and column_name like 'valor%';
