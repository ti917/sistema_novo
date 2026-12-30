-- Quem entrega o pedido de compra e a previsão de chegada.
-- Aditivo e seguro para rodar mais de uma vez: só cria as colunas se não existirem. Não apaga nem altera dados.
ALTER TABLE public.compras_pedidos ADD COLUMN IF NOT EXISTS entrega_por text;          -- 'fornecedor' | 'operacional'
ALTER TABLE public.compras_pedidos ADD COLUMN IF NOT EXISTS entrega_previsao date;     -- previsão de chegada (opcional)
