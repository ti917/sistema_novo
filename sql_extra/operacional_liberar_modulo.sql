-- Operacional: libera o módulo para quem for marcado em "Acesso aos Sistemas" (permissoes.operacional_liberado).
-- Só troca a função de verificação; não mexe em dados. Pode rodar mais de uma vez.
create or replace function public.eh_admin_operacional()
returns boolean language sql stable security definer set search_path = public as $$
    select exists (select 1 from public.perfis p
                   where p.id = auth.uid()
                     and (p.perfil = 'Admin' or p.id = 'fa338e33-18c9-467e-bf3e-34880fd9324e'
                          or coalesce(p.permissoes->>'operacional_liberado','') = 'true'))
$$;
revoke all on function public.eh_admin_operacional() from public, anon;
grant execute on function public.eh_admin_operacional() to authenticated;
