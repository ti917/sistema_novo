-- Patricia Aparecida Bernardo: insalubridade 40%
-- Mexe SOMENTE na chave "insalubridade" do cadastro dela (o resto do cadastro fica igual).
-- Passo 1: rode só este SELECT e confira que veio UMA linha (ela mesma) e qual é a insalubridade atual.
select id, status, dados_admissao->>'cargo' as cargo, dados_admissao->>'insalubridade' as insalubridade_atual
from perfis
where to_jsonb(perfis)::text ilike '%PATRICIA APARECIDA BERNARDO%';

-- Passo 2: só depois de conferir, rode este UPDATE (selecione apenas ele e clique em Run).
update perfis
set dados_admissao = jsonb_set(dados_admissao, '{insalubridade}', '"40%"'::jsonb, true)
where to_jsonb(perfis)::text ilike '%PATRICIA APARECIDA BERNARDO%'
  and dados_admissao is not null
returning id, dados_admissao->>'insalubridade' as insalubridade_nova;

-- Para desfazer (volta ao que estava: não recebia):
--   update perfis set dados_admissao = jsonb_set(dados_admissao, '{insalubridade}', '"0%"'::jsonb, true)
--   where id = '<id do passo 1>';
