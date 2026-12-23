-- =====================================================================
-- E-MAIL DA CONTABILIDADE POR EMPRESA
-- As Edge Functions enviar-email-alteracoesdados, enviar-email-ausencia e enviar-email-cat passam a ler
-- o destino em config_sistema (chave 'empresas_email_contabilidade'), cadastrado em
-- Super Admin > Empresas > Contabilidade. Nada fica fixo no código.
--
-- Este SQL só CRIA a chave (se ainda não existir) com o que o sistema faz hoje:
--   - SOUL GESTÃO, VILLAC e toda empresa já cadastrada -> contabilidade OBSA (rh@obsa.com.br)
--   - SOUL GESTÃO também recebe os e-mails do RH que aparecem no texto do aviso de alteração cadastral
--   - "__padrao__" = usado só se alguma tela antiga não informar a empresa
-- Não altera nem apaga nada. Se a chave já existir, não faz nada. Pode rodar mais de uma vez.
-- =====================================================================
insert into public.config_sistema (chave, valor)
select 'empresas_email_contabilidade', (
  (
    select jsonb_object_agg(n.nome, jsonb_build_object('emails', 'rh@obsa.com.br', 'nome', 'OBSA'))
    from (
      select distinct upper(trim(x.nome)) as nome from (
        select 'SOUL GESTÃO'::text as nome
        union all select 'VILLAC'
        union all select p.nome from public.perfis p where p.perfil = 'Empresa' and coalesce(trim(p.nome), '') <> ''
      ) x
    ) n
  )
  || jsonb_build_object('__padrao__', jsonb_build_object('emails', 'rh@obsa.com.br', 'nome', 'OBSA'))
  || jsonb_build_object('SOUL GESTÃO', jsonb_build_object('emails', 'rh@obsa.com.br', 'nome', 'OBSA', 'rh_emails', 'rh@gruposoulbr.com, rhsoul@gruposoulbr.com'))
)::text
where not exists (select 1 from public.config_sistema where chave = 'empresas_email_contabilidade');

-- Conferência (só leitura): deve listar cada empresa com o e-mail da contabilidade
select e.key as empresa, e.value->>'nome' as contabilidade, e.value->>'emails' as emails, e.value->>'rh_emails' as rh_emails
from public.config_sistema c, jsonb_each(c.valor::jsonb) e
where c.chave = 'empresas_email_contabilidade'
order by 1;
