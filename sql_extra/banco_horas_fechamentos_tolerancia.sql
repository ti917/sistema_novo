-- Guarda, em cada Fechamento do Banco de Horas, a regra de tolerância do ponto vigente na hora do fechamento.
-- Depois de fechado, os dias daquele período continuam sendo calculados com ESSA regra, mesmo que a configuração mude.
-- Só ADICIONA uma coluna e preenche ela nos fechamentos que já existem. Não apaga nem altera nenhum outro dado.
begin;

alter table public.banco_horas_fechamentos
  add column if not exists tolerancia_cfg jsonb;

-- Fechamentos que já existem (e ainda não guardam a regra): congela com a regra de hoje (5 min por batida / 10 no dia).
update public.banco_horas_fechamentos
   set tolerancia_cfg = jsonb_build_object(
         'gravado_em', now(),
         'linhas', (select coalesce(jsonb_agg(to_jsonb(c)), '[]'::jsonb) from public.config_tolerancia_ponto c)
       )
 where tolerancia_cfg is null;

commit;
