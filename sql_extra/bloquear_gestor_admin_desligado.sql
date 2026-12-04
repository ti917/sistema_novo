-- Gestor/Admin cujo COLABORADOR VINCULADO foi desligado e ja passou do ultimo dia:
-- o perfil vira 'Excluido' (banido) e o login (Supabase Auth) e bloqueado, igual ao botao "Excluir" do RH.
-- Regras:
--  * So Gestor e Admin com "Colaborador Vinculado" (permissoes.colaborador_vinculado_id) configurado.
--  * O colaborador vinculado precisa estar com status 'Desligado' e ter dados_rescisao.ultimo_dia (dd/mm/aaaa) JA PASSADO
--    (o proprio ultimo dia ainda vale; o bloqueio comeca no dia seguinte). "A definir" nao bloqueia.
--  * A conta Super Admin do dono (id fa338e33-18c9-467e-bf3e-34880fd9324e) NUNCA e bloqueada. Qualquer outro Super Admin e.
--  * Nada e apagado. Para voltar atras: botao "Reativar" em Usuarios Cadastrados. Quem foi reativado a mao NAO e bloqueado de novo
--    (fica marcado em permissoes.banido_por_desligamento_em).
-- PASSO 1: rode este arquivo (so cria as funcoes, NAO bloqueia ninguem).
-- PASSO 2: veja quem seria bloqueado:  select * from public.gestores_admins_desligados_para_bloquear();
-- PASSO 3: se estiver certo, ligue a rotina diaria (bloco no fim, comentado).

create or replace function public.gestores_admins_desligados_para_bloquear()
returns table(perfil_id uuid, nome text, perfil text, colaborador_nome text, ultimo_dia date)
language sql stable security definer set search_path = public as $$
  select g.id, g.nome, g.perfil, c.nome,
         to_date(substring((c.dados_rescisao::jsonb)->>'ultimo_dia' from '\d{2}/\d{2}/\d{4}'), 'DD/MM/YYYY')
    from public.perfis g
    join public.perfis c on c.id::text = (g.permissoes::jsonb)->>'colaborador_vinculado_id'
   where g.perfil in ('Gestor', 'Admin')
     and g.status is distinct from 'Excluído'
     and g.id::text <> 'fa338e33-18c9-467e-bf3e-34880fd9324e'
     and coalesce((g.permissoes::jsonb)->>'banido_por_desligamento_em', '') = ''
     and c.status = 'Desligado'
     and substring((c.dados_rescisao::jsonb)->>'ultimo_dia' from '\d{2}/\d{2}/\d{4}') is not null
     and to_date(substring((c.dados_rescisao::jsonb)->>'ultimo_dia' from '\d{2}/\d{2}/\d{4}'), 'DD/MM/YYYY')
         < (now() at time zone 'America/Sao_Paulo')::date;
$$;

create or replace function public.bloquear_gestores_admins_desligados()
returns integer language plpgsql security definer set search_path = public as $$
declare r record; n integer := 0;
begin
  for r in select * from public.gestores_admins_desligados_para_bloquear() loop
    update public.perfis
       set status = 'Excluído',
           permissoes = coalesce(permissoes::jsonb, '{}'::jsonb) || jsonb_build_object('banido_por_desligamento_em', now())
     where id = r.perfil_id;
    update auth.users set banned_until = now() + interval '100 years' where id = r.perfil_id;
    n := n + 1;
  end loop;
  return n;
end $$;

revoke all on function public.gestores_admins_desligados_para_bloquear() from public, anon, authenticated;
revoke all on function public.bloquear_gestores_admins_desligados() from public, anon, authenticated;

-- PASSO 3 (so depois de conferir o PASSO 2): roda todo dia 00:10 (horario de Brasilia). Precisa da extensao pg_cron
-- (Supabase > Database > Extensions > pg_cron).
-- create extension if not exists pg_cron;
-- select cron.schedule('bloquear-gestores-admins-desligados', '10 3 * * *', $$select public.bloquear_gestores_admins_desligados()$$);
