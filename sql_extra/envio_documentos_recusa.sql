-- Documento enviado pelo gestor e RECUSADO pelo RH: passa a ficar guardado como "Recusado" (com motivo),
-- em vez de ser apagado. Seguro: só ACRESCENTA colunas, não altera nenhum dado existente.

-- 1) (Opcional, só leitura) Conferir se a coluna status aceita o valor 'Recusado' (procure por CHECK que limite os valores):
-- select conname, pg_get_constraintdef(oid) from pg_constraint where conrelid = 'public.envio_documentos'::regclass;

-- 2) Colunas novas
ALTER TABLE public.envio_documentos ADD COLUMN IF NOT EXISTS motivo_recusa text;
ALTER TABLE public.envio_documentos ADD COLUMN IF NOT EXISTS recusado_por text;
ALTER TABLE public.envio_documentos ADD COLUMN IF NOT EXISTS recusado_em timestamptz;

-- 3) Conferir (deve listar as 3 colunas)
select column_name from information_schema.columns
where table_schema = 'public' and table_name = 'envio_documentos'
  and column_name in ('motivo_recusa', 'recusado_por', 'recusado_em');
