-- =====================================================================
-- LIMPAR OS PONTOS DE TESTE DO ITALO GOZZI (tudo ANTES de 27/11/2026)
-- Rodar no SQL Editor do Supabase, uma vez.
--
-- SEGURANÇA:
--  * Só mexe no colaborador ITALO GOZZI (aborta se não achar exatamente 1).
--  * Só apaga registros ANTERIORES a 27/11/2026. De 27/11 em diante fica tudo.
--  * ANTES de apagar, copia tudo para tabelas de backup (bkp_ponto_italo_*),
--    então dá para restaurar se precisar.
--  * Tudo numa única transação: se algo falhar, nada é apagado.
-- =====================================================================

-- PASSO 1 (só leitura): confira o que será apagado. Rode este SELECT sozinho antes, se quiser.
-- select count(*) as dias_pontos_diarios, min(data), max(data)
--   from public.pontos_diarios_whatsapp
--  where nome_colaborador ilike 'ITALO GOZZI%' and data < '2026-11-27';

begin;

do $$
declare v_ids uuid[]; v_id uuid; v_dias int; v_batidas int;
begin
  select array_agg(distinct colaborador_id) into v_ids
    from public.pontos_diarios_whatsapp
   where nome_colaborador ilike 'ITALO GOZZI%';
  if v_ids is null or array_length(v_ids, 1) <> 1 then
    raise exception 'Não achei exatamente 1 colaborador ITALO GOZZI (achei %). Nada foi apagado.', coalesce(array_length(v_ids, 1), 0);
  end if;
  v_id := v_ids[1];

  -- Backup (cópia exata das linhas que serão apagadas)
  execute format('create table if not exists public.bkp_ponto_italo_diarios as select * from public.pontos_diarios_whatsapp where false');
  execute format('create table if not exists public.bkp_ponto_italo_batidas as select * from public.ponto_batidas where false');
  insert into public.bkp_ponto_italo_diarios
    select * from public.pontos_diarios_whatsapp where colaborador_id = v_id and data < '2026-11-27';
  insert into public.bkp_ponto_italo_batidas
    select * from public.ponto_batidas where colaborador_id = v_id and data_hora < '2026-11-27 00:00:00-03';

  -- Apaga só o que veio ANTES de 27/11/2026
  delete from public.pontos_diarios_whatsapp where colaborador_id = v_id and data < '2026-11-27';
  get diagnostics v_dias = row_count;
  delete from public.ponto_batidas where colaborador_id = v_id and data_hora < '2026-11-27 00:00:00-03';
  get diagnostics v_batidas = row_count;

  raise notice 'Apagados: % dia(s) em pontos_diarios_whatsapp e % batida(s) em ponto_batidas (backup em bkp_ponto_italo_*).', v_dias, v_batidas;
end $$;

commit;
