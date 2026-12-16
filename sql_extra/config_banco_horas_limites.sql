-- Limites do banco de horas por unidade (opcionais, em horas). So ADICIONA colunas novas; nao altera nem apaga nada.
alter table public.config_banco_horas add column if not exists limite_positivo_horas numeric;
alter table public.config_banco_horas add column if not exists limite_negativo_horas numeric;
