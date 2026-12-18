-- Liga o PONTO e o UNIFORME ao Log de Auditoria do RH (18/12/2026).
-- Reaproveita a funcao fn_auditoria() (a mesma do trg_auditoria de perfis, ausencias etc.), que grava
-- em public.auditoria: quem mudou, quando e o que mudou (de -> para). So ADICIONA gatilhos; nao mexe em dados.
-- Se alguma tabela nao existir, e' pulada. Pode rodar mais de uma vez.
-- PRA DESFAZER: drop trigger trg_auditoria on <tabela>;
--
-- ponto_batidas e pontos_diarios_whatsapp: so UPDATE e DELETE (a batida nova entra sozinha, toda hora;
-- o que interessa e' saber se alguem EDITOU ou APAGOU uma batida/registro).
-- As demais: INSERT, UPDATE e DELETE.

do $$
declare
  t text;
  so_edicao text[] := array['ponto_batidas', 'pontos_diarios_whatsapp'];
  completas text[] := array[
    'banco_horas_fechamentos',
    'config_tolerancia_ponto',
    'config_ponto_whatsapp',
    'uniforme_pedidos',
    'uniforme_aprovadores'
  ];
begin
  foreach t in array so_edicao loop
    if to_regclass('public.' || t) is null then
      raise notice 'Tabela % nao existe - pulada', t;
      continue;
    end if;
    execute format('drop trigger if exists trg_auditoria on public.%I', t);
    execute format(
      'create trigger trg_auditoria after update or delete on public.%I '
      'for each row execute function public.fn_auditoria()', t);
  end loop;

  foreach t in array completas loop
    if to_regclass('public.' || t) is null then
      raise notice 'Tabela % nao existe - pulada', t;
      continue;
    end if;
    execute format('drop trigger if exists trg_auditoria on public.%I', t);
    execute format(
      'create trigger trg_auditoria after insert or update or delete on public.%I '
      'for each row execute function public.fn_auditoria()', t);
  end loop;
end $$;
