-- ============================================================================================
-- PONTO: PRODUCAO COMECA NUMA BASE NOVA (NSR a partir de 1) — parecer da Clarissa (24/12/2026)
--   "Nao apague registros. A producao comeca numa base nova, com NSR a partir de 1, so com batidas reais
--    do app e do quiosque. A base atual (batidas de teste da Clara e uso em paralelo) fica guardada a parte,
--    sem apagar nada, e nao gera AFD oficial."
--
-- O QUE FAZ (tudo numa transacao so: se qualquer conferencia falhar, NADA muda):
--   1) Renomeia as tabelas atuais para *_teste (ponto_batidas, ponto_eventos, ponto_comprovantes). Nenhuma linha
--      e apagada, alterada ou movida. A sequencia do NSR atual tambem e renomeada e fica parada.
--   2) Cria tabelas NOVAS com os nomes de sempre (o app, o quiosque, o RH, o gerador de AFD e os comprovantes
--      continuam usando os mesmos nomes), vazias, com o NSR comecando em 1.
--   3) Copia para as novas: gatilhos (hash encadeado, imutabilidade, auditoria), RLS, politicas e permissoes.
--   4) Tira a permissao de gravar nas tabelas *_teste (ficam so para consulta/guarda).
--
-- QUANDO RODAR: UMA vez, depois da ultima batida de teste e ANTES de liberar o app para todos. Leva segundos;
-- rode num horario sem batida (o quiosque/app que tentar bater exatamente nesse instante espera o bloqueio).
-- Depois de rodar: publicar a alteracao do gerador de comprovantes (pasta comprovantes/prod/) — ja esta no GitHub.
--
-- Pode rodar mais de uma vez com seguranca: se ja foi feito, ele para com aviso e nao altera nada.
-- O Supabase pode avisar "destrutivo" por causa do REVOKE/RENAME: aqui nada e apagado.
-- ============================================================================================
do $$
declare
  v_tab    text;
  v_new    text;
  r        record;
  v_def    text;
  v_n      int;
  v_cb     bigint; v_ce bigint; v_cc bigint;      -- contagens antes
  v_pol_a  int;    v_pol_b int;
  v_trg_a  int;    v_trg_b int;
  v_seq    text;
begin
  -- 0) so roda uma vez
  if to_regclass('public.ponto_batidas_teste') is not null
     or to_regclass('public.ponto_eventos_teste') is not null
     or to_regclass('public.ponto_comprovantes_teste') is not null then
    raise exception 'A separacao ja foi feita (existe tabela *_teste). Nada foi alterado.';
  end if;
  if to_regclass('public.ponto_batidas') is null or to_regclass('public.ponto_eventos') is null
     or to_regclass('public.ponto_comprovantes') is null then
    raise exception 'Faltou alguma tabela (ponto_batidas, ponto_eventos ou ponto_comprovantes). Nada foi alterado.';
  end if;

  -- 1) view/regra apontando para essas tabelas seguiria a tabela ANTIGA depois do rename: melhor parar.
  select count(*) into v_n
    from pg_depend d
    join pg_rewrite rw on rw.oid = d.objid and d.classid = 'pg_rewrite'::regclass
   where d.refobjid in ('public.ponto_batidas'::regclass, 'public.ponto_eventos'::regclass, 'public.ponto_comprovantes'::regclass)
     and rw.ev_class not in ('public.ponto_batidas'::regclass, 'public.ponto_eventos'::regclass, 'public.ponto_comprovantes'::regclass);
  if v_n > 0 then
    raise exception 'Existe view/regra que usa essas tabelas (% objeto(s)). Me avise antes de seguir. Nada foi alterado.', v_n;
  end if;

  -- 2) trava as tres tabelas (ninguem grava durante a troca) e guarda as contagens
  lock table public.ponto_batidas, public.ponto_eventos, public.ponto_comprovantes in access exclusive mode;
  select count(*) into v_cb from public.ponto_batidas;
  select count(*) into v_ce from public.ponto_eventos;
  select count(*) into v_cc from public.ponto_comprovantes;
  select count(*) into v_pol_a from pg_policies where schemaname = 'public' and tablename in ('ponto_batidas', 'ponto_eventos', 'ponto_comprovantes');
  select count(*) into v_trg_a from pg_trigger
   where not tgisinternal and tgrelid in ('public.ponto_batidas'::regclass, 'public.ponto_eventos'::regclass, 'public.ponto_comprovantes'::regclass);

  -- 3) as atuais viram *_teste (indices/constraints tambem, para os nomes ficarem livres)
  alter table public.ponto_batidas     rename to ponto_batidas_teste;
  alter table public.ponto_eventos     rename to ponto_eventos_teste;
  alter table public.ponto_comprovantes rename to ponto_comprovantes_teste;
  alter sequence public.ponto_batidas_nsr_seq rename to ponto_batidas_teste_nsr_seq;
  for r in select schemaname, indexname from pg_indexes
            where schemaname = 'public' and tablename in ('ponto_batidas_teste', 'ponto_eventos_teste', 'ponto_comprovantes_teste') loop
    execute format('alter index %I.%I rename to %I', r.schemaname, r.indexname, left(r.indexname, 52) || '_teste');
  end loop;

  -- 4) tabelas novas, vazias, mesma estrutura
  create table public.ponto_batidas (like public.ponto_batidas_teste
    including defaults including constraints including indexes including identity including generated including comments);
  create table public.ponto_eventos (like public.ponto_eventos_teste
    including defaults including constraints including indexes including generated including comments);
  create table public.ponto_comprovantes (like public.ponto_comprovantes_teste
    including defaults including constraints including indexes including generated including comments);

  -- NSR: uma sequencia so para batidas e eventos (como era), agora comecando em 1
  v_seq := pg_get_serial_sequence('public.ponto_batidas', 'nsr');
  if v_seq is distinct from 'public.ponto_batidas_nsr_seq' then
    raise exception 'A sequencia nova do NSR saiu com outro nome (%). Nada foi alterado.', v_seq;
  end if;
  perform setval('public.ponto_batidas_nsr_seq', 1, false);
  alter table public.ponto_eventos alter column nsr set default nextval('public.ponto_batidas_nsr_seq');

  -- 5) RLS e politicas
  for r in select c.relname, c.relrowsecurity, c.relforcerowsecurity from pg_class c
            where c.oid in ('public.ponto_batidas_teste'::regclass, 'public.ponto_eventos_teste'::regclass, 'public.ponto_comprovantes_teste'::regclass) loop
    v_new := regexp_replace(r.relname, '_teste$', '');
    if r.relrowsecurity then execute format('alter table public.%I enable row level security', v_new); end if;
    if r.relforcerowsecurity then execute format('alter table public.%I force row level security', v_new); end if;
  end loop;
  for r in select * from pg_policies
            where schemaname = 'public' and tablename in ('ponto_batidas_teste', 'ponto_eventos_teste', 'ponto_comprovantes_teste') loop
    execute format('create policy %I on public.%I as %s for %s to %s%s%s',
      r.policyname, regexp_replace(r.tablename, '_teste$', ''), r.permissive, r.cmd,
      (select string_agg(case when x::text = 'public' then 'public' else quote_ident(x::text) end, ', ') from unnest(r.roles) x),
      case when r.qual is not null then ' using (' || r.qual || ')' else '' end,
      case when r.with_check is not null then ' with check (' || r.with_check || ')' else '' end);
  end loop;

  -- 6) gatilhos (hash encadeado, imutabilidade, auditoria) copiados como estao
  for r in select c.relname, t.tgname, pg_get_triggerdef(t.oid) as def
             from pg_trigger t join pg_class c on c.oid = t.tgrelid
            where not t.tgisinternal
              and t.tgrelid in ('public.ponto_batidas_teste'::regclass, 'public.ponto_eventos_teste'::regclass, 'public.ponto_comprovantes_teste'::regclass) loop
    v_def := regexp_replace(r.def, ' ON (public\.)?' || r.relname || ' ', ' ON public.' || regexp_replace(r.relname, '_teste$', '') || ' ');
    if v_def = r.def then raise exception 'Nao consegui adaptar o gatilho % de %. Nada foi alterado.', r.tgname, r.relname; end if;
    execute v_def;
  end loop;

  -- 7) permissoes: as novas ganham as mesmas; as *_teste ficam sem poder gravar
  for r in select c.relname, a.grantee, a.privilege_type
             from pg_class c, lateral aclexplode(c.relacl) a
            where c.oid in ('public.ponto_batidas_teste'::regclass, 'public.ponto_eventos_teste'::regclass, 'public.ponto_comprovantes_teste'::regclass) loop
    execute format('grant %s on public.%I to %s', r.privilege_type, regexp_replace(r.relname, '_teste$', ''),
                   case when r.grantee = 0 then 'public' else quote_ident(pg_get_userbyid(r.grantee)) end);
  end loop;
  for r in select rolname from pg_roles where rolname in ('anon', 'authenticated', 'service_role') loop
    execute format('revoke insert, update, delete, truncate on public.ponto_batidas_teste, public.ponto_eventos_teste, public.ponto_comprovantes_teste from %I', r.rolname);
  end loop;
  comment on table public.ponto_batidas_teste is 'Ambiente de TESTE/uso em paralelo ate 24/12/2026. Guardado, nao gera AFD oficial (parecer da advogada).';
  comment on table public.ponto_eventos_teste is 'Ambiente de TESTE ate 24/12/2026. Guardado, nao gera AFD oficial.';
  comment on table public.ponto_comprovantes_teste is 'Ambiente de TESTE ate 24/12/2026. Guardado (PDFs em comprovantes/ do bucket ponto-fiscal).';

  -- 8) conferencias: qualquer falha desfaz tudo
  if (select count(*) from public.ponto_batidas_teste) <> v_cb
     or (select count(*) from public.ponto_eventos_teste) <> v_ce
     or (select count(*) from public.ponto_comprovantes_teste) <> v_cc then
    raise exception 'A contagem das tabelas guardadas mudou. Tudo desfeito.';
  end if;
  if (select count(*) from public.ponto_batidas) <> 0 or (select count(*) from public.ponto_eventos) <> 0
     or (select count(*) from public.ponto_comprovantes) <> 0 then
    raise exception 'As tabelas novas nao estao vazias. Tudo desfeito.';
  end if;
  select count(*) into v_pol_b from pg_policies where schemaname = 'public' and tablename in ('ponto_batidas', 'ponto_eventos', 'ponto_comprovantes');
  select count(*) into v_trg_b from pg_trigger
   where not tgisinternal and tgrelid in ('public.ponto_batidas'::regclass, 'public.ponto_eventos'::regclass, 'public.ponto_comprovantes'::regclass);
  if v_pol_b <> v_pol_a or v_trg_b <> v_trg_a then
    raise exception 'Politicas (% -> %) ou gatilhos (% -> %) nao bateram. Tudo desfeito.', v_pol_a, v_pol_b, v_trg_a, v_trg_b;
  end if;
  if (select is_called from public.ponto_batidas_nsr_seq) or (select last_value from public.ponto_batidas_nsr_seq) <> 1 then
    raise exception 'O NSR novo nao esta pronto para comecar em 1. Tudo desfeito.';
  end if;

  raise notice 'OK. Guardadas como *_teste: % batida(s), % evento(s), % comprovante(s). Producao nova vazia, proximo NSR = 1.', v_cb, v_ce, v_cc;
end $$;

-- Conferencia depois de rodar (so leitura): deve mostrar as novas com 0 e as *_teste com os numeros de antes.
select 'ponto_batidas' as tabela, count(*) as linhas from public.ponto_batidas
union all select 'ponto_eventos', count(*) from public.ponto_eventos
union all select 'ponto_comprovantes', count(*) from public.ponto_comprovantes
union all select 'ponto_batidas_teste', count(*) from public.ponto_batidas_teste
union all select 'ponto_eventos_teste', count(*) from public.ponto_eventos_teste
union all select 'ponto_comprovantes_teste', count(*) from public.ponto_comprovantes_teste;
