-- SOMENTE CONSULTA (select). Não altera nada. Rode um bloco por vez.

-- 1) Quantas pessoas estão com o interruptor da Clara LIGADO x DESLIGADO
select lembrete_ponto_clara as ligado, count(*) as pessoas
from config_ponto_whatsapp
group by lembrete_ponto_clara;

-- 2) Quem está LIGADO (todas as colunas da configuração)
select * from config_ponto_whatsapp where lembrete_ponto_clara = true;

-- 3) Cobranças que a Clara já registrou nas últimas 48h (vazio = ainda não cobrou ninguém)
select colaborador_id, data, tipo, resultado, wamid, criado_em
from ponto_lembretes_clara
where criado_em > now() - interval '2 days'
order by criado_em desc;

-- 4) Mensagens de WhatsApp enviadas hoje/ontem pelo template da cobrança
select * from mensagens_whatsapp_log
where created_at > now() - interval '2 days'
  and (template ilike '%lembrete_ponto%' or mensagem ilike '%ponto de%')
order by created_at desc
limit 20;
