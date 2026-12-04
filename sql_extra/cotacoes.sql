-- =====================================================================
-- COTACOES (Financeiro) — cotacao de precos com fornecedores por link (04/12/2026)
-- So CRIA tabelas/funcoes NOVAS. Nada existente e alterado. Pode rodar de novo (idempotente).
-- Quem le/grava as tabelas: so o Financeiro (public.eh_usuario_financeiro(), ja existe no banco).
-- O fornecedor NAO tem acesso as tabelas: so as 2 funcoes abaixo, e so com o codigo (token) do convite dele.
--   cotacao_publica_obter(token)    -> devolve so os itens que o fornecedor deve cotar
--   cotacao_publica_responder(...)  -> grava valores/marca/obs dele (bloqueia se a cotacao estiver encerrada)
-- PRA DESFAZER (so as novidades):
--   drop function if exists public.cotacao_publica_obter(text), public.cotacao_publica_responder(text, jsonb, jsonb);
--   drop table if exists public.cotacao_respostas, public.cotacao_convite_itens, public.cotacao_convites,
--                         public.cotacao_itens, public.cotacoes, public.cotacao_produtos cascade;
-- =====================================================================

-- 1) Produtos que o Financeiro cadastra pra cotar (separado do catalogo dos gestores)
create table if not exists public.cotacao_produtos (
  id uuid primary key default gen_random_uuid(),
  codigo text, nome text not null, categoria text, unidade text not null default 'Unidade',
  ativo boolean not null default true, empresa text, criado_por text, criado_em timestamptz not null default now()
);
create unique index if not exists cotacao_produtos_nome_uniq on public.cotacao_produtos (lower(nome), coalesce(empresa, ''));

-- 2) A cotacao e seus itens
create table if not exists public.cotacoes (
  id uuid primary key default gen_random_uuid(),
  titulo text not null, empresa text, observacao text, prazo_resposta date,
  status text not null default 'aberta' check (status in ('aberta','encerrada')),
  criado_por text, criado_em timestamptz not null default now()
);
create table if not exists public.cotacao_itens (
  id uuid primary key default gen_random_uuid(),
  cotacao_id uuid not null references public.cotacoes(id) on delete cascade,
  produto_id uuid, codigo text, categoria text, descricao text not null, unidade text, quantidade numeric not null default 0,
  observacao text, ordem int not null default 0
);
create index if not exists cotacao_itens_cot on public.cotacao_itens (cotacao_id, ordem);

-- 3) Convite = 1 fornecedor numa cotacao, com link proprio
create table if not exists public.cotacao_convites (
  id uuid primary key default gen_random_uuid(),
  cotacao_id uuid not null references public.cotacoes(id) on delete cascade,
  fornecedor_id uuid, fornecedor_nome text not null,
  token text not null unique default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  contato_whatsapp text, contato_email text, enviado_em timestamptz, canal_envio text,
  status text not null default 'pendente' check (status in ('pendente','respondida')),
  respondido_em timestamptz, prazo_entrega text, validade_proposta text, condicao_pagamento text, frete text, obs_geral text,
  criado_em timestamptz not null default now()
);
create index if not exists cotacao_convites_cot on public.cotacao_convites (cotacao_id);
create table if not exists public.cotacao_convite_itens (
  convite_id uuid not null references public.cotacao_convites(id) on delete cascade,
  item_id uuid not null references public.cotacao_itens(id) on delete cascade,
  primary key (convite_id, item_id)
);
create table if not exists public.cotacao_respostas (
  convite_id uuid not null references public.cotacao_convites(id) on delete cascade,
  item_id uuid not null references public.cotacao_itens(id) on delete cascade,
  valor_unitario numeric check (valor_unitario is null or valor_unitario >= 0),
  marca text, observacao text, indisponivel boolean not null default false,
  atualizado_em timestamptz not null default now(),
  primary key (convite_id, item_id)
);

-- 4) Seguranca: so Financeiro nas tabelas (anon nao enxerga nada)
do $$
declare t text;
begin
  foreach t in array array['cotacao_produtos','cotacoes','cotacao_itens','cotacao_convites','cotacao_convite_itens','cotacao_respostas'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I on public.%I', t || '_fin', t);
    execute format('create policy %I on public.%I for all to authenticated using (public.eh_usuario_financeiro()) with check (public.eh_usuario_financeiro())', t || '_fin', t);
  end loop;
end $$;

-- 4b) Conteudo da embalagem (ex.: 1 pacote = 100 unidades). So ADICIONA colunas, nada existente muda.
alter table public.cotacao_produtos add column if not exists conteudo_qtd numeric;
alter table public.cotacao_produtos add column if not exists conteudo_un text;
alter table public.cotacao_itens add column if not exists conteudo_qtd numeric;
alter table public.cotacao_itens add column if not exists conteudo_un text;
-- o fornecedor tambem pode informar o conteudo da embalagem dele (prevalece sobre o do Financeiro)
alter table public.cotacao_respostas add column if not exists conteudo_qtd numeric;
alter table public.cotacao_respostas add column if not exists conteudo_un text;

-- 5) Funcoes da pagina publica do fornecedor (security definer: so enxergam o que o token libera)
create or replace function public.cotacao_publica_obter(p_token text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_conv public.cotacao_convites; v_cot public.cotacoes; v_itens jsonb;
begin
  if p_token is null or length(p_token) < 20 then return null; end if;
  select * into v_conv from public.cotacao_convites where token = p_token;
  if not found then return null; end if;
  select * into v_cot from public.cotacoes where id = v_conv.cotacao_id;
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', i.id, 'codigo', i.codigo, 'categoria', i.categoria, 'descricao', i.descricao, 'unidade', i.unidade,
      'quantidade', i.quantidade, 'observacao', i.observacao, 'conteudo_qtd', i.conteudo_qtd, 'conteudo_un', i.conteudo_un,
      'valor_unitario', r.valor_unitario, 'marca', r.marca, 'resp_obs', r.observacao, 'indisponivel', coalesce(r.indisponivel, false),
      'resp_conteudo_qtd', r.conteudo_qtd, 'resp_conteudo_un', r.conteudo_un
    ) order by i.ordem, i.descricao), '[]'::jsonb)
  into v_itens
  from public.cotacao_convite_itens ci
  join public.cotacao_itens i on i.id = ci.item_id
  left join public.cotacao_respostas r on r.convite_id = ci.convite_id and r.item_id = i.id
  where ci.convite_id = v_conv.id;
  return jsonb_build_object(
    'titulo', v_cot.titulo, 'empresa', v_cot.empresa, 'observacao', v_cot.observacao, 'prazo_resposta', v_cot.prazo_resposta,
    'encerrada', v_cot.status = 'encerrada', 'fornecedor', v_conv.fornecedor_nome, 'status', v_conv.status,
    'prazo_entrega', v_conv.prazo_entrega, 'validade_proposta', v_conv.validade_proposta,
    'condicao_pagamento', v_conv.condicao_pagamento, 'frete', v_conv.frete, 'obs_geral', v_conv.obs_geral,
    'itens', v_itens);
end $$;

create or replace function public.cotacao_publica_responder(p_token text, p_geral jsonb, p_itens jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_conv public.cotacao_convites; v_enc boolean; r jsonb; v_val numeric; v_n int := 0; v_falta int; v_com int; v_cq numeric;
begin
  if p_token is null or length(p_token) < 20 then return jsonb_build_object('ok', false, 'erro', 'link invalido'); end if;
  select * into v_conv from public.cotacao_convites where token = p_token;
  if not found then return jsonb_build_object('ok', false, 'erro', 'link invalido'); end if;
  select (status = 'encerrada') into v_enc from public.cotacoes where id = v_conv.cotacao_id;
  if v_enc then return jsonb_build_object('ok', false, 'erro', 'cotacao encerrada'); end if;
  -- Depois de enviada, a resposta fica TRAVADA (o Financeiro libera a correcao pelo sistema, voltando o convite para 'pendente').
  if v_conv.status = 'respondida' then return jsonb_build_object('ok', false, 'erro', 'ja respondida'); end if;
  -- Regras: todo item liberado precisa de resposta (valor > 0 ou 'nao tenho'); se tem algum preco, as 4 condicoes sao obrigatorias
  select count(*) into v_falta from public.cotacao_convite_itens ci
   where ci.convite_id = v_conv.id and not exists (
     select 1 from jsonb_array_elements(coalesce(p_itens, '[]'::jsonb)) e
      where (e->>'item_id') = ci.item_id::text
        and (coalesce((e->>'indisponivel')::boolean, false) or coalesce(nullif(replace(coalesce(e->>'valor_unitario', ''), ',', '.'), '')::numeric, 0) > 0));
  if v_falta > 0 then return jsonb_build_object('ok', false, 'erro', 'itens sem resposta'); end if;
  select count(*) into v_com from jsonb_array_elements(coalesce(p_itens, '[]'::jsonb)) e
   where not coalesce((e->>'indisponivel')::boolean, false) and coalesce(nullif(replace(coalesce(e->>'valor_unitario', ''), ',', '.'), '')::numeric, 0) > 0;
  if v_com > 0 and (trim(coalesce(p_geral->>'prazo_entrega', '')) = '' or trim(coalesce(p_geral->>'validade_proposta', '')) = ''
                    or trim(coalesce(p_geral->>'condicao_pagamento', '')) = '' or trim(coalesce(p_geral->>'frete', '')) = '') then
    return jsonb_build_object('ok', false, 'erro', 'condicoes obrigatorias');
  end if;
  for r in select * from jsonb_array_elements(coalesce(p_itens, '[]'::jsonb)) loop
    -- so grava item que pertence ao convite deste fornecedor
    if not exists (select 1 from public.cotacao_convite_itens where convite_id = v_conv.id and item_id = (r->>'item_id')::uuid) then continue; end if;
    v_val := nullif(replace(coalesce(r->>'valor_unitario', ''), ',', '.'), '')::numeric;
    v_cq := nullif(replace(coalesce(r->>'conteudo_qtd', ''), ',', '.'), '')::numeric;
    if v_cq is not null and (v_cq <= 0 or v_cq > 1000000) then v_cq := null; end if;
    if v_val is not null and v_val < 0 then v_val := null; end if;
    insert into public.cotacao_respostas (convite_id, item_id, valor_unitario, marca, observacao, indisponivel, conteudo_qtd, conteudo_un, atualizado_em)
    values (v_conv.id, (r->>'item_id')::uuid, case when coalesce((r->>'indisponivel')::boolean, false) then null else v_val end,
            left(nullif(trim(coalesce(r->>'marca', '')), ''), 120), left(nullif(trim(coalesce(r->>'observacao', '')), ''), 300),
            coalesce((r->>'indisponivel')::boolean, false), case when coalesce((r->>'indisponivel')::boolean, false) then null else v_cq end,
            case when v_cq is null or coalesce((r->>'indisponivel')::boolean, false) then null else left(nullif(trim(coalesce(r->>'conteudo_un', '')), ''), 40) end, now())
    on conflict (convite_id, item_id) do update set valor_unitario = excluded.valor_unitario, marca = excluded.marca,
      observacao = excluded.observacao, indisponivel = excluded.indisponivel,
      conteudo_qtd = excluded.conteudo_qtd, conteudo_un = excluded.conteudo_un, atualizado_em = now();
    v_n := v_n + 1;
  end loop;
  update public.cotacao_convites set status = 'respondida', respondido_em = now(),
    prazo_entrega = left(nullif(trim(coalesce(p_geral->>'prazo_entrega', '')), ''), 120),
    validade_proposta = left(nullif(trim(coalesce(p_geral->>'validade_proposta', '')), ''), 120),
    condicao_pagamento = left(nullif(trim(coalesce(p_geral->>'condicao_pagamento', '')), ''), 160),
    frete = left(nullif(trim(coalesce(p_geral->>'frete', '')), ''), 120),
    obs_geral = left(nullif(trim(coalesce(p_geral->>'obs_geral', '')), ''), 500)
  where id = v_conv.id;
  return jsonb_build_object('ok', true, 'itens', v_n);
end $$;

revoke all on function public.cotacao_publica_obter(text) from public;
revoke all on function public.cotacao_publica_responder(text, jsonb, jsonb) from public;
grant execute on function public.cotacao_publica_obter(text) to anon, authenticated;
grant execute on function public.cotacao_publica_responder(text, jsonb, jsonb) to anon, authenticated;
notify pgrst, 'reload schema';
