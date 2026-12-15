-- Log periodico da HORA LEGAL (parecer da advogada, item g). SO ADICIONA: 1 tabela nova, imutavel, com RLS.
-- O script scripts/ponto_monitor/hora_legal.py (GitHub Actions, a cada 15 min) compara a hora do servidor do banco
-- com o NTP do Observatorio Nacional e grava aqui: data/hora, fonte e diferenca. Nenhum dado de colaborador.
begin;

create table if not exists public.ponto_hora_legal_log (
  id bigint generated always as identity primary key,
  verificado_em timestamptz not null default now(),     -- hora do SERVIDOR do banco no momento do registro
  hora_referencia timestamptz,                          -- hora legal (NTP Observatorio Nacional) estimada no mesmo instante
  diferenca_ms bigint generated always as (
    case when hora_referencia is null then null
         else round(extract(epoch from (verificado_em - hora_referencia)) * 1000)::bigint end
  ) stored,                                              -- positivo = servidor adiantado
  fonte text,
  rtt_ms integer,
  erro text
);

alter table public.ponto_hora_legal_log enable row level security;

drop policy if exists phl_admin_select on public.ponto_hora_legal_log;
create policy phl_admin_select on public.ponto_hora_legal_log for select to authenticated
  using (exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin'));

-- imutavel: ninguem altera nem apaga (a chave service_role do robo so insere)
create or replace function public.phl_imutavel() returns trigger language plpgsql as $$
begin raise exception 'ponto_hora_legal_log e imutavel'; end $$;
drop trigger if exists trg_phl_imutavel on public.ponto_hora_legal_log;
create trigger trg_phl_imutavel before update or delete on public.ponto_hora_legal_log
  for each row execute function public.phl_imutavel();

commit;
