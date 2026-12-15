#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Monitor de disponibilidade do ponto-app (REP-P) — eventos 08 (queda) e 07 (retorno) do AFD tipo 6.
Parecer da advogada (15/12/2026): o monitor tem que rodar FORA da estrutura do Supabase, registrando o 08 com a hora da
queda e o 07 com a hora do retorno. Aqui ele roda no GitHub Actions (a cada 5 min).

Como funciona:
  * checa o REST do Supabase (uma leitura de verdade no banco) e a Edge Function whatsapp-auth (qualquer resposta HTTP < 500);
  * o ESTADO (up/down e a hora em que caiu) fica fora do Supabase (cache do GitHub Actions, arquivo estado/estado.json);
  * caiu -> guarda a hora da PRIMEIRA falha (ainda nao da pra gravar: o banco esta fora);
  * voltou -> grava em ponto_eventos: tipo 6 codigo 08 com data_hora = hora da queda, depois tipo 6 codigo 07 com data_hora = agora.
So INSERE em ponto_eventos (tabela imutavel). Nenhum dado de colaborador passa por aqui.
Limite conhecido: o GitHub pode atrasar/pular execucoes agendadas; a hora da queda e a da primeira checagem que falhou.
"""
import datetime as dt, json, os, sys, time, urllib.error, urllib.request

URL = os.environ["SUPABASE_URL"].rstrip("/")
KEY = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
ARQ = os.environ.get("ESTADO_ARQ", "estado/estado.json")
TENTATIVAS = int(os.environ.get("TENTATIVAS", "3"))
ESPERA = float(os.environ.get("ESPERA_S", "15"))


def agora():
    return dt.datetime.now(dt.timezone.utc)


def iso(d):
    return d.astimezone(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"


def http(metodo, caminho, corpo=None, cabecalhos=None, timeout=10):
    h = {"apikey": KEY, "Authorization": "Bearer " + KEY}
    h.update(cabecalhos or {})
    r = urllib.request.Request(URL + caminho, data=corpo, method=metodo, headers=h)
    try:
        with urllib.request.urlopen(r, timeout=timeout) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as e:
        return e.code, b""


def checar():
    """(ok, motivo). Cai se o banco nao responde 200 ou se a Edge Function nao responde (erro 5xx / sem resposta)."""
    try:
        st, corpo = http("GET", "/rest/v1/ponto_batidas?select=nsr&limit=1")
        if st != 200 or not isinstance(json.loads(corpo or b"null"), list):
            return False, "banco HTTP %s" % st
    except Exception as e:
        return False, "banco %s" % type(e).__name__
    try:
        st, _ = http("OPTIONS", "/functions/v1/whatsapp-auth")
        if st >= 500:
            return False, "funcao HTTP %s" % st
    except Exception as e:
        return False, "funcao %s" % type(e).__name__
    return True, ""


def checar_com_tentativas():
    motivo = ""
    for i in range(TENTATIVAS):
        ok, motivo = checar()
        if ok:
            return True, ""
        if i < TENTATIVAS - 1:
            time.sleep(ESPERA)
    return False, motivo


def ler_estado():
    try:
        return json.load(open(ARQ, encoding="utf-8"))
    except Exception:
        return {"status": "up"}


def gravar_estado(e):
    os.makedirs(os.path.dirname(ARQ) or ".", exist_ok=True)
    json.dump(e, open(ARQ, "w", encoding="utf-8"))


def inserir_evento(codigo, quando, extra=None):
    dados = {"codigo": codigo, "origem": "monitor_externo"}
    dados.update(extra or {})
    st, _ = http("POST", "/rest/v1/ponto_eventos",
                 json.dumps([{"tipo_afd": 6, "data_hora": iso(quando), "dados": dados}]).encode(),
                 {"Content-Type": "application/json", "Prefer": "return=minimal"}, timeout=30)
    if st >= 300:
        raise RuntimeError("insert evento %s -> HTTP %s" % (codigo, st))


def main():
    est = ler_estado()
    t0 = agora()
    ok, motivo = checar_com_tentativas()
    if ok:
        if est.get("status") == "down":
            quando_caiu = dt.datetime.fromisoformat(est["caiu_em"].replace("Z", "+00:00"))
            if not est.get("oito_gravado"):
                inserir_evento("08", quando_caiu, {"motivo": est.get("motivo", "")})
                est["oito_gravado"] = True
                gravar_estado(est)  # se o 07 falhar abaixo, o 08 nao e gravado de novo
            volta = agora()
            inserir_evento("07", volta)
            print("RETORNO registrado: queda %s -> volta %s (eventos 08 e 07 gravados)." % (iso(quando_caiu), iso(volta)))
            est = {"status": "up"}
        est["ultimo_ok"] = iso(agora())
        gravar_estado(est)
        print("sistema disponivel.")
        return 0
    if est.get("status") != "down":
        est = {"status": "down", "caiu_em": iso(t0), "motivo": motivo, "oito_gravado": False}
        print("::warning::SISTEMA INDISPONIVEL desde %s (%s). O evento 08 sera gravado quando voltar." % (est["caiu_em"], motivo))
    else:
        print("::warning::sistema continua indisponivel desde %s (%s)." % (est["caiu_em"], motivo))
    gravar_estado(est)
    return 0


if __name__ == "__main__":
    sys.exit(main())
