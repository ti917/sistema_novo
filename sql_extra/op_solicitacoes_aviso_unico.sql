-- Correção: 1 aviso por pedido (antes criava 1 por pessoa com acesso ao Operacional).
-- Só troca a função do aviso e marca como lidos os avisos duplicados do teste. Não apaga nada. Pode rodar de novo.

create or replace function public.op_solic_aviso_ins()
returns trigger language plpgsql security definer set search_path = public as $$
begin
    insert into public.notificacoes (colaborador_id, nome, unidade, lida, tipo, referencia_id)
    values (new.solicitante_id,
            left(coalesce(new.titulo, ''), 120) || ' (' || coalesce(new.solicitante_nome, 'gestor') || ')',
            new.unidade, false, 'Operacional_Solicitacao', new.id);
    return new;
exception when others then
    return new;
end $$;

create or replace function public.op_solic_aviso_upd()
returns trigger language plpgsql security definer set search_path = public as $$
declare
    v_txt text;
begin
    if new.status is distinct from old.status and new.status <> 'Cancelada' then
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

-- marca como lidos os avisos antigos do teste (os do formato antigo, repetidos)
update public.notificacoes
   set lida = true
 where tipo = 'Operacional_Solicitacao'
   and nome like 'Nova solicitação ao Operacional:%'
   and lida = false;
