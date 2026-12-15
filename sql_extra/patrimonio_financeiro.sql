-- =====================================================================
-- PATRIMONIOS no Financeiro (15/12/2026) — libera as tabelas de patrimonio para quem e do Financeiro.
-- So ADICIONA politicas novas (somam com as que ja existem; nada e removido ou alterado).
-- O RH continua funcionando igual. Pode rodar de novo (idempotente).
-- Depende de: public.eh_usuario_financeiro() (ja existe). Pula sozinho tabela que nao existir.
-- PRA DESFAZER (so as novidades):
--   drop policy if exists patrimonios_fin_all on public.patrimonios; (e igual para as outras 4 tabelas, nome <tabela>_fin_all)
-- =====================================================================

-- 0) Conferencia (so leitura): politicas que ja existem hoje nas tabelas de patrimonio
-- select tablename, policyname, cmd, roles, qual from pg_policies where schemaname='public' and tablename like 'patrimonio%' order by 1,2;

do $$
declare t text;
begin
  foreach t in array array['patrimonios','patrimonio_categorias','patrimonio_setores','patrimonio_solicitacoes_ajuste','patrimonio_vistorias'] loop
    if to_regclass('public.' || t) is not null then
      execute format('drop policy if exists %I on public.%I', t || '_fin_all', t);
      execute format('create policy %I on public.%I for all to authenticated using (public.eh_usuario_financeiro()) with check (public.eh_usuario_financeiro())', t || '_fin_all', t);
    end if;
  end loop;
end $$;

notify pgrst, 'reload schema';
