-- Monitor de Bloqueios dos Gestores (10/12/2026)
-- So CRIA uma tabela e uma funcao novas. Nao altera nem apaga nada que ja existe.
-- Guarda, por dia, o que o sistema MOSTROU a cada gestor: aviso (antes de bloquear), bloqueio ou liberacao do RH,
-- para Contrato de Trabalho, Prorrogacao, Avaliacao de Experiencia e Avaliacao de Desempenho.
-- So o Admin do RH enxerga (RLS). O gestor so consegue gravar o proprio registro, pela funcao abaixo.
-- Desfazer (se precisar): drop function public.registrar_avisos_gestor(text, jsonb); drop table public.gestor_avisos_log;

create table if not exists public.gestor_avisos_log (
  id uuid primary key default gen_random_uuid(),
  dia date not null default ((now() at time zone 'America/Sao_Paulo')::date),
  gestor_id uuid not null,
  gestor_nome text,
  gestor_unidade text,
  tipo text not null,            -- Contrato de Trabalho | Prorrogação de Contrato | Avaliação de Experiência | Avaliação de Desempenho
  colab_id uuid,
  colab_chave text not null default '',
  colab_nome text,
  colab_unidade text,
  situacao text not null,        -- Aviso | Bloqueado | Liberado pelo RH | Sem pendência
  dias_para_bloqueio int,        -- quantos dias faltavam pra bloquear (0 ou negativo = ja venceu)
  detalhe text,
  canal text,                    -- como o gestor recebeu (tarja, pop-up, painel...)
  vezes int not null default 1,  -- quantas vezes a checagem rodou e mostrou isso no dia (aprox.)
  primeira_exibicao timestamptz not null default now(),
  ultima_exibicao timestamptz not null default now()
);
create unique index if not exists ux_gestor_avisos_log
  on public.gestor_avisos_log (dia, gestor_id, tipo, situacao, colab_chave);
create index if not exists idx_gestor_avisos_dia on public.gestor_avisos_log (dia desc);
create index if not exists idx_gestor_avisos_gestor on public.gestor_avisos_log (gestor_id, dia desc);

alter table public.gestor_avisos_log enable row level security;
drop policy if exists "gestor_avisos_admin_select" on public.gestor_avisos_log;
create policy "gestor_avisos_admin_select" on public.gestor_avisos_log for select to authenticated
  using (exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin'));
-- (sem policy de insert/update/delete: ninguem grava direto; so a funcao abaixo)

create or replace function public.registrar_avisos_gestor(p_tipo text, p_itens jsonb)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_nome text;
  v_unid text;
  it jsonb;
begin
  if v_uid is null then return; end if;
  select nome, unidade into v_nome, v_unid from public.perfis where id = v_uid and perfil = 'Gestor';
  if not found then return; end if;   -- so Gestor registra
  if p_tipo is null or length(p_tipo) = 0 then return; end if;

  if p_itens is null or jsonb_typeof(p_itens) <> 'array' or jsonb_array_length(p_itens) = 0 then
    -- checagem rodou e nao achou pendencia: guarda o "sem pendencia" (prova que o gestor abriu o sistema e nada estava pendente)
    insert into public.gestor_avisos_log (gestor_id, gestor_nome, gestor_unidade, tipo, situacao, colab_chave)
    values (v_uid, v_nome, v_unid, p_tipo, 'Sem pendência', '')
    on conflict (dia, gestor_id, tipo, situacao, colab_chave)
    do update set vezes = public.gestor_avisos_log.vezes + 1, ultima_exibicao = now();
    return;
  end if;

  for it in select * from jsonb_array_elements(p_itens) loop
    insert into public.gestor_avisos_log
      (gestor_id, gestor_nome, gestor_unidade, tipo, colab_id, colab_chave, colab_nome, colab_unidade, situacao, dias_para_bloqueio, detalhe, canal)
    values (
      v_uid, v_nome, v_unid, p_tipo,
      nullif(it->>'colab_id','')::uuid, coalesce(it->>'colab_id',''),
      left(it->>'colab_nome', 200), left(it->>'colab_unidade', 200),
      coalesce(nullif(it->>'situacao',''), 'Aviso'),
      nullif(it->>'dias','')::int, left(it->>'detalhe', 500), left(it->>'canal', 200)
    )
    on conflict (dia, gestor_id, tipo, situacao, colab_chave)
    do update set vezes = public.gestor_avisos_log.vezes + 1,
                  ultima_exibicao = now(),
                  dias_para_bloqueio = excluded.dias_para_bloqueio,
                  detalhe = excluded.detalhe,
                  canal = excluded.canal;
  end loop;
end;
$$;
revoke all on function public.registrar_avisos_gestor(text, jsonb) from public;
grant execute on function public.registrar_avisos_gestor(text, jsonb) to authenticated;

notify pgrst, 'reload schema';
