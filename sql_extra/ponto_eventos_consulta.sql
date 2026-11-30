-- SOMENTE LEITURA. Mostra como estao ponto_eventos e a ligacao admin -> colaborador,
-- para eu montar o gatilho que grava o CPF de quem fez cada operacao (AFD tipos 2/4/5).
select column_name, data_type, is_nullable
from information_schema.columns
where table_schema='public' and table_name in ('ponto_eventos')
order by ordinal_position;

select tipo_afd, count(*) from public.ponto_eventos group by 1 order by 1;

select column_name, data_type
from information_schema.columns
where table_schema='public' and table_name='perfis'
  and (column_name ilike '%cpf%' or column_name ilike '%vincul%' or column_name ilike '%auth%' or column_name in ('id','cargo','role','perfil'))
order by 1;
