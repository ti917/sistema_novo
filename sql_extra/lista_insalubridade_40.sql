-- SOMENTE CONSULTA (select). Não altera nada.
-- Lista os colaboradores ATIVOS que NÃO estão com insalubridade 40% no cadastro.
-- "insalubridade_cadastro" = o que está gravado na ficha da pessoa (vazio = nunca preenchido).
-- "insalubridade_tabela"   = o que a Tabela Salarial (cargo + unidade) diz; a ficha usa a da tabela quando o cadastro está vazio.
select
  p.nome,
  p.empresa,
  p.unidade,
  p.dados_admissao->>'cargo'                         as cargo,
  coalesce(nullif(p.dados_admissao->>'insalubridade',''), '(vazio)') as insalubridade_cadastro,
  coalesce(s.insalubridade, '(sem tabela)')          as insalubridade_tabela
from perfis p
left join salarios_base s
  on s.empresa = p.empresa and s.unidade = p.unidade and s.cargo = p.dados_admissao->>'cargo'
where p.dados_admissao is not null
  and coalesce(p.status,'') not in ('Desligado','Pendente','Aguardando Liberação de Vaga')
  and coalesce(nullif(p.dados_admissao->>'insalubridade',''), s.insalubridade, '0%') <> '40%'
order by p.unidade, p.nome;
