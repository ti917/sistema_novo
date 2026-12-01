-- 01/12/2026: NFS-e emitidas PELA Soul (prestadora) que ficaram em "Notas Recebidas" porque o cliente
-- (ex.: Santa Casa de Chavantes / HMVP) esta cadastrado como unidade. Passa para "Notas Enviadas".
-- Nao apaga nada, so' troca a coluna direcao. Rode no SQL Editor do Supabase.

-- 1) CONFERIR primeiro (so' le): quais notas vao mudar
select numero, serie, emitente_nome, emitente_cnpj, destinatario_nome, valor_total, data_emissao, direcao
from public.nfecloud_documentos
where tipo = 'NFSe' and direcao = 'recebida'
  and left(regexp_replace(emitente_cnpj, '\D', '', 'g'), 8) = '48052632'
  and left(regexp_replace(coalesce(destinatario_cnpj,''), '\D', '', 'g'), 8) <> '48052632'
order by data_emissao desc;

-- 2) Se a lista acima estiver certa (so' notas emitidas pela Soul Facilities), rode:
update public.nfecloud_documentos
set direcao = 'enviada'
where tipo = 'NFSe' and direcao = 'recebida'
  and left(regexp_replace(emitente_cnpj, '\D', '', 'g'), 8) = '48052632'
  and left(regexp_replace(coalesce(destinatario_cnpj,''), '\D', '', 'g'), 8) <> '48052632';
