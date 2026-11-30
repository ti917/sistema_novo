-- CORRECAO: o vinculo do Admin/RH com o colaborador fica em perfis.permissoes (nao em coluna propria).
-- So substitui a funcao do gatilho (o gatilho ja existe). Nao altera dados.

create or replace function public.trg_ponto_evento_tipo5()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  reg record; v_cpf text; v_cpf_ant text := ''; v_nome text; v_op text;
  v_resp_cpf text := null; v_resp jsonb; v_alvo uuid; v_ja boolean;
begin
  begin
    if tg_op = 'DELETE' then reg := old; else reg := new; end if;
    v_cpf := public._cpf_digitos(to_jsonb(reg)->'dados_admissao');
    v_nome := to_jsonb(reg)->>'nome';
    if tg_op in ('UPDATE','DELETE') then v_cpf_ant := public._cpf_digitos(to_jsonb(old)->'dados_admissao'); end if;
    if coalesce(v_cpf,'') = '' then return null; end if;

    select exists(select 1 from public.ponto_eventos where tipo_afd = 5 and dados->>'cpf' = v_cpf) into v_ja;

    if tg_op = 'DELETE' then
      if not v_ja then return null; end if;
      v_op := 'E';
    elsif tg_op = 'INSERT' then
      v_op := case when v_ja then 'A' else 'I' end;
    else
      -- UPDATE: so quando CPF ou nome mudaram (evita ruido a cada login/edicao qualquer)
      if v_cpf = v_cpf_ant and coalesce(to_jsonb(old)->>'nome','') = coalesce(v_nome,'') then return null; end if;
      v_op := case when v_ja then 'A' else 'I' end;
    end if;

    -- CPF de quem fez: colaborador vinculado ao usuario logado (ou a propria ficha dele)
    if auth.uid() is not null then
      select to_jsonb(p) into v_resp from public.perfis p where p.id = auth.uid();
      if v_resp is not null then
        v_alvo := nullif(coalesce(
          case when jsonb_typeof(v_resp->'permissoes') = 'object' then v_resp->'permissoes'->>'colaborador_vinculado_id' end,
          case when jsonb_typeof(v_resp->'permissoes') = 'string' then ((v_resp->>'permissoes')::jsonb)->>'colaborador_vinculado_id' end,
          v_resp->>'colaborador_vinculado_id'), '')::uuid;
        if v_alvo is not null then
          select public._cpf_digitos(to_jsonb(p)->'dados_admissao') into v_resp_cpf from public.perfis p where p.id = v_alvo;
        end if;
        if coalesce(v_resp_cpf,'') = '' then v_resp_cpf := public._cpf_digitos(v_resp->'dados_admissao'); end if;
      end if;
    end if;

    insert into public.ponto_eventos (tipo_afd, dados)
    values (5, jsonb_strip_nulls(jsonb_build_object(
      'operacao', v_op, 'cpf', v_cpf, 'nome', v_nome,
      'cpf_resp', nullif(v_resp_cpf, ''))));
  exception when others then
    null; -- nunca derruba a operacao do sistema
  end;
  return null;
end $$;
