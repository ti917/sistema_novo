-- Alinha com a Tabela Salarial quem está com 0% no CADASTRO mas a TABELA do cargo/unidade diz 40%.
-- Só ATIVOS. Mexe SOMENTE na chave "insalubridade" (o resto do cadastro fica igual).
-- Esperado: 20 pessoas (Auxiliar de Limpeza, Encarregado Serviços Gerais, Coletor, Enfermeiro).

-- Passo 1: rode só este SELECT e confira a lista (deve vir 20 linhas).
select p.id, p.nome, p.unidade, p.dados_admissao->>'cargo' as cargo, p.dados_admissao->>'insalubridade' as cadastro_atual, s.insalubridade as tabela
from perfis p
join salarios_base s on s.empresa = p.empresa and s.unidade = p.unidade and s.cargo = p.dados_admissao->>'cargo'
where p.dados_admissao is not null
  and coalesce(p.status,'') not in ('Desligado','Pendente','Aguardando Liberação de Vaga')
  and p.dados_admissao->>'insalubridade' = '0%'
  and s.insalubridade = '40%'
order by p.unidade, p.nome;

-- Passo 2: só depois de conferir, rode este UPDATE (selecione apenas ele e clique em Run).
update perfis p
set dados_admissao = jsonb_set(p.dados_admissao, '{insalubridade}', '"40%"'::jsonb, true)
from salarios_base s
where s.empresa = p.empresa and s.unidade = p.unidade and s.cargo = p.dados_admissao->>'cargo'
  and p.dados_admissao is not null
  and coalesce(p.status,'') not in ('Desligado','Pendente','Aguardando Liberação de Vaga')
  and p.dados_admissao->>'insalubridade' = '0%'
  and s.insalubridade = '40%'
returning p.nome, p.unidade, p.dados_admissao->>'insalubridade' as insalubridade_nova;

-- Para desfazer (volta esses mesmos para 0%): troque '40%' por '0%' no SET e use o id do passo 1.
