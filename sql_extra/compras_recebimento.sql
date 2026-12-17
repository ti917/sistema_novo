-- =====================================================================
-- COMPRAS: RECEBIMENTO DO PEDIDO PELO GESTOR DA UNIDADE (17/12/2026)
-- Rodar UMA vez no SQL Editor do Supabase. Pode rodar de novo (idempotente). Nada é apagado.
--
-- Como funciona:
--   Depois que o Financeiro marca o pedido como COMPRADO, o gestor da unidade confirma, item por item e com a
--   quantidade que chegou, anexando a nota fiscal (Meus pedidos, no RH). Pode confirmar mais de uma vez (entrega
--   parcial): o pedido só fecha quando todos os itens chegaram. O Financeiro e o Operacional enxergam
--   o que foi pedido x recebido, quem confirmou, quando e a NF.
--   O ESTOQUE NÃO MUDA: continua entrando pela NF lançada no Almoxarifado do Financeiro (nada entra em dobro).
--
-- O que muda:
--   1) ADICIONA colunas: compras_pedido_itens.qtd_recebida; compras_pedidos.recebimento_status / recebimento_resumo /
--      recebimentos / recebido_ultimo_em.
--   2) Função compras_na_minha_unidade(unidade): o gestor passa a VER os pedidos da(s) unidade(s) dele
--      (não só os que ele mesmo fez), porque o pedido pode ter sido feito pelo Operacional. Preço/fornecedor
--      continuam só do Financeiro (tabela compras_pedido_valores não é tocada).
--   3) Função confirmar_recebimento_pedido(pedido, itens, nf, obs, termo): o gestor da unidade confirma o recebimento.
--      A cada confirmação (inclusive a reposição do que faltou) o sistema gera o COMPROVANTE em PDF com a assinatura
--      cadastrada do gestor; o link, o hash SHA-256 e o código do comprovante ficam gravados no histórico (prova).
--      Se você já rodou a versão anterior deste arquivo, pode rodar este de novo: ele troca a função antiga pela nova.
--
-- PRA DESFAZER:
--   drop function if exists public.confirmar_recebimento_pedido(uuid, jsonb, jsonb, text, jsonb);
--   drop policy if exists compras_pedidos_select_unidade on public.compras_pedidos;
--   drop policy if exists compras_itens_select_unidade on public.compras_pedido_itens;
--   (as colunas novas podem ficar)
-- =====================================================================

alter table public.compras_pedido_itens add column if not exists qtd_recebida numeric not null default 0;
alter table public.compras_pedidos add column if not exists recebimento_status text;      -- null | parcial | completo
alter table public.compras_pedidos add column if not exists recebimento_resumo jsonb;     -- [{item_id, nome, pedido, recebido}]
alter table public.compras_pedidos add column if not exists recebimentos jsonb not null default '[]'::jsonb;  -- histórico de confirmações (com NF)
alter table public.compras_pedidos add column if not exists recebido_ultimo_em timestamptz;

-- Gestor/Admin cuja lista de unidades (perfis.unidade, separada por vírgula) inclui a unidade informada
create or replace function public.compras_na_minha_unidade(p_unidade text)
returns boolean language sql stable security definer set search_path = public as $$
    select p_unidade is not null and exists (
        select 1 from public.perfis p
         where p.id = auth.uid()
           and p.perfil in ('Gestor', 'Admin')
           and exists (select 1 from unnest(string_to_array(coalesce(p.unidade, ''), ',')) u
                        where upper(btrim(u)) = upper(btrim(p_unidade)))
    )
$$;
revoke all on function public.compras_na_minha_unidade(text) from public, anon;
grant execute on function public.compras_na_minha_unidade(text) to authenticated;

-- O gestor também enxerga os pedidos (e itens, sem preço) da unidade dele. As políticas existentes não são alteradas.
drop policy if exists compras_pedidos_select_unidade on public.compras_pedidos;
create policy compras_pedidos_select_unidade on public.compras_pedidos for select to authenticated
using (public.compras_na_minha_unidade(unidade));

drop policy if exists compras_itens_select_unidade on public.compras_pedido_itens;
create policy compras_itens_select_unidade on public.compras_pedido_itens for select to authenticated
using (exists (select 1 from public.compras_pedidos p where p.id = pedido_id and public.compras_na_minha_unidade(p.unidade)));

-- Confirmação de recebimento
--   p_itens: [{"item_id": "<uuid>", "qtd": 3}, ...]  (quantidade que chegou AGORA; soma com o que já tinha chegado)
--   p_nf:    [{"nome": "nf.pdf", "url": "https://..."}, ...]  (obrigatório: pelo menos 1)
--   p_termo: {"nome": "...pdf", "url": "https://...", "sha256": "...", "codigo": "...", "assinado_por": "..."}  (comprovante assinado, obrigatório)
-- A versão sem p_termo (4 argumentos) é removida: só existe a nova.
drop function if exists public.confirmar_recebimento_pedido(uuid, jsonb, jsonb, text);
create or replace function public.confirmar_recebimento_pedido(p_pedido uuid, p_itens jsonb, p_nf jsonb, p_obs text default null, p_termo jsonb default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
    ped     public.compras_pedidos;
    v_item  public.compras_pedido_itens;
    it      jsonb;
    nf      jsonb;
    v_q     numeric;
    v_tot   numeric := 0;
    v_lin   jsonb := '[]'::jsonb;
    v_res   jsonb;
    v_comp  boolean;
    v_st    text;
    v_nome  text;
begin
    if auth.uid() is null then raise exception 'Sem permissão'; end if;
    select * into ped from public.compras_pedidos where id = p_pedido for update;
    if not found then raise exception 'Pedido não encontrado'; end if;
    if not (ped.gestor_id = auth.uid()
            or public.compras_na_minha_unidade(ped.unidade)
            or exists (select 1 from public.perfis x where x.id = auth.uid() and x.perfil = 'Admin')) then
        raise exception 'Sem permissão';
    end if;
    if ped.status <> 'comprado' then raise exception 'O pedido ainda não foi feito ao fornecedor.'; end if;
    if coalesce(ped.recebimento_status, '') = 'completo' then raise exception 'Este pedido já foi recebido por completo.'; end if;

    if jsonb_typeof(coalesce(p_nf, 'null'::jsonb)) <> 'array' or jsonb_array_length(p_nf) = 0 then
        raise exception 'Anexe a nota fiscal.';
    end if;
    if jsonb_typeof(coalesce(p_termo, 'null'::jsonb)) <> 'object' or coalesce(p_termo->>'url', '') not like 'https://%' then
        raise exception 'O comprovante assinado é obrigatório.';
    end if;
    for nf in select * from jsonb_array_elements(p_nf) loop
        if coalesce(nf->>'url', '') not like 'https://%' then raise exception 'Anexo da nota fiscal inválido.'; end if;
    end loop;

    for it in select * from jsonb_array_elements(coalesce(p_itens, '[]'::jsonb)) loop
        v_q := coalesce((it->>'qtd')::numeric, 0);
        if v_q < 0 then raise exception 'Quantidade inválida.'; end if;
        if v_q = 0 then continue; end if;
        select * into v_item from public.compras_pedido_itens
         where id = (it->>'item_id')::uuid and pedido_id = p_pedido for update;
        if not found then raise exception 'Item não pertence a este pedido.'; end if;
        update public.compras_pedido_itens set qtd_recebida = qtd_recebida + v_q where id = v_item.id;
        v_tot := v_tot + v_q;
        v_lin := v_lin || jsonb_build_array(jsonb_build_object('item_id', v_item.id, 'nome', v_item.produto_nome, 'qtd', v_q));
    end loop;
    if v_tot <= 0 then raise exception 'Informe a quantidade que chegou de pelo menos um item.'; end if;

    select nome into v_nome from public.perfis where id = auth.uid();
    select jsonb_agg(jsonb_build_object('item_id', id, 'nome', produto_nome, 'pedido', quantidade, 'recebido', qtd_recebida) order by produto_nome),
           bool_and(qtd_recebida >= quantidade)
      into v_res, v_comp
      from public.compras_pedido_itens where pedido_id = p_pedido;
    v_st := case when coalesce(v_comp, false) then 'completo' else 'parcial' end;

    update public.compras_pedidos
       set recebimento_status = v_st,
           recebimento_resumo = v_res,
           recebido_ultimo_em = now(),
           recebimentos = coalesce(recebimentos, '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
               'em', now(), 'por', coalesce(v_nome, '?'), 'por_id', auth.uid(),
               'itens', v_lin, 'nf', p_nf, 'termo', p_termo, 'obs', nullif(btrim(coalesce(p_obs, '')), ''))),
           atualizado_em = now()
     where id = p_pedido;

    return jsonb_build_object('status', v_st, 'resumo', v_res);
end $$;
revoke all on function public.confirmar_recebimento_pedido(uuid, jsonb, jsonb, text, jsonb) from public, anon;
grant execute on function public.confirmar_recebimento_pedido(uuid, jsonb, jsonb, text, jsonb) to authenticated;
