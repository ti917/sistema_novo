-- =====================================================================
-- SAC POR EMPRESA
-- 1) Cada usuário do SAC só vê as manifestações (e respostas) da EMPRESA dele.
--    O Super Admin continua vendo tudo.
-- 2) A página pública do SAC (sac.html) passa a receber também a logo da empresa da unidade.
-- Não apaga nem altera nenhum dado, não muda nenhum QR Code/link. Pode rodar mais de uma vez.
-- (O aviso "destructive operations" do Supabase é por causa dos "drop policy if exists":
--  eles só recriam as regras logo abaixo.)
--
-- ANTES DE RODAR (opcional, só olhar): confira se a empresa dos usuários do SAC bate com a das unidades.
--   select distinct upper(trim(empresa)) from public.unidades_oficiais;
--   select p.nome, p.perfil, p.empresa from public.perfis p
--    where p.permissoes->>'sistemas_permitidos' in ('SAC','RH_SAC','RH_Comercial_SAC','RH_Financeiro_SAC','Todos');
--
-- Regras de segurança contra "sumir tudo": quem não tem empresa cadastrada no perfil e as manifestações
-- sem empresa continuam visíveis como hoje.
-- =====================================================================

create or replace function public.sac_empresa_ok(p_empresa text)
returns boolean language sql stable security definer set search_path = public
as $$
  select public.eh_usuario_sac() and (
    auth.uid()::text = 'fa338e33-18c9-467e-bf3e-34880fd9324e'
    or coalesce(trim(p_empresa), '') = ''
    or coalesce(trim((select p.empresa from public.perfis p where p.id = auth.uid())), '') = ''
    or translate(upper(trim(p_empresa)), 'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ', 'AAAAAEEEEIIIIOOOOOUUUUC')
     = translate(upper(trim((select p.empresa from public.perfis p where p.id = auth.uid()))), 'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ', 'AAAAAEEEEIIIIOOOOOUUUUC')
  );
$$;
revoke all on function public.sac_empresa_ok(text) from public, anon;
grant execute on function public.sac_empresa_ok(text) to authenticated;

drop policy if exists sac_manifestacoes_sac on public.sac_manifestacoes;
create policy sac_manifestacoes_sac on public.sac_manifestacoes
  for all to authenticated
  using (public.sac_empresa_ok(empresa))
  with check (public.sac_empresa_ok(empresa));

drop policy if exists sac_respostas_sac on public.sac_respostas;
create policy sac_respostas_sac on public.sac_respostas
  for all to authenticated
  using (exists (select 1 from public.sac_manifestacoes m where m.id = manifestacao_id and public.sac_empresa_ok(m.empresa)))
  with check (exists (select 1 from public.sac_manifestacoes m where m.id = manifestacao_id and public.sac_empresa_ok(m.empresa)));

-- A unidade lida do QR Code: mesmos campos de antes + a logo da empresa (se cadastrada).
create or replace function public.sac_unidade_publica(p_unidade text)
returns jsonb language plpgsql stable security definer set search_path = public
as $$
declare v record; v_logo text;
begin
  select id, nome, empresa into v from public.unidades_oficiais where id::text = p_unidade and coalesce(ativo, true) = true;
  if not found then return jsonb_build_object('ok', false); end if;
  begin
    select (c.valor::jsonb) ->> v.empresa into v_logo from public.config_sistema c where c.chave = 'empresas_logos' limit 1;
  exception when others then v_logo := null;
  end;
  return jsonb_build_object('ok', true, 'id', v.id, 'nome', v.nome, 'empresa', v.empresa, 'logo', v_logo);
end $$;
revoke all on function public.sac_unidade_publica(text) from public;
grant execute on function public.sac_unidade_publica(text) to anon, authenticated;
