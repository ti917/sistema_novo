-- Estoque de uniformes: as peças passam a entrar pela NOTA FISCAL lançada no Financeiro (23/12/2026)
-- ---------------------------------------------------------------------------------------------
-- Antes: quando o gestor confirmava e assinava o recebimento, as peças entravam sozinhas no estoque.
-- Agora: o gestor só confirma e assina (continua tudo registrado, com o PDF assinado). O estoque sobe
-- quando o Financeiro lança a nota de uniforme (botão novo na nota recebida) ligada ao pedido da unidade.
--
-- O que este SQL faz (só ADICIONA coisas novas e troca UMA função):
--   1) uniforme_estoque_nf_corte : guarda o momento da mudança. Pedidos recebidos ANTES dele já entraram no
--      estoque pelo gestor, então o Financeiro não consegue lançar de novo (evita contar em dobro).
--   2) uniforme_nf_entradas      : registro de cada nota lançada (qual nota, unidade, pedidos, peças). A mesma
--      nota não entra duas vezes na mesma unidade.
--   3) uniforme_estoque_entrada_nf(...) : função que o Financeiro chama (só perfil Admin) para dar a entrada.
--   4) uniforme_confirmar_recebimento   : MESMA função de hoje, só sem a linha que somava no estoque.
-- Nada é apagado nem alterado nos dados que já existem. O estoque de hoje fica como está.
--
-- Desfazer (se precisar): rodar de novo o SQL da função antiga (uniforme_confirmar_recebimento com a chamada
-- a uniforme_estoque_aplicar(v_un, 'entrada', p_itens, 'pedido', ...)) e, se quiser, apagar as 2 tabelas novas.
-- Conferir depois: select * from uniforme_estoque_nf_corte; select * from uniforme_nf_entradas;

-- 1) Momento da mudança (só grava uma vez)
create table if not exists public.uniforme_estoque_nf_corte (corte timestamptz primary key);
insert into public.uniforme_estoque_nf_corte (corte)
select now() where not exists (select 1 from public.uniforme_estoque_nf_corte);
alter table public.uniforme_estoque_nf_corte enable row level security;
drop policy if exists uniforme_estoque_nf_corte_select on public.uniforme_estoque_nf_corte;
create policy uniforme_estoque_nf_corte_select on public.uniforme_estoque_nf_corte for select to authenticated using (true);

-- 2) Notas já lançadas no estoque de uniformes
create table if not exists public.uniforme_nf_entradas (
    id         uuid primary key default gen_random_uuid(),
    criado_em  timestamptz not null default now(),
    unidade    text not null,
    nf_ref     text not null,          -- chave de acesso da NF (ou nº + fornecedor, se não tiver chave)
    nf_numero  text,
    fornecedor text,
    pedidos    uuid[] not null default '{}',
    itens      jsonb not null,         -- [{peca, tamanho, modelo, qtd, cond}]
    por_id     uuid,
    por_nome   text,
    unique (unidade, nf_ref)
);
alter table public.uniforme_nf_entradas enable row level security;
drop policy if exists uniforme_nf_entradas_select on public.uniforme_nf_entradas;
create policy uniforme_nf_entradas_select on public.uniforme_nf_entradas for select to authenticated
using (exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin'));
-- (sem policy de insert/update/delete: só a função abaixo grava)

-- 3) Entrada no estoque de uniformes pela nota fiscal (Financeiro)
create or replace function public.uniforme_estoque_entrada_nf(
    p_unidade text, p_nf_ref text, p_nf_numero text, p_fornecedor text,
    p_pedidos uuid[], p_itens jsonb, p_obs text default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
    v_nome  text;
    v_corte timestamptz;
    v_itens jsonb := '[]'::jsonb;
    it      jsonb;
    v_qtd   integer;
    v_tot   integer := 0;
    v_pid   uuid;
    r       public.uniforme_pedidos;
    v_id    uuid;
    v_est   jsonb;
begin
    if auth.uid() is null then raise exception 'Sem permissão'; end if;
    if not exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin') then
        raise exception 'Só o Financeiro (Admin) lança a entrada de uniforme pela nota fiscal.';
    end if;
    if coalesce(btrim(p_unidade), '') = '' then raise exception 'Escolha a unidade.'; end if;
    if coalesce(btrim(p_nf_ref), '') = '' then raise exception 'Nota fiscal sem identificação.'; end if;
    if jsonb_typeof(coalesce(p_itens, 'null'::jsonb)) <> 'array' or jsonb_array_length(p_itens) = 0 then
        raise exception 'Informe as peças da nota.';
    end if;

    for it in select * from jsonb_array_elements(p_itens) loop
        v_qtd := coalesce((it->>'qtd')::integer, 0);
        if v_qtd < 0 then raise exception 'Quantidade inválida.'; end if;
        if v_qtd = 0 then continue; end if;
        if coalesce(btrim(it->>'peca'), '') = '' then raise exception 'Peça sem nome.'; end if;
        v_tot := v_tot + v_qtd;
        v_itens := v_itens || jsonb_build_array(jsonb_build_object(
            'peca', btrim(it->>'peca'),
            'tamanho', coalesce(nullif(upper(btrim(coalesce(it->>'tamanho', ''))), ''), 'SEM TAMANHO'),
            'modelo', upper(btrim(coalesce(it->>'modelo', ''))),
            'qtd', v_qtd,
            'cond', 'novo'));
    end loop;
    if v_tot <= 0 then raise exception 'Informe a quantidade de pelo menos uma peça.'; end if;

    -- pedidos ligados: da mesma unidade, aprovados e que ainda não entraram no estoque pelo recebimento do gestor
    select corte into v_corte from public.uniforme_estoque_nf_corte limit 1;
    foreach v_pid in array coalesce(p_pedidos, '{}'::uuid[]) loop
        select * into r from public.uniforme_pedidos where id = v_pid;
        if not found then raise exception 'Pedido de uniforme não encontrado.'; end if;
        if r.unidade is distinct from p_unidade then raise exception 'Um dos pedidos escolhidos é de outra unidade.'; end if;
        if r.status <> 'aprovado' then raise exception 'Um dos pedidos escolhidos não está aprovado (ou já foi entregue).'; end if;
        -- qualquer recebimento do gestor feito ANTES da mudança (inclusive parcial) já somou no estoque
        if v_corte is not null and exists (
               select 1 from jsonb_array_elements(coalesce(r.recebimentos, '[]'::jsonb)) e
                where coalesce(nullif(e->>'em', '')::timestamptz, v_corte) < v_corte) then
            raise exception 'Um dos pedidos já entrou no estoque pelo recebimento do gestor (antes desta mudança). Não lance de novo.';
        end if;
    end loop;

    select nome into v_nome from public.perfis where id = auth.uid();

    insert into public.uniforme_nf_entradas (unidade, nf_ref, nf_numero, fornecedor, pedidos, itens, por_id, por_nome)
    values (p_unidade, btrim(p_nf_ref), nullif(btrim(coalesce(p_nf_numero, '')), ''), nullif(btrim(coalesce(p_fornecedor, '')), ''),
            coalesce(p_pedidos, '{}'::uuid[]), v_itens, auth.uid(), coalesce(v_nome, '?'))
    on conflict (unidade, nf_ref) do nothing
    returning id into v_id;
    if v_id is null then raise exception 'Esta nota já foi lançada no estoque de uniformes desta unidade.'; end if;

    v_est := public.uniforme_estoque_aplicar(p_unidade, 'entrada', v_itens, 'pedido',
                 'NF ' || coalesce(nullif(btrim(coalesce(p_nf_numero, '')), ''), btrim(p_nf_ref)),
                 coalesce(nullif(btrim(coalesce(p_obs, '')), ''), 'Entrada pela nota fiscal ' || coalesce(nullif(btrim(coalesce(p_nf_numero, '')), ''), '') || ' ' || coalesce(nullif(btrim(coalesce(p_fornecedor, '')), ''), '')),
                 coalesce(v_nome, '?'), auth.uid());
    return jsonb_build_object('ok', true, 'id', v_id, 'estoque', v_est);
end
$fn$;
revoke all on function public.uniforme_estoque_entrada_nf(text, text, text, text, uuid[], jsonb, text) from public, anon;
grant execute on function public.uniforme_estoque_entrada_nf(text, text, text, text, uuid[], jsonb, text) to authenticated;

-- 4) Recebimento do gestor: igual ao de hoje, só que NÃO soma mais no estoque
CREATE OR REPLACE FUNCTION public.uniforme_confirmar_recebimento(p_lote uuid, p_pedido uuid, p_itens jsonb, p_fotos jsonb, p_obs text DEFAULT NULL::text, p_termo jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    v_rows  public.uniforme_pedidos[];
    r       public.uniforme_pedidos;
    v_un    text;
    v_ok    boolean := false;
    v_nome  text;
    v_tot   integer := 0;
    ft      jsonb;
    it      jsonb;
    k       text;
    pn      text;
    v_exp   jsonb := '{}'::jsonb;     -- o que foi pedido: {"Calça|42": 4}
    v_acum  jsonb;                    -- o que já chegou (com esta chegada)
    v_falta jsonb := '{}'::jsonb;
    v_comp  boolean := true;
    v_rec   jsonb;
    v_est   jsonb;
    v_ids   uuid[];
    v_n     integer;
    v_peca  text;
begin
    if auth.uid() is null then raise exception 'Sem permissão'; end if;
    if p_lote is not null then
        select array_agg(x) into v_rows from public.uniforme_pedidos x where x.lote_id = p_lote;
    else
        select array_agg(x) into v_rows from public.uniforme_pedidos x where x.id = p_pedido;
    end if;
    if v_rows is null or array_length(v_rows, 1) is null then raise exception 'Pedido não encontrado.'; end if;
    select array_agg((y).id) into v_ids from unnest(v_rows) y;
    perform 1 from public.uniforme_pedidos x where x.id = any (v_ids) for update;
    -- recarrega depois da trava (outra pessoa pode ter confirmado nesse meio-tempo)
    select array_agg(x) into v_rows from public.uniforme_pedidos x where x.id = any (v_ids);

    v_un := (v_rows[1]).unidade;
    foreach r in array v_rows loop
        if r.gestor_id = auth.uid() then v_ok := true; end if;
        if r.status <> 'aprovado' then raise exception 'Este pedido não está aprovado.'; end if;
        if r.chegou_em is not null then raise exception 'Este pedido já foi recebido.'; end if;
        if r.compra_pedido_id is null or not exists (
               select 1 from public.compras_pedidos c where c.id = r.compra_pedido_id and (c.status = 'comprado' or c.etapa = 'pedido_feito')) then
            raise exception 'O Financeiro ainda não fez a compra deste pedido.';
        end if;
    end loop;
    if not v_ok and not public.uniforme_estoque_acesso(v_un) then raise exception 'Sem permissão'; end if;

    if jsonb_typeof(coalesce(p_fotos, 'null'::jsonb)) <> 'array' or jsonb_array_length(p_fotos) = 0 then
        raise exception 'Anexe a foto do uniforme que chegou.';
    end if;
    for ft in select * from jsonb_array_elements(p_fotos) loop
        if coalesce(ft->>'url', '') not like 'https://%' then raise exception 'Anexo da foto inválido.'; end if;
    end loop;
    if jsonb_typeof(coalesce(p_termo, 'null'::jsonb)) <> 'object' or coalesce(p_termo->>'url', '') not like 'https://%' then
        raise exception 'O comprovante assinado é obrigatório.';
    end if;
    if jsonb_typeof(coalesce(p_itens, 'null'::jsonb)) <> 'array' or jsonb_array_length(p_itens) = 0 then
        raise exception 'Informe a quantidade que chegou.';
    end if;
    for it in select * from jsonb_array_elements(p_itens) loop
        v_tot := v_tot + coalesce((it->>'qtd')::integer, 0);
    end loop;
    if v_tot <= 0 then raise exception 'Informe a quantidade que chegou de pelo menos uma peça.'; end if;

    -- o que foi pedido, calculado aqui no servidor (não confia no que o navegador diz)
    foreach r in array v_rows loop
        for k, pn in select * from (values ('camisa','Camiseta'), ('calca','Calça'), ('sapato','Sapato'), ('agasalho','Agasalho')) as t(a, b) loop
            v_n := coalesce(nullif(r.itens->>k, '')::integer, 0);
            if v_n > 0 then
                v_peca := pn || '|' || coalesce(nullif(upper(btrim(coalesce(r.tamanhos->>k, ''))), ''), 'SEM TAMANHO')
                         || case when coalesce(btrim(r.modelos->>k), '') <> '' then '|' || upper(btrim(r.modelos->>k)) else '' end;
                v_exp := jsonb_set(v_exp, array[v_peca], to_jsonb(coalesce((v_exp->>v_peca)::integer, 0) + v_n));
            end if;
        end loop;
    end loop;

    -- o que já tinha chegado + esta chegada
    v_acum := coalesce((v_rows[1]).receb_acum, '{}'::jsonb);
    for it in select * from jsonb_array_elements(p_itens) loop
        v_n := coalesce((it->>'qtd')::integer, 0);
        if v_n < 0 then raise exception 'Quantidade inválida.'; end if;
        if v_n = 0 then continue; end if;
        v_peca := btrim(coalesce(it->>'peca', '')) || '|' || coalesce(nullif(upper(btrim(coalesce(it->>'tamanho', ''))), ''), 'SEM TAMANHO')
                  || case when coalesce(btrim(it->>'modelo'), '') <> '' then '|' || upper(btrim(it->>'modelo')) else '' end;
        v_acum := jsonb_set(v_acum, array[v_peca], to_jsonb(coalesce((v_acum->>v_peca)::integer, 0) + v_n));
    end loop;
    for k in select jsonb_object_keys(v_exp) loop
        v_n := (v_exp->>k)::integer - coalesce((v_acum->>k)::integer, 0);
        if v_n > 0 then v_comp := false; v_falta := jsonb_set(v_falta, array[k], to_jsonb(v_n)); end if;
    end loop;

    select nome into v_nome from public.perfis where id = auth.uid();
    v_rec := jsonb_build_object('em', now(), 'por', coalesce(v_nome, '?'), 'por_id', auth.uid(), 'itens', p_itens,
                                'fotos', p_fotos, 'termo', p_termo, 'obs', nullif(btrim(coalesce(p_obs, '')), ''),
                                'completo', v_comp, 'falta', v_falta);

    update public.uniforme_pedidos
       set recebimento        = v_rec,
           recebimentos       = coalesce(recebimentos, '[]'::jsonb) || jsonb_build_array(v_rec),
           receb_acum         = v_acum,
           recebimento_status = case when v_comp then 'completo' else 'parcial' end,
           chegou_em          = case when v_comp then now() else null end,
           chegou_por         = case when v_comp then coalesce(v_nome, '') else chegou_por end
     where id = any (v_ids);

    -- (23/12/2026) O recebimento do gestor NÃO soma mais no estoque de uniformes: as peças entram uma vez só,
    -- quando o Financeiro lança a nota fiscal (uniforme_estoque_entrada_nf). Aqui fica só o registro assinado.
    return jsonb_build_object('ok', true, 'estoque', null, 'completo', v_comp, 'falta', v_falta);
end $function$;
