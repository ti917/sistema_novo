-- =====================================================================
-- COMPRAS: FINANCEIRO ENCERRA UM PEDIDO COM RECEBIMENTO PARCIAL (18/12/2026)
-- Rodar UMA vez no SQL Editor do Supabase, DEPOIS de compras_recebimento.sql. Pode rodar de novo. Nada é apagado.
--
-- Quando o gestor confirma só parte do pedido, o pedido fica "Faltou item" no Financeiro. O Financeiro cobra o
-- fornecedor pela Clara. Se o que faltou NÃO vem mais, o Financeiro encerra o pedido aqui, com o motivo
-- (fica registrado quem encerrou e quando). O pedido passa a "recebimento completo" para o gestor não confirmar mais nada.
--
-- PRA DESFAZER:
--   drop function if exists public.compras_recebimento_encerrar(uuid, text);
--   (as colunas novas podem ficar)
-- =====================================================================

alter table public.compras_pedidos add column if not exists recebimento_encerrado_em timestamptz;
alter table public.compras_pedidos add column if not exists recebimento_encerrado_por text;
alter table public.compras_pedidos add column if not exists recebimento_encerrado_motivo text;

create or replace function public.compras_recebimento_encerrar(p_pedido uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare ped public.compras_pedidos; v_nome text;
begin
    if auth.uid() is null or not public.eh_usuario_financeiro() then raise exception 'Só o Financeiro encerra o recebimento.'; end if;
    if coalesce(btrim(p_motivo), '') = '' then raise exception 'Escreva o motivo (ex.: fornecedor não entrega mais o item).'; end if;
    select * into ped from public.compras_pedidos where id = p_pedido for update;
    if not found then raise exception 'Pedido não encontrado.'; end if;
    if ped.status <> 'comprado' or coalesce(ped.recebimento_status, '') <> 'parcial' then
        raise exception 'Só dá para encerrar um pedido comprado que está com recebimento parcial.';
    end if;
    select nome into v_nome from public.perfis where id = auth.uid();
    update public.compras_pedidos
       set recebimento_status = 'completo',
           recebimento_encerrado_em = now(),
           recebimento_encerrado_por = coalesce(v_nome, '?'),
           recebimento_encerrado_motivo = btrim(p_motivo),
           atualizado_em = now()
     where id = p_pedido;
end;
$$;
revoke all on function public.compras_recebimento_encerrar(uuid, text) from public, anon;
grant execute on function public.compras_recebimento_encerrar(uuid, text) to authenticated;

-- Conferência (só leitura): select proname from pg_proc where proname = 'compras_recebimento_encerrar';
