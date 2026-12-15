#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Registro periodico da HORA LEGAL BRASILEIRA — parecer da advogada (15/12/2026), item (g).
A cada execucao (15 min): consulta o NTP do Observatorio Nacional (200.20.186.75 e 200.20.186.94), compara com a hora do
servidor do banco (now() do Postgres, gravado na propria linha do log) e guarda data/hora, fonte e diferenca em
ponto_hora_legal_log (tabela imutavel; a diferenca e calculada pelo proprio banco). Diferenca > 30 s: avisa
(a execucao falha e o GitHub avisa por e-mail) e registra o ajuste no AFD (tipo 4, antes/depois).
Nenhum dado de colaborador passa por aqui.
"""
import datetime as dt, json, os, socket, struct, sys, time, urllib.error, urllib.request

URL = os.environ["SUPABASE_URL"].rstrip("/")
KEY = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
CPF_RESP = "".join(c for c in os.environ.get("CPF_RESPONSAVEL", "") if c.isdigit())
SERVIDORES = [s.strip() for s in os.environ.get("NTP_SERVIDORES", "200.20.186.75,200.20.186.94").split(",") if s.strip()]
PORTA = int(os.environ.get("NTP_PORTA", "123"))
LIMITE_S = 30.0
NTP_EPOCH = 2208988800  # 1900 -> 1970


def ntp(host, timeout=5.0):
    """SNTP: devolve (hora_ntp_em_epoch, hora_local_no_meio_da_consulta, rtt_s)."""
    pkt = b"\x1b" + 47 * b"\0"  # LI=0 VN=3 modo=3 (cliente)
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.settimeout(timeout)
    try:
        t1 = time.time()
        s.sendto(pkt, (host, PORTA))
        dados, _ = s.recvfrom(512)
        t4 = time.time()
    finally:
        s.close()
    if len(dados) < 48 or (dados[0] & 7) != 4 or dados[1] == 0:  # precisa ser resposta de servidor, stratum 1..15
        raise ValueError("resposta NTP invalida")
    seg, frac = struct.unpack("!II", dados[40:48])
    return seg - NTP_EPOCH + frac / 2 ** 32, (t1 + t4) / 2, t4 - t1


def iso(epoch):
    return dt.datetime.fromtimestamp(epoch, dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"


def http(metodo, caminho, corpo=None, cab=None):
    h = {"apikey": KEY, "Authorization": "Bearer " + KEY}
    h.update(cab or {})
    r = urllib.request.Request(URL + caminho, data=corpo, method=metodo, headers=h)
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()


def main():
    resultado, erros = None, []
    for host in SERVIDORES:
        try:
            resultado = (host,) + ntp(host)
            break
        except Exception as e:
            erros.append("%s: %s" % (host, type(e).__name__))
    if not resultado:
        linha = {"fonte": ",".join(SERVIDORES), "erro": "; ".join(erros)[:300]}
        st, _ = http("POST", "/rest/v1/ponto_hora_legal_log", json.dumps([linha]).encode(),
                     {"Content-Type": "application/json", "Prefer": "return=minimal"})
        print("::warning::Nao consegui consultar o NTP do Observatorio Nacional (%s). Registrado no log (HTTP %s)." % (linha["erro"], st))
        return 0
    host, t_ntp, t_local, rtt = resultado
    offset = t_ntp - t_local            # quanto a hora do NTP difere do relogio desta maquina
    # hora legal estimada no instante do INSERT (meio do caminho): hora local + offset
    corpo_ref = lambda t: json.dumps([{"hora_referencia": iso(t), "fonte": host, "rtt_ms": int(rtt * 1000)}]).encode()
    t_a = time.time()
    st, resp = http("POST", "/rest/v1/ponto_hora_legal_log", corpo_ref(t_a + offset + 0.15),
                    {"Content-Type": "application/json", "Prefer": "return=representation"})
    t_b = time.time()
    if st >= 300:
        print("::error::Nao consegui gravar no log da Hora Legal (HTTP %s)." % st)
        return 1
    linha = json.loads(resp)[0]
    # o banco calcula diferenca_ms usando a hora de referencia que mandamos (estimada); refinamos com o meio real do INSERT
    db_epoch = dt.datetime.fromisoformat(linha["verificado_em"].replace("Z", "+00:00")).timestamp()
    ntp_no_insert = ((t_a + t_b) / 2) + offset
    dif_s = db_epoch - ntp_no_insert
    print("Hora Legal (%s): servidor do banco %s | diferenca %+.2f s | rtt NTP %.0f ms." % (host, iso(db_epoch), dif_s, rtt * 1000))
    if abs(dif_s) > LIMITE_S:
        antes, depois = iso(db_epoch), iso(ntp_no_insert)
        extra = {"tipo_afd": 4, "dados": {"antes": antes, "depois": depois, "origem": "hora_legal_automatico", "cpf_resp": CPF_RESP}}
        http("POST", "/rest/v1/ponto_eventos", json.dumps([extra]).encode(), {"Content-Type": "application/json", "Prefer": "return=minimal"})
        print("::error::RELOGIO DO SERVIDOR FORA DA HORA LEGAL: diferenca de %+.1f s (limite %.0f s). Ajuste registrado no AFD (tipo 4)." % (dif_s, LIMITE_S))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
