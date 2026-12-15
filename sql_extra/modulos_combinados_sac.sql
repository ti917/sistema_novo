-- =====================================================================
-- Novas opções de "Módulos Permitidos":
--   RH_Comercial_SAC  = RH + Comercial + SAC
--   RH_Financeiro_SAC = RH + Financeiro + SAC
-- Só ATUALIZA regras (funções e políticas) para reconhecerem os 2 valores novos.
-- Não apaga nem altera nenhum dado. Pode rodar mais de uma vez.
-- (O aviso "destructive operations" do Supabase é por causa dos "drop policy if exists":
--  eles só recriam as regras logo abaixo.)
-- =====================================================================

-- 1) SAC
create or replace function public.eh_usuario_sac()
returns boolean language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.perfis p
    where p.id = auth.uid()
      and (p.id = 'fa338e33-18c9-467e-bf3e-34880fd9324e'
           or p.permissoes->>'sistemas_permitidos' in ('SAC','RH_SAC','RH_Comercial_SAC','RH_Financeiro_SAC','Todos'))
  );
$$;

-- 2) Financeiro
create or replace function public.eh_usuario_financeiro()
returns boolean language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.perfis p
    where p.id = auth.uid()
      and (p.id = 'fa338e33-18c9-467e-bf3e-34880fd9324e'
           or p.permissoes->>'sistemas_permitidos' in ('Financeiro','RH_Financeiro','RH_Financeiro_SAC','Comercial_Financeiro','Todos'))
  );
$$;
revoke all on function public.eh_usuario_financeiro() from public, anon;
grant execute on function public.eh_usuario_financeiro() to authenticated;

create or replace function public.fn_repasse_acesso_financeiro()
returns boolean language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.perfis p
    where p.id = auth.uid()
      and ( p.id = 'fa338e33-18c9-467e-bf3e-34880fd9324e'::uuid
            or coalesce(p.permissoes->>'sistemas_permitidos','RH') in ('Financeiro','RH_Financeiro','RH_Financeiro_SAC','Comercial_Financeiro','Todos') )
  );
$$;
grant execute on function public.fn_repasse_acesso_financeiro() to authenticated;

-- 3) Relatórios de atividades (leitura pelo Financeiro)
drop policy if exists ra_financeiro_select on public.relatorios_atividades;
create policy ra_financeiro_select on public.relatorios_atividades for select to authenticated
  using (
    status = 'enviado' and exists (
      select 1 from public.perfis p
      where p.id = auth.uid()
        and ( p.perfil = 'Admin'
              or p.permissoes->>'sistemas_permitidos' in ('Financeiro','RH_Financeiro','RH_Financeiro_SAC','Comercial_Financeiro','Todos') )
    )
  );

-- 3b) Devolver relatório / ver devolvidos (só troca as condições de acesso (USING / WITH CHECK); o tipo da regra continua o mesmo)
alter policy ra_financeiro_devolver on public.relatorios_atividades
  using (
    status = 'enviado' and exists (
      select 1 from public.perfis p
      where p.id = auth.uid()
        and ( p.perfil = 'Admin'
              or p.permissoes->>'sistemas_permitidos' in ('Financeiro','RH_Financeiro','RH_Financeiro_SAC','Comercial_Financeiro','Todos') )
    )
  )
  with check (
    status = 'rascunho' and exists (
      select 1 from public.perfis p
      where p.id = auth.uid()
        and ( p.perfil = 'Admin'
              or p.permissoes->>'sistemas_permitidos' in ('Financeiro','RH_Financeiro','RH_Financeiro_SAC','Comercial_Financeiro','Todos') )
    )
  );
alter policy ra_financeiro_select_devolvidos on public.relatorios_atividades
  using (
    status = 'rascunho' and motivo_devolucao is not null and exists (
      select 1 from public.perfis p
      where p.id = auth.uid()
        and ( p.perfil = 'Admin'
              or p.permissoes->>'sistemas_permitidos' in ('Financeiro','RH_Financeiro','RH_Financeiro_SAC','Comercial_Financeiro','Todos') )
    )
  );

-- 4) Orçamentos do site (Comercial)
drop policy if exists orc_site_comercial_select on public.orcamentos_site;
drop policy if exists orc_site_comercial_update on public.orcamentos_site;
drop policy if exists orc_site_comercial_delete on public.orcamentos_site;

create policy orc_site_comercial_select on public.orcamentos_site
  for select to authenticated
  using (exists (select 1 from public.perfis p where p.id = auth.uid()
                 and (p.perfil = 'Admin'
                      or p.permissoes->>'sistemas_permitidos' in ('Comercial','Ambos','RH_Comercial_SAC','Comercial_Financeiro','Todos'))));
create policy orc_site_comercial_update on public.orcamentos_site
  for update to authenticated
  using (exists (select 1 from public.perfis p where p.id = auth.uid()
                 and (p.perfil = 'Admin'
                      or p.permissoes->>'sistemas_permitidos' in ('Comercial','Ambos','RH_Comercial_SAC','Comercial_Financeiro','Todos'))))
  with check (true);
create policy orc_site_comercial_delete on public.orcamentos_site
  for delete to authenticated
  using (exists (select 1 from public.perfis p where p.id = auth.uid()
                 and (p.perfil = 'Admin'
                      or p.permissoes->>'sistemas_permitidos' in ('Comercial','Ambos','RH_Comercial_SAC','Comercial_Financeiro','Todos'))));

notify pgrst, 'reload schema';
