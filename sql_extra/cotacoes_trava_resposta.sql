-- Trava a resposta do fornecedor depois de enviada. So troca a funcao (create or replace); nenhum dado muda.
-- Para o fornecedor corrigir, o Financeiro clica em 'Liberar correcao' na cotacao (volta o convite para 'pendente').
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

grant execute on function public.cotacao_publica_responder(text, jsonb, jsonb) to anon, authenticated;
notify pgrst, 'reload schema';
