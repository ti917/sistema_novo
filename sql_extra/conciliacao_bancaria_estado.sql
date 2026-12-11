-- =====================================================================
-- CONCILIAÇÃO BANCÁRIA: guardar no banco o que o Financeiro já vinculou/ignorou (11/12/2026)
-- Rodar UMA vez no SQL Editor do Supabase. Pode rodar de novo sem problema (é idempotente).
--
-- Antes isso ficava só no navegador de quem clicou (se trocasse de computador ou limpasse o cache, perdia tudo).
-- Agora fica numa tabela NOVA, igual pra todos do Financeiro. Nada existente é alterado.
--
--   tipo   = o que é:  cb_vinculos_v1 (movimento do extrato x lançamento), cb_ignorados_v1, cb_rejeitados_v1, cb_sugestoes_v1
--   chave  = identifica o movimento do extrato (data|valor|texto)
--   valor  = o que foi guardado (ex.: "lanc123" no vínculo)
--
-- Quem acessa: só o Financeiro (mesma regra do resto do financeiro.html: public.eh_usuario_financeiro()).
--
-- PRA DESFAZER (só esta tabela nova):
--   drop table if exists public.financeiro_conciliacao_estado cascade;
-- =====================================================================

-- A função "é do Financeiro?" já existe no seu banco (usada pelas Compras e outras telas).
-- Esta checagem só cria se estiver FALTANDO; se já existir, NÃO mexe nela.
do $$
begin
  if not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                 where n.nspname = 'public' and p.proname = 'eh_usuario_financeiro') then
    raise exception 'Falta a função public.eh_usuario_financeiro(). Rode antes o sql_extra/compras_pedidos.sql (passo 0 dele cria a função).';
  end if;
end $$;

create table if not exists public.financeiro_conciliacao_estado (
    tipo       text not null,
    chave      text not null,
    valor      jsonb,
    criado_por text,
    criado_em  timestamptz not null default now(),
    primary key (tipo, chave)
);

alter table public.financeiro_conciliacao_estado enable row level security;
drop policy if exists conc_estado_fin on public.financeiro_conciliacao_estado;
create policy conc_estado_fin on public.financeiro_conciliacao_estado for all to authenticated
    using (public.eh_usuario_financeiro()) with check (public.eh_usuario_financeiro());
