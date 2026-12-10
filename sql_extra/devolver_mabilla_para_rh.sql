-- Devolve a MABILLA LIMA NUNES para as Solicitações do RH (Pendências RH) como "Rescisão Pendente".
-- Ela tinha sido concluída sozinha pela regra antiga de pedido em experiência (já removida).
-- Rode UM bloco por vez no SQL Editor do Supabase. Nada é apagado: só o status e 2 marcas de conclusão automática.

-- 1) CONFERIR (somente leitura) -> deve voltar 1 linha com concluido_por = 'Automático (pedido em experiência)'
select id, nome, status, status_aprovacao,
       dados_rescisao->>'concluido_por' as concluido_por,
       dados_rescisao->>'tipo' as tipo,
       dados_rescisao->>'ultimo_dia' as ultimo_dia
from perfis
where nome ilike 'MABILLA LIMA NUNES'
  and dados_rescisao->>'concluido_por' like 'Autom%';

-- 2) DEVOLVER AO RH (só depois de conferir o passo 1)
update perfis
set status = 'Ativo',
    status_aprovacao = 'Rescisão Pendente',
    dados_rescisao = (dados_rescisao - 'concluido_por' - 'assinatura_dispensada')
where nome ilike 'MABILLA LIMA NUNES'
  and dados_rescisao->>'concluido_por' like 'Autom%'
returning id, nome, status, status_aprovacao;
