-- =====================================================================
-- COMPRAS -> COTACAO -> MELHOR PRECO -> OK -> PEDIDO (Clara) (15/12/2026)
-- Rodar UMA vez no SQL Editor do Supabase. Pode rodar de novo (idempotente).
-- So ADICIONA colunas/tabela NOVAS. Nada existente e apagado ou mudado.
-- Depende de: compras_pedidos.sql, cotacoes.sql (ja rodados).
--
-- O que cria:
--   financeiro_fornecedores.whatsapp / email   -> numero do fornecedor (a Clara usa pra avisar e mandar o pedido)
--   compras_pedidos.etapa / cotacao_id         -> em que ponto do fluxo o pedido do gestor esta
--   cotacoes.pedido_compra_id                  -> de qual pedido do gestor veio a cotacao
--   cotacao_itens.pedido_item_id               -> de qual item do pedido veio cada item da cotacao
--   cotacao_convites.clara_*/pedido_*          -> quando a Clara avisou/mandou o pedido ao fornecedor (e erro, se houve)
--   cotacao_vencedores                         -> fornecedor escolhido por produto (automatico = menor preco; Financeiro pode trocar)
--   compras_itens_delete_fin (policy)           -> Financeiro pode tirar um item do pedido do gestor na analise
--
-- PRA DESFAZER (so as novidades):
--   drop table if exists public.cotacao_vencedores cascade;
--   alter table public.financeiro_fornecedores drop column if exists whatsapp, drop column if exists email;
--   alter table public.compras_pedidos drop column if exists etapa, drop column if exists cotacao_id;
--   alter table public.cotacoes drop column if exists pedido_compra_id;
--   alter table public.cotacao_itens drop column if exists pedido_item_id;
--   alter table public.cotacao_convites drop column if exists clara_enviado_em, drop column if exists clara_erro,
--       drop column if exists pedido_enviado_em, drop column if exists pedido_erro;
-- =====================================================================

-- 1) Numero/e-mail do fornecedor (a Clara so avisa quem tiver WhatsApp cadastrado)
alter table public.financeiro_fornecedores add column if not exists whatsapp text;
alter table public.financeiro_fornecedores add column if not exists email text;

-- 2) Etapa do pedido do gestor (sem mexer no "status" que ja existe)
--    null = como antes | 'em_cotacao' = aprovado e cotando | 'aguardando_ok' = todos responderam | 'pedido_feito' = Financeiro deu o OK
alter table public.compras_pedidos add column if not exists etapa text;
alter table public.compras_pedidos add column if not exists cotacao_id uuid;

-- 3) Ligacao cotacao <-> pedido
alter table public.cotacoes add column if not exists pedido_compra_id uuid;
alter table public.cotacao_itens add column if not exists pedido_item_id uuid;

-- 4) Controle do envio pela Clara em cada fornecedor
alter table public.cotacao_convites add column if not exists clara_enviado_em timestamptz;
alter table public.cotacao_convites add column if not exists clara_erro text;
alter table public.cotacao_convites add column if not exists pedido_enviado_em timestamptz;
alter table public.cotacao_convites add column if not exists pedido_erro text;

-- 5) Quem ganhou cada produto da cotacao (so Financeiro enxerga)
create table if not exists public.cotacao_vencedores (
  cotacao_id uuid not null references public.cotacoes(id) on delete cascade,
  item_id uuid not null references public.cotacao_itens(id) on delete cascade,
  convite_id uuid not null references public.cotacao_convites(id) on delete cascade,
  valor_unitario numeric not null check (valor_unitario >= 0),
  automatico boolean not null default true,      -- true = o sistema escolheu o menor preco; false = Financeiro trocou
  definido_por text,
  definido_em timestamptz not null default now(),
  primary key (cotacao_id, item_id)
);
create index if not exists cotacao_vencedores_conv on public.cotacao_vencedores (convite_id);
alter table public.cotacao_vencedores enable row level security;
drop policy if exists cotacao_vencedores_fin on public.cotacao_vencedores;
create policy cotacao_vencedores_fin on public.cotacao_vencedores for all to authenticated
  using (public.eh_usuario_financeiro()) with check (public.eh_usuario_financeiro());

-- 5b) Financeiro pode tirar um item do pedido do gestor ao analisar (antes so editava). So Financeiro.
drop policy if exists compras_itens_delete_fin on public.compras_pedido_itens;
create policy compras_itens_delete_fin on public.compras_pedido_itens for delete to authenticated
  using (public.eh_usuario_financeiro());

-- 6) Conferencia (so leitura): deve listar as colunas novas
-- select table_name, column_name from information_schema.columns
--  where table_schema='public' and column_name in ('whatsapp','etapa','pedido_compra_id','pedido_item_id','clara_enviado_em','pedido_enviado_em')
--    and table_name in ('financeiro_fornecedores','compras_pedidos','cotacoes','cotacao_itens','cotacao_convites');
