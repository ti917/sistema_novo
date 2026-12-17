-- =====================================================================
-- UNIFORME: APROVAR/RECUSAR PELO WHATSAPP DA CLARA (17/12/2026)
-- Rodar UMA vez no SQL Editor do Supabase, DEPOIS do uniforme_pedidos_fluxo.sql. Pode rodar de novo (idempotente).
-- NADA é apagado e nenhum dado existente muda.
--
-- Por que existe: quando alguém toca "Aprovar" no WhatsApp, quem executa é a função da Clara (sem login de usuário).
-- Aqui ela passa a poder decidir EM NOME de quem tocou, com as MESMAS travas do sistema (só quem está na lista aprova,
-- recusa precisa de motivo, aprovado cria o pedido no Financeiro).
--   1) uniforme_uid(): "quem está decidindo" = o usuário logado; ou, só dentro da função da Clara, o aprovador informado.
--   2) As funções de aprovação/trava passam a usar uniforme_uid() em vez de auth.uid() (para o usuário logado nada muda).
--   3) uniforme_pedido_decidir_clara(): só a chave de serviço (a função da Clara) consegue chamar. Usuário comum NÃO.
--
-- PRA DESFAZER: rode de novo o uniforme_pedidos_fluxo.sql (volta as funções para auth.uid()) e depois
--   drop function if exists public.uniforme_pedido_decidir_clara(uuid, uuid, text, text);
--   drop function if exists public.uniforme_uid();
-- =====================================================================

create or replace function public.uniforme_uid()
returns uuid language sql stable set search_path = public as $$
    select coalesce(auth.uid(), nullif(current_setting('app.uniforme_decisor', true), '')::uuid)
$$;
revoke all on function public.uniforme_uid() from public, anon;
grant execute on function public.uniforme_uid() to authenticated, service_role;

-- 3) "Posso aprovar?": está na lista, é o Super Admin, ou a lista ainda está vazia e sou Admin
create or replace function public.uniforme_pode_aprovar()
returns boolean language sql stable security definer set search_path = public as $$
    select public.uniforme_uid() = 'fa338e33-18c9-467e-bf3e-34880fd9324e'::uuid
        or exists (select 1 from public.uniforme_aprovadores a where a.perfil_id = public.uniforme_uid())
        or (not exists (select 1 from public.uniforme_aprovadores)
            and exists (select 1 from public.perfis p where p.id = public.uniforme_uid() and p.perfil = 'Admin'))
$$;
revoke all on function public.uniforme_pode_aprovar() from public, anon;
grant execute on function public.uniforme_pode_aprovar() to authenticated;

-- 4) Decidir o pedido. Aprovado => cria o pedido de compra no Financeiro (status "enviado", com os itens)
create or replace function public.uniforme_pedido_decidir(p_id uuid, p_decisao text, p_motivo text default null)
returns public.uniforme_pedidos
language plpgsql security definer set search_path = public as $$
declare
    v_ped   public.uniforme_pedidos;
    v_nome  text;
    v_compra uuid;
    v_tam   jsonb;
    v_it    record;
    v_txt   text;
begin
    if p_decisao not in ('aprovado','recusado') then
        raise exception 'Decisão inválida.';
    end if;
    if not public.uniforme_pode_aprovar() then
        raise exception 'Você não está na lista de quem aprova pedidos de uniforme.';
    end if;
    if p_decisao = 'recusado' and coalesce(btrim(p_motivo), '') = '' then
        raise exception 'Escreva o motivo da recusa.';
    end if;

    select nome into v_nome from public.perfis where id = public.uniforme_uid();

    select * into v_ped from public.uniforme_pedidos where id = p_id for update;
    if not found then raise exception 'Pedido não encontrado.'; end if;
    if v_ped.status <> 'pendente' then
        raise exception 'Este pedido já foi decidido ou cancelado por outra pessoa.';
    end if;

    if p_decisao = 'aprovado' then
        insert into public.compras_pedidos (gestor_id, gestor_nome, empresa, unidade, observacao, status)
        values (v_ped.gestor_id, v_ped.gestor_nome, v_ped.empresa, coalesce(v_ped.unidade, ''),
                'UNIFORME para ' || coalesce(v_ped.colaborador_nome, '') || ' — ' || coalesce(v_ped.motivo, '')
                  || case when coalesce(v_ped.observacao, '') <> '' then ' — ' || v_ped.observacao else '' end,
                'enviado')
        returning id into v_compra;

        v_tam := coalesce(v_ped.tamanhos, '{}'::jsonb);
        for v_it in
            select k, (v_ped.itens ->> k)::numeric as qtd
            from unnest(array['camisa','calca','sapato','agasalho']) as k
            where coalesce((v_ped.itens ->> k)::numeric, 0) > 0
        loop
            v_txt := 'UNIFORME - ' || case v_it.k when 'camisa' then 'CAMISETA' when 'calca' then 'CALÇA'
                                                  when 'sapato' then 'SAPATO (PAR)' else 'AGASALHO' end;
            if coalesce(v_tam ->> v_it.k, '') <> '' then
                v_txt := v_txt || ' ' || case when v_it.k = 'sapato' then 'Nº ' else 'TAM ' end || upper(v_tam ->> v_it.k);
            end if;
            v_txt := v_txt || ' (' || coalesce(v_ped.colaborador_nome, '') || ')';
            insert into public.compras_pedido_itens (pedido_id, produto_nome, unidade_pedido, quantidade)
            values (v_compra, v_txt, case when v_it.k = 'sapato' then 'Par(es)' else 'Unidade(s)' end, v_it.qtd);
        end loop;

        if not exists (select 1 from public.compras_pedido_itens where pedido_id = v_compra) then
            raise exception 'O pedido não tem itens.';
        end if;
    end if;

    update public.uniforme_pedidos
       set status = p_decisao, decidido_por = coalesce(v_nome, ''), decidido_em = now(),
           motivo_recusa = case when p_decisao = 'recusado' then btrim(p_motivo) else null end,
           compra_pedido_id = v_compra
     where id = p_id
    returning * into v_ped;

    return v_ped;
end;
$$;
revoke all on function public.uniforme_pedido_decidir(uuid, text, text) from public, anon;
grant execute on function public.uniforme_pedido_decidir(uuid, text, text) to authenticated;

-- 5) Trava: aprovar/recusar só quem está na lista; marcar "chegou" só em pedido ligado à compra já comprada.
create or replace function public.uniforme_pedidos_guard()
returns trigger language plpgsql security definer set search_path = public
as $$
declare
    v_admin boolean;
begin
    select exists (select 1 from public.perfis p where p.id = public.uniforme_uid() and p.perfil = 'Admin') into v_admin;

    if old.status in ('entregue','cancelado','recusado') and new.status is distinct from old.status then
        raise exception 'Este pedido já foi finalizado (%) e não pode mudar de situação.', old.status;
    end if;

    if old.status = 'pendente' and new.status in ('aprovado','recusado') and not public.uniforme_pode_aprovar() then
        raise exception 'Você não está na lista de quem aprova pedidos de uniforme.';
    end if;

    if not v_admin then
        if new.colaborador_id is distinct from old.colaborador_id
           or new.itens is distinct from old.itens
           or new.tamanhos is distinct from old.tamanhos
           or new.gestor_id is distinct from old.gestor_id
           or new.compra_pedido_id is distinct from old.compra_pedido_id then
            raise exception 'Só o RH pode alterar os dados do pedido.';
        end if;
        if new.status is distinct from old.status
           and not ((old.status = 'pendente' and new.status = 'cancelado')
                 or (old.status = 'aprovado' and new.status = 'entregue')) then
            raise exception 'Você não tem permissão para mudar este pedido de % para %.', old.status, new.status;
        end if;
    end if;

    if new.chegou_em is distinct from old.chegou_em and new.chegou_em is not null then
        if new.compra_pedido_id is not null and not exists (
            select 1 from public.compras_pedidos c where c.id = new.compra_pedido_id and c.status = 'comprado') then
            raise exception 'O Financeiro ainda não marcou este pedido como comprado.';
        end if;
    end if;
    return new;
end;
$$;


-- 6) Decidir EM NOME de um aprovador (usado só pela função da Clara, com a chave de serviço)
create or replace function public.uniforme_pedido_decidir_clara(p_id uuid, p_aprovador uuid, p_decisao text, p_motivo text default null)
returns public.uniforme_pedidos
language plpgsql security definer set search_path = public as $$
begin
    if p_aprovador is null or not exists (select 1 from public.perfis where id = p_aprovador) then
        raise exception 'Aprovador não encontrado.';
    end if;
    perform set_config('app.uniforme_decisor', p_aprovador::text, true);
    return public.uniforme_pedido_decidir(p_id, p_decisao, p_motivo);
end;
$$;
revoke all on function public.uniforme_pedido_decidir_clara(uuid, uuid, text, text) from public, anon, authenticated;
grant execute on function public.uniforme_pedido_decidir_clara(uuid, uuid, text, text) to service_role;

-- Conferência (só leitura): deve voltar 0 linhas para usuário comum e a função existir
-- select proname from pg_proc where proname in ('uniforme_uid','uniforme_pedido_decidir_clara');
