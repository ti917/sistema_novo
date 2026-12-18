-- Liga as tabelas de COMPRAS / COTACAO ao log de auditoria do Financeiro (18/12/2026).
-- Reaproveita a funcao fn_soulfin_log() que ja grava o log das outras tabelas do Financeiro.
-- So ADICIONA gatilhos (nao mexe em dados). Se alguma tabela nao existir, e' pulada.
-- Pode rodar mais de uma vez. PRA DESFAZER: drop trigger trg_logfin_<tabela> on <tabela>;
-- Fica de fora de proposito: cotacao_convites e cotacao_respostas (tem token do link e
-- muda a cada visita do fornecedor) e almoxarifado_itens (atualiza sozinho a cada NF).

do $$
declare
  t text;
  tabelas text[] := array[
    'compras_pedidos',
    'compras_pedido_itens',
    'compras_pedido_valores',
    'compras_teto',
    'compras_vinculos',
    'cotacoes',
    'cotacao_vencedores',
    'financeiro_comprovantes_pendentes'
  ];
begin
  foreach t in array tabelas loop
    if to_regclass('public.' || t) is null then
      raise notice 'Tabela % nao existe - pulada', t;
      continue;
    end if;
    execute format('drop trigger if exists trg_logfin_%1$s on public.%1$I', t);
    execute format(
      'create trigger trg_logfin_%1$s after insert or update or delete on public.%1$I '
      'for each row execute function public.fn_soulfin_log()', t);
  end loop;
end $$;
