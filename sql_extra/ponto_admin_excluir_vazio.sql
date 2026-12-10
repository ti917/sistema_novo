-- Controle de Ponto: "Voltar o dia ao normal" (10/12/2026)
-- Permite ao ADMIN apagar SOMENTE o registro de ponto VAZIO do dia (criado ao clicar no dia no calendario):
-- sem nenhuma batida original, sem batida extra, sem correcao e sem historico de edicao.
-- Registro com qualquer batida NAO pode ser apagado (Portaria 671/2021) - a propria regra do banco impede.
-- So cria uma politica nova. Nao altera nem apaga nada que ja existe.
-- Desfazer: drop policy "ponto_admin_delete_vazio" on public.pontos_diarios_whatsapp;
drop policy if exists "ponto_admin_delete_vazio" on public.pontos_diarios_whatsapp;
create policy "ponto_admin_delete_vazio" on public.pontos_diarios_whatsapp for delete to authenticated
using (
  exists (select 1 from public.perfis p where p.id = auth.uid() and p.perfil = 'Admin')
  and entrada_hora is null and ida_refeicao_hora is null and volta_refeicao_hora is null and saida_hora is null
  and coalesce(batidas_extras::text, '[]') in ('[]', 'null')
  and coalesce(correcoes::text, '{}') in ('{}', 'null')
  and coalesce(historico_edicoes::text, '[]') in ('[]', 'null')
);
notify pgrst, 'reload schema';
