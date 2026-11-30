-- SOMENTE CONSULTA (select). Não altera nada.
-- Objetivo: achar o relatório do gestor que "sumiu" depois de salvar rascunho.

-- 1) Tudo que foi mexido nos últimos 7 dias (do mais recente para o mais antigo).
--    "tamanho_texto" mostra se o conteúdo está preenchido; "devolvido_em" mostra se veio de uma devolução do financeiro.
select id, gestor_nome, titulo, mes_referencia, unidade, status,
       length(coalesce(conteudo_html,'')) as tamanho_texto,
       jsonb_array_length(coalesce(imagens,'[]'::jsonb)) as qtd_imagens,
       enviado_em, devolvido_em, devolvido_por, left(motivo_devolucao, 80) as motivo, criado_em, atualizado_em
from relatorios_atividades
where atualizado_em > now() - interval '7 days'
order by atualizado_em desc;

-- 2) Se souber o nome do gestor, troque NOME abaixo e rode (mostra TODOS os relatórios dele, de qualquer data).
-- select id, titulo, mes_referencia, unidade, status, length(coalesce(conteudo_html,'')) as tamanho_texto,
--        enviado_em, devolvido_em, atualizado_em
-- from relatorios_atividades
-- where gestor_nome ilike '%NOME%'
-- order by atualizado_em desc;
