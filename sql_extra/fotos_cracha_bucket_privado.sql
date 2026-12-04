-- ETAPA 1 (só ADITIVA): bucket PRIVADO para fotos de crachá.
-- Não altera nem apaga nada do bucket `documentos`, nem a coluna url_foto. Pode rodar mais de uma vez.
-- Depois de rodar: GitHub > Actions > "Copiar fotos de crachá p/ bucket privado" (começa em simulação).

-- 1) Bucket privado (public = false): o link público NÃO funciona nele, só link assinado (temporário).
insert into storage.buckets (id, name, public)
values ('fotos-crachas', 'fotos-crachas', false)
on conflict (id) do nothing;

-- 2) Coluna nova (guarda o caminho da cópia privada). A url_foto antiga continua intacta.
alter table public.fotos_cracha add column if not exists caminho_privado text;

-- 3) Usuários logados no sistema podem ler (gerar link assinado) e enviar.
drop policy if exists fotos_crachas_select on storage.objects;
create policy fotos_crachas_select on storage.objects
  for select to authenticated
  using (bucket_id = 'fotos-crachas');

drop policy if exists fotos_crachas_insert on storage.objects;
create policy fotos_crachas_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'fotos-crachas');

-- 4) A página foto-cracha.html (aberta pelo colaborador no WhatsApp, sem login) só PODE ENVIAR,
--    e só dentro da pasta Fotos_Cracha/. Não consegue ler nem listar.
drop policy if exists fotos_crachas_insert_anon on storage.objects;
create policy fotos_crachas_insert_anon on storage.objects
  for insert to anon
  with check (bucket_id = 'fotos-crachas' and name like 'Fotos_Cracha/%');

-- OBS: nenhuma política de DELETE/UPDATE: ninguém apaga nem troca arquivo por aqui.
-- Limitação conhecida: qualquer usuário logado (não só RH/gestor) consegue gerar link se souber o
-- caminho. Dá pra apertar depois com uma função de permissão (como a da Secretaria).
