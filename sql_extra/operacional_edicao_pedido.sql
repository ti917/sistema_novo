-- =====================================================================
-- OPERACIONAL: pedido de compra enviado ao Financeiro fica TRAVADO; só edita se o Financeiro autorizar (16/12/2026)
-- Rodar UMA vez no SQL Editor do Supabase. Pode rodar de novo (idempotente).
-- Depende de: operacional.sql e operacional_opcoes_pedido.sql (já rodados).
--
-- Fluxo:
--   1) Pedido já enviado ao Financeiro: o Operacional NÃO consegue editar. Pode "Pedir edição" (com motivo).
--   2) O Financeiro vê o pedido de edição no pedido dele e AUTORIZA ou NEGA.
--   3) Autorizada: o Operacional edita e salva. O pedido antigo no Financeiro é marcado como CANCELADO
--      ("retirado para edição"), e o pedido editado volta para a APROVAÇÃO (a Daniela é avisada pela Clara de que
--      foi editado, com o motivo). Depois de aprovado, vai ao Financeiro de novo como um pedido novo.
--
-- O que muda no banco (nada é apagado):
--   - ADICIONA colunas edicao_* em compras_pedidos
--   - CRIA as funções op_pedir_edicao e op_aplicar_edicao
-- PRA DESFAZER: as colunas e funções podem ficar; sem a tela nova elas não são usadas.
-- =====================================================================

alter table public.compras_pedidos
    add column if not exists edicao_status text,            -- pedida | autorizada | negada | concluida
    add column if not exists edicao_motivo text,
    add column if not exists edicao_pedida_em timestamptz,
    add column if not exists edicao_pedida_por text,
    add column if not exists edicao_decidida_em timestamptz,
    add column if not exists edicao_decidida_por text,
    add column if not exists edicao_resposta text;

create or replace function public.op_pedir_edicao(p_registro uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare
    r      public.op_registros;
    v_ped  public.compras_pedidos;
    v_nome text;
begin
    if not public.eh_admin_operacional() then raise exception 'Sem permissão'; end if;
    if coalesce(btrim(p_motivo), '') = '' then raise exception 'Escreva o motivo da edição'; end if;
    select * into r from public.op_registros where id = p_registro and colecao = 'compras';
    if not found then raise exception 'Pedido não encontrado'; end if;
    select * into v_ped from public.compras_pedidos where id = nullif(r.dados->>'pedido_id', '')::uuid;
    if not found then raise exception 'Este pedido ainda não está no Financeiro'; end if;
    if v_ped.status not in ('enviado', 'aprovado') or coalesce(to_jsonb(v_ped)->>'etapa', '') = 'pedido_feito' then
        raise exception 'O Financeiro já concluiu este pedido; não dá mais para editar';
    end if;
    select nome into v_nome from public.perfis where id = auth.uid();
    update public.compras_pedidos
       set edicao_status = 'pedida', edicao_motivo = btrim(p_motivo), edicao_pedida_em = now(),
           edicao_pedida_por = coalesce(v_nome, 'Operacional'), edicao_decidida_em = null,
           edicao_decidida_por = null, edicao_resposta = null
     where id = v_ped.id;
end $$;

create or replace function public.op_aplicar_edicao(p_registro uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
    r     public.op_registros;
    v_ped public.compras_pedidos;
begin
    if not public.eh_admin_operacional() then raise exception 'Sem permissão'; end if;
    select * into r from public.op_registros where id = p_registro and colecao = 'compras';
    if not found then raise exception 'Pedido não encontrado'; end if;
    select * into v_ped from public.compras_pedidos where id = nullif(r.dados->>'pedido_id', '')::uuid;
    if not found then return; end if;   -- pedido já não existe no Financeiro: nada a retirar
    if coalesce(v_ped.edicao_status, '') <> 'autorizada' then
        raise exception 'O Financeiro ainda não autorizou a edição';
    end if;
    -- o pedido antigo sai da fila do Financeiro (cancelado: retirado para edição); o editado volta pela aprovação
    update public.compras_pedidos
       set status = 'cancelado',
           observacao = coalesce(observacao, '') || ' [Retirado para edição no Operacional em ' || to_char(now() at time zone 'America/Sao_Paulo', 'DD/MM/YYYY') || '; um novo pedido segue após a aprovação.]',
           edicao_status = 'concluida'
     where id = v_ped.id;
    begin
        update public.cotacoes set pedido_compra_id = null where pedido_compra_id = v_ped.id;
    exception when others then
        raise warning 'op_aplicar_edicao: cotação não desligada (%)', sqlerrm;
    end;
end $$;

revoke all on function public.op_pedir_edicao(uuid, text) from public, anon;
revoke all on function public.op_aplicar_edicao(uuid) from public, anon;
grant execute on function public.op_pedir_edicao(uuid, text) to authenticated;
grant execute on function public.op_aplicar_edicao(uuid) to authenticated;
