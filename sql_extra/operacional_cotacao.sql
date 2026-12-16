-- =====================================================================
-- OPERACIONAL: cotacao com fornecedores (Clara) / Mercado Livre e cadastro de fornecedores (16/12/2026)
-- Rodar UMA vez no SQL Editor do Supabase. Pode rodar de novo. So ADICIONA (colunas, policies, 1 trigger). Nada e apagado.
-- Depende de: operacional.sql, operacional_liberar_modulo.sql, cotacoes.sql e compras_cotacao_fluxo.sql (ja rodados).
-- PRA DESFAZER:
--   drop trigger if exists forn_proteger_op on public.financeiro_fornecedores; drop function if exists public.forn_proteger_op();
--   drop policy if exists forn_op_select on public.financeiro_fornecedores; (idem forn_op_insert / forn_op_update / forn_op_delete)
--   alter table public.cotacoes drop column if exists origem; alter table public.financeiro_fornecedores drop column if exists criado_por_id;
--   e as policies *_op das tabelas cotacao_*.
-- =====================================================================

alter table public.cotacoes add column if not exists origem text;
alter table public.financeiro_fornecedores add column if not exists criado_por_id uuid default auth.uid();

-- 1) Quem usa o Operacional enxerga/cria cotacoes igual ao Financeiro (policies EXTRAS; as do Financeiro continuam)
do $$
declare t text;
begin
  foreach t in array array['cotacoes','cotacao_itens','cotacao_convites','cotacao_convite_itens','cotacao_respostas','cotacao_vencedores'] loop
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I enable row level security', t);
      execute format('drop policy if exists %I on public.%I', t || '_op', t);
      execute format('create policy %I on public.%I for all to authenticated using (public.eh_admin_operacional()) with check (public.eh_admin_operacional())', t || '_op', t);
    end if;
  end loop;
end $$;

-- 2) Fornecedores: o Operacional ve todos, cria, e so altera/exclui os que ELE criou
drop policy if exists forn_op_select on public.financeiro_fornecedores;
create policy forn_op_select on public.financeiro_fornecedores for select to authenticated using (public.eh_admin_operacional());
drop policy if exists forn_op_insert on public.financeiro_fornecedores;
create policy forn_op_insert on public.financeiro_fornecedores for insert to authenticated
  with check (public.eh_admin_operacional() and criado_por_id = auth.uid());
drop policy if exists forn_op_update on public.financeiro_fornecedores;
create policy forn_op_update on public.financeiro_fornecedores for update to authenticated
  using (public.eh_admin_operacional() and criado_por_id = auth.uid()) with check (criado_por_id = auth.uid());
drop policy if exists forn_op_delete on public.financeiro_fornecedores;
create policy forn_op_delete on public.financeiro_fornecedores for delete to authenticated
  using (public.eh_admin_operacional() and criado_por_id = auth.uid());

-- 3) Trava extra (vale mesmo que a tabela tenha outras regras): quem nao e do Financeiro so mexe no que criou
create or replace function public.forn_proteger_op() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return coalesce(new, old); end if;   -- SQL Editor / servidor
  if public.eh_usuario_financeiro() then return coalesce(new, old); end if;
  if old.criado_por_id is distinct from auth.uid() then
    raise exception 'Só quem cadastrou este fornecedor pode alterar ou excluir.';
  end if;
  return coalesce(new, old);
end $$;
drop trigger if exists forn_proteger_op on public.financeiro_fornecedores;
create trigger forn_proteger_op before update or delete on public.financeiro_fornecedores
  for each row execute function public.forn_proteger_op();

notify pgrst, 'reload schema';
