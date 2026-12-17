-- =====================================================================
-- OPERACIONAL: TAREFAS PESSOAIS (17/12/2026)
-- Rodar UMA vez no SQL Editor do Supabase. Pode rodar de novo (idempotente). Nada é apagado nem alterado nos dados.
--
-- O que faz: cada pessoa só enxerga, no banco, as TAREFAS em que ela é o responsável ou que ela mesma criou.
-- O Super Admin continua vendo todas. As outras coleções do Operacional (compras, uniformes, projetos...) não mudam.
-- A tela do Operacional já esconde as tarefas dos outros sozinha; este SQL é a trava de verdade no banco.
--
-- PRA DESFAZER:
--   drop policy if exists op_tarefas_privadas on public.op_registros;
--   drop function if exists public.op_meu_nome();
-- =====================================================================

create or replace function public.op_meu_nome()
returns text language sql stable security definer set search_path = public as $$
    select upper(btrim(coalesce(p.nome, ''))) from public.perfis p where p.id = auth.uid()
$$;
revoke all on function public.op_meu_nome() from public, anon;
grant execute on function public.op_meu_nome() to authenticated;

-- Política RESTRITIVA: soma-se às que já existem (não as substitui). Vale para ler e para editar/apagar (que precisam ler a linha antes).
drop policy if exists op_tarefas_privadas on public.op_registros;
create policy op_tarefas_privadas on public.op_registros as restrictive for select to authenticated
using (
    colecao <> 'tarefas'
    or auth.uid() = 'fa338e33-18c9-467e-bf3e-34880fd9324e'::uuid
    or (public.op_meu_nome() <> '' and (
            upper(btrim(coalesce(dados->>'responsavel', ''))) = public.op_meu_nome()
         or upper(btrim(coalesce(dados->>'criadoPor', ''))) = public.op_meu_nome()))
);
