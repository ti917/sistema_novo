-- Contratos (Financeiro e Comercial): início e fim da vigência de cada contrato anexado (04/12/2026)
-- So ADICIONA 2 colunas opcionais (nada e apagado nem alterado). Contratos antigos ficam com as datas em branco.
-- Desfazer (se precisar): alter table public.contratos_arquivos drop column if exists vigencia_inicio, drop column if exists vigencia_fim;
alter table public.contratos_arquivos add column if not exists vigencia_inicio date;
alter table public.contratos_arquivos add column if not exists vigencia_fim date;
-- Conferir: select column_name, data_type from information_schema.columns where table_name='contratos_arquivos' and column_name like 'vigencia%';

-- (04/12/2026) A tabela nao tinha permissao de UPDATE (so ler/inserir/apagar): o banco ignorava a gravacao sem dar erro.
-- Criada a mesma regra do INSERT para UPDATE:
-- do $$ declare w text; begin select with_check into w from pg_policies where tablename='contratos_arquivos' and cmd='INSERT' limit 1;
--   execute format('create policy "Acesso liberado edita contratos" on public.contratos_arquivos for update to authenticated using (%s) with check (%s)', w, w); end $$;
