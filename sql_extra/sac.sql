-- =====================================================================
-- SAC (Serviço de Atendimento): elogio, reclamação ou melhoria, enviado
-- pelo QR Code de cada unidade. SÓ CRIA COISAS NOVAS (não altera nem apaga
-- nada que já existe). Pode rodar mais de uma vez.
--
-- O que cria:
--   sac_manifestacoes  -> o que as pessoas enviam pelo QR Code
--   sac_respostas      -> histórico das respostas da equipe
--   eh_usuario_sac()   -> quem pode ver o SAC (Super Admin ou módulo SAC liberado)
--   sac_unidade_publica(text) -> a página pública descobre a unidade do QR
--   sac_enviar(...)    -> a página pública grava a manifestação (sem login)
-- =====================================================================

-- 1) quem pode acessar o SAC
create or replace function public.eh_usuario_sac()
returns boolean language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.perfis p
    where p.id = auth.uid()
      and (p.id = 'fa338e33-18c9-467e-bf3e-34880fd9324e'
           or p.permissoes->>'sistemas_permitidos' in ('SAC', 'RH_SAC', 'Todos'))
  )
$$;
revoke all on function public.eh_usuario_sac() from public, anon;
grant execute on function public.eh_usuario_sac() to authenticated;

-- 2) tabelas
create table if not exists public.sac_manifestacoes (
  id            uuid primary key default gen_random_uuid(),
  protocolo     text not null unique default ('SAC-' || to_char(now(), 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 5))),
  unidade_id    text,   -- id da unidade (unidades_oficiais.id é número): guardado como texto
  unidade_nome  text not null,
  empresa       text,
  tipo          text not null check (tipo in ('elogio', 'reclamacao', 'melhoria')),
  mensagem      text not null check (char_length(mensagem) between 5 and 4000),
  nome          text,
  email         text not null,
  status        text not null default 'novo' check (status in ('novo', 'em_andamento', 'respondido', 'arquivado')),
  criado_em     timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);
-- correção: a 1ª versão criou unidade_id como uuid, mas o id das unidades é número. Converte (a tabela está vazia/sem uso).
do $$
begin
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'sac_manifestacoes' and column_name = 'unidade_id' and data_type = 'uuid') then
    drop index if exists public.sac_manifestacoes_unidade_idx;
    alter table public.sac_manifestacoes alter column unidade_id type text using unidade_id::text;
  end if;
end $$;
create index if not exists sac_manifestacoes_criado_idx on public.sac_manifestacoes (criado_em desc);
create index if not exists sac_manifestacoes_unidade_idx on public.sac_manifestacoes (unidade_id);

create table if not exists public.sac_respostas (
  id              uuid primary key default gen_random_uuid(),
  manifestacao_id uuid not null references public.sac_manifestacoes(id) on delete cascade,
  texto           text not null,
  enviado_por     text,
  email_enviado   boolean not null default false,
  email_erro      text,
  criado_em       timestamptz not null default now()
);
create index if not exists sac_respostas_manif_idx on public.sac_respostas (manifestacao_id, criado_em);

-- 3) segurança: só quem tem o módulo SAC mexe nas tabelas (a página pública usa a função sac_enviar abaixo)
alter table public.sac_manifestacoes enable row level security;
alter table public.sac_respostas     enable row level security;

drop policy if exists sac_manifestacoes_sac on public.sac_manifestacoes;
create policy sac_manifestacoes_sac on public.sac_manifestacoes
  for all to authenticated using (public.eh_usuario_sac()) with check (public.eh_usuario_sac());

drop policy if exists sac_respostas_sac on public.sac_respostas;
create policy sac_respostas_sac on public.sac_respostas
  for all to authenticated using (public.eh_usuario_sac()) with check (public.eh_usuario_sac());

-- remove as versões antigas das funções (que recebiam uuid)
drop function if exists public.sac_unidade_publica(uuid);
drop function if exists public.sac_enviar(uuid, text, text, text, text);

-- 4) a unidade lida do QR Code (devolve só o nome e a empresa, nada mais)
create or replace function public.sac_unidade_publica(p_unidade text)
returns jsonb language plpgsql stable security definer set search_path = public
as $$
declare v record;
begin
  select id, nome, empresa into v from public.unidades_oficiais where id::text = p_unidade and coalesce(ativo, true) = true;
  if not found then return jsonb_build_object('ok', false); end if;
  return jsonb_build_object('ok', true, 'id', v.id, 'nome', v.nome, 'empresa', v.empresa);
end $$;
revoke all on function public.sac_unidade_publica(text) from public;
grant execute on function public.sac_unidade_publica(text) to anon, authenticated;

-- 5) grava a manifestação vinda do QR Code (sem login). Valida tudo e limita abuso.
create or replace function public.sac_enviar(p_unidade text, p_tipo text, p_mensagem text, p_nome text, p_email text)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v record; v_msg text := btrim(coalesce(p_mensagem, '')); v_mail text := lower(btrim(coalesce(p_email, '')));
  v_nome text := nullif(btrim(coalesce(p_nome, '')), ''); v_prot text; v_recentes int;
begin
  if p_tipo not in ('elogio', 'reclamacao', 'melhoria') then return jsonb_build_object('ok', false, 'erro', 'Escolha o tipo da mensagem.'); end if;
  if char_length(v_msg) < 5 then return jsonb_build_object('ok', false, 'erro', 'Escreva a sua mensagem.'); end if;
  if char_length(v_msg) > 4000 then return jsonb_build_object('ok', false, 'erro', 'A mensagem está muito longa.'); end if;
  if v_mail !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or char_length(v_mail) > 160 then return jsonb_build_object('ok', false, 'erro', 'Informe um e-mail válido.'); end if;
  if v_nome is not null and char_length(v_nome) > 120 then v_nome := left(v_nome, 120); end if;
  select id, nome, empresa into v from public.unidades_oficiais where id::text = p_unidade and coalesce(ativo, true) = true;
  if not found then return jsonb_build_object('ok', false, 'erro', 'Unidade não encontrada. Leia o QR Code novamente.'); end if;
  -- limite simples contra spam: no máximo 5 envios por e-mail por hora
  select count(*) into v_recentes from public.sac_manifestacoes where email = v_mail and criado_em > now() - interval '1 hour';
  if v_recentes >= 5 then return jsonb_build_object('ok', false, 'erro', 'Você enviou várias mensagens seguidas. Tente de novo mais tarde.'); end if;
  insert into public.sac_manifestacoes (unidade_id, unidade_nome, empresa, tipo, mensagem, nome, email)
  values (v.id::text, v.nome, v.empresa, p_tipo, v_msg, v_nome, v_mail) returning protocolo into v_prot;
  return jsonb_build_object('ok', true, 'protocolo', v_prot);
end $$;
revoke all on function public.sac_enviar(text, text, text, text, text) from public;
grant execute on function public.sac_enviar(text, text, text, text, text) to anon, authenticated;

notify pgrst, 'reload schema';
