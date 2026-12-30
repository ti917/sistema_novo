-- Retorno ao gestor: quando o Financeiro aprova, recusa ou compra um pedido que veio do Operacional,
-- a solicitação do gestor é atualizada na hora e o sino dele avisa (antes dependia de alguém abrir o Operacional).
-- Só troca funções e cria um gatilho novo. Não apaga nada. Pode rodar de novo.
-- Precisa do op_solicitacoes_gestor.sql rodado antes.

-- 1) o aviso ao gestor passa a sair também quando só a resposta muda (ex.: "Aprovado pelo Financeiro")
create or replace function public.op_solic_aviso_upd()
returns trigger language plpgsql security definer set search_path = public as $$
declare
    v_txt text;
begin
    if (new.status is distinct from old.status and new.status <> 'Cancelada')
       or (new.resposta is distinct from old.resposta and coalesce(new.resposta, '') <> '') then
        v_txt := '"' || left(coalesce(new.titulo, ''), 100) || '": ' || new.status
              || case when coalesce(new.resposta, '') <> '' then ' — ' || left(new.resposta, 140) else '' end;
        insert into public.notificacoes (colaborador_id, nome, unidade, lida, tipo, referencia_id)
        values (new.solicitante_id, v_txt, new.unidade, false, 'Operacional_Andamento', new.id);
    end if;
    new.atualizado_em := now();
    return new;
exception when others then
    new.atualizado_em := now();
    return new;
end $$;

-- 2) decisão do Financeiro sobre o pedido -> atualiza a solicitação do gestor
create or replace function public.op_solic_retorno_financeiro()
returns trigger language plpgsql security definer set search_path = public as $$
declare
    v_sol uuid;
    v_st  text;
    v_msg text;
begin
    select nullif(r.dados->>'solicitacaoId', '')::uuid into v_sol
      from public.op_registros r
     where r.colecao = 'compras' and r.dados->>'pedido_id' = new.id::text
     limit 1;
    if v_sol is null then return new; end if;

    if new.status = 'aprovado' then
        v_st := 'No Financeiro'; v_msg := 'Aprovado pelo Financeiro.';
    elsif new.status = 'recusado' and coalesce(to_jsonb(new)->>'aprovacao_status', '') = 'recusado' and coalesce(to_jsonb(new)->>'exige_aprovacao', '') = 'operacional' then
        v_st := 'Recusada'; v_msg := coalesce(nullif(new.motivo_recusa, ''), 'Reprovado na aprovação.');
    elsif new.status = 'recusado' then
        v_st := 'Recusada'; v_msg := 'Recusado pelo Financeiro' || case when coalesce(new.motivo_recusa, '') <> '' then ': ' || new.motivo_recusa else '.' end;
    elsif new.status = 'comprado' then
        v_st := 'No Financeiro'; v_msg := 'Compra realizada pelo Financeiro.';
    elsif new.status = 'cancelado' then
        v_st := 'Recusada'; v_msg := 'Pedido cancelado.';
    else
        return new;
    end if;

    update public.op_solicitacoes set status = v_st, resposta = v_msg where id = v_sol and (status is distinct from v_st or resposta is distinct from v_msg);
    return new;
exception when others then
    return new;   -- o retorno nunca pode travar a decisão do Financeiro
end $$;

drop trigger if exists op_solic_retorno_financeiro on public.compras_pedidos;
create trigger op_solic_retorno_financeiro after update of status on public.compras_pedidos
    for each row when (old.status is distinct from new.status)
    execute function public.op_solic_retorno_financeiro();
