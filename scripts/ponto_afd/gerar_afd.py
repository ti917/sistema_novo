#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Gerador do AFD (Arquivo Fonte de Dados) do ponto-app — REP-P, Portaria MTP 671/2021.

IMPORTANTE: este arquivo so tem CODIGO. Nenhum dado de colaborador fica no repositorio
(que e publico). O AFD gerado e assinado (.p7s) e enviado pro bucket PRIVADO `ponto-fiscal`
do Supabase. Nada de CPF/nome/horario e impresso no log.

Fontes (somente leitura, exceto --sincronizar):
  ponto_batidas  -> registros tipo 7 (batidas)
  ponto_eventos  -> registros tipo 2 (empregador), 5 (empregados), 6 (eventos do REP-P)
  perfis         -> CPF (dados_admissao.cpf) e nome dos colaboradores

Layout: https://www.gov.br/trabalho-e-emprego/.../leiaute-do-arquivo-fonte-de-dados-afd.pdf
Premissas (o leiaute nao especifica; documentadas aqui):
  * hash SHA-256 do tipo 7 = SHA-256( campos 1 a 7 do registro, como gravados nas posicoes
    001-073, concatenados + hash do tipo 7 ANTERIOR, se houver ). A cadeia e unica e continua por NSR
    (o primeiro tipo 7 de um periodo encadeia com o ultimo do periodo anterior), o que faz o hash do
    comprovante ser o mesmo do AFD (parecer da advogada, 04/12/2026).
  * CRC-16/KERMIT calculado sobre o texto do registro ate antes do campo CRC.
"""
import re, argparse, base64, datetime as dt, hashlib, json, os, subprocess, sys, tempfile, unicodedata
import urllib.request, urllib.parse, urllib.error

FUSO = dt.timezone(dt.timedelta(hours=-3))  # Brasil (sem horario de verao desde 2019)
COLETOR = {"app": "01", "quiosque": "01", "clara": "05"}


def crc16_kermit(data: bytes) -> str:
    crc = 0
    for b in data:
        crc ^= b
        for _ in range(8):
            crc = (crc >> 1) ^ 0x8408 if crc & 1 else crc >> 1
    return "%04X" % crc


def num(v, n):
    s = "".join(ch for ch in str(v or "") if ch.isdigit())
    if len(s) > n:
        raise ValueError("numero maior que o campo (%d > %d)" % (len(s), n))
    return s.rjust(n, "0")


def num_ou_branco(v, n):
    """Campo numerico opcional (CNO/CAEPF): sem valor vai em BRANCO (espacos), nao com zeros.
    Orientacao da advogada (22/12/2026): o leiaute manda preencher com espacos as posicoes nao utilizadas."""
    s = "".join(ch for ch in str(v or "") if ch.isdigit())
    if not s or int(s) == 0:
        return " " * n
    return num(s, n)


def alfa(v, n):
    s = str(v or "")
    # ISO-8859-1: troca o que nao existe nela por '?', corta e completa com espaco
    s = s.encode("latin-1", "replace").decode("latin-1")
    return s[:n].ljust(n)


def parse_ts(s):
    if isinstance(s, dt.datetime):
        d = s
    else:
        d = dt.datetime.fromisoformat(str(s).replace("Z", "+00:00"))
    return d.astimezone(FUSO)


def dh(s):
    d = parse_ts(s)
    return d.strftime("%Y-%m-%dT%H:%M:00") + "-0300"


def com_crc(corpo):
    return corpo + crc16_kermit(corpo.encode("latin-1"))


def campos7(b, cpf):
    """Campos 1 a 7 do registro tipo 7 (posicoes 001-073), usados no hash."""
    return (num(b["nsr"], 9) + "7" + dh(b["data_hora"]) + num(cpf, 12) + dh(b["criado_em"])
            + COLETOR.get(b.get("origem"), "05")
            # on-line ("0") / off-line ("1"): batida feita sem internet e enviada depois
            # fica com o alerta 'envio_atrasado' (a Edge Function grava o horario do celular).
            + ("1" if "envio_atrasado" in str(b.get("alerta") or "") else "0"))


def hash_cadeia(batidas_ordenadas, perfis, hash_ant=""):
    """Hash SHA-256 encadeado (leiaute do AFD: o hash de cada tipo 7 inclui o hash do tipo 7 ANTERIOR).
    Cadeia unica e continua por NSR, desde a primeira batida: assim o hash do comprovante e o do AFD
    de qualquer periodo sao o mesmo. Retorna {nsr: hash}."""
    saida = {}
    for b in batidas_ordenadas:
        cpf = perfis.get(b["colaborador_id"], {}).get("cpf")
        if not cpf:
            raise SystemExit("batida NSR %s sem CPF do colaborador — cadeia de hash nao gerada." % b["nsr"])
        hash_ant = hashlib.sha256((campos7(b, cpf) + hash_ant).encode("latin-1")).hexdigest()
        saida[int(b["nsr"])] = hash_ant
    return saida


def hash_anterior_ao_periodo(sb, primeiro_nsr):
    """Hash do ultimo tipo 7 ANTES do periodo (vazio se nao ha). Le so colunas necessarias, somente leitura."""
    if primeiro_nsr is None:
        return ""
    antes = sb.select("ponto_batidas", "select=nsr,data_hora,criado_em,origem,alerta,colaborador_id&nsr=lt.%d&order=nsr.asc" % primeiro_nsr)
    if not antes:
        return ""
    perfis = carregar_perfis(sb, [b["colaborador_id"] for b in antes])
    h = hash_cadeia(antes, perfis)
    return h[int(antes[-1]["nsr"])]


def resumo_endereco(end):
    """'Rua X, 123, Bairro, Cidade - SP, CEP 00000-000' -> 'RUA X, 123 - CIDADE/SP' (best effort, sem inventar nada)."""
    e = re.sub(r"[\s,;-]*\bCEP\b[\s:]*[\d.\-]*", "", str(end or ""), flags=re.I).strip(" ,;-")
    partes = [x.strip() for x in e.split(",") if x.strip()]
    if not partes:
        return ""
    rua = partes[0]
    numero = ""
    if len(partes) > 1 and re.match(r"^(n[o\u00ba\u00b0.]*\s*)?(\d+[A-Za-z]?|s/?n)$", partes[1], re.I):
        numero = re.sub(r"^n[o\u00ba\u00b0.]*\s*", "", partes[1], flags=re.I)
    cidade = ""
    m = re.search(r"([^,/\-]+?)\s*[-/]\s*([A-Za-z]{2})\s*$", e)
    if m:
        cidade = m.group(1).strip() + "/" + m.group(2).upper()
    elif len(partes) > 2:
        cidade = partes[-1]
    out = rua + (", " + numero if numero else "")
    if cidade:
        out += " - " + cidade
    return out.upper()


def texto_posto(nome, endereco, limite=100):
    """Texto do local de prestacao do servico (parecer de 15/12/2026): 'HOSPITAL X - RUA Y, N - CIDADE/UF', ate 100
    caracteres. O MESMO texto vai no AFD (tipo 2), no comprovante e no espelho. Sem endereco cadastrado, usa so o nome."""
    nome = str(nome or "").strip().upper()
    resumo = resumo_endereco(endereco)
    if not resumo:
        return nome[:limite]
    sobra = limite - len(" - ") - len(resumo)
    if sobra < 10:  # endereco muito longo: corta o endereco, nunca o nome inteiro
        resumo = resumo[:max(10, limite - len(" - ") - min(len(nome), 40))].rstrip(" ,-")
        sobra = limite - len(" - ") - len(resumo)
    return (nome[:max(sobra, 0)].rstrip(" -") + " - " + resumo)[:limite]


def carregar_postos(sb):
    """{nome da unidade (maiusculo, sem espaco extra): texto do posto}. Somente leitura."""
    postos = {}
    try:
        for u in sb.select("unidades_oficiais", "select=nome,endereco&ativo=eq.true"):
            if u.get("nome"):
                postos[str(u["nome"]).strip().upper()] = texto_posto(u["nome"], u.get("endereco"))
    except Exception as ex:  # sem a lista, o AFD sai com o nome da unidade (como antes)
        print("AVISO: nao consegui ler unidades_oficiais para o texto do posto:", type(ex).__name__)
    return postos


def local_posto(local, postos):
    chave = str(local or "").strip().upper()
    return (postos or {}).get(chave) or str(local or "")


def montar_afd(emp, eventos, batidas, perfis, ini, fim, gerado_em, inpi, hash_inicial="", postos=None):
    """emp: dict(cnpj, razao, local, cpf_resp). Retorna (texto, contagens, ultimo_nsr)."""
    cnpj = num(emp["cnpj"], 14)
    linhas = []  # (nsr, texto)
    cont = {2: 0, 3: 0, 4: 0, 5: 0, 6: 0, 7: 0}

    for ev in eventos:
        t = int(ev["tipo_afd"])
        d = ev.get("dados") or {}
        nsr = num(ev["nsr"], 9)
        if t == 2:
            corpo = (nsr + "2" + dh(ev["data_hora"]) + num(d.get("cpf_resp") or emp.get("cpf_resp"), 14)
                     + "1" + cnpj + num_ou_branco(d.get("cno"), 14) + alfa(d.get("razao") or emp["razao"], 150)
                     + alfa(local_posto(d.get("local") or emp.get("local"), postos), 100))
            linhas.append((ev["nsr"], com_crc(corpo)))
        elif t == 5:
            corpo = (nsr + "5" + dh(ev["data_hora"]) + alfa(d.get("operacao", "I"), 1)
                     + num(d.get("cpf"), 12) + alfa(d.get("nome"), 52) + alfa("", 4)
                     + num(d.get("cpf_resp") or emp.get("cpf_resp"), 11))
            linhas.append((ev["nsr"], com_crc(corpo)))
        elif t == 4:
            # Ajuste do relogio: data/hora antes e depois do ajuste + CPF de quem ajustou (11) + CRC.
            corpo = (nsr + "4" + dh(d.get("antes") or ev["data_hora"]) + dh(d.get("depois") or ev["data_hora"])
                     + num(d.get("cpf_resp") or emp.get("cpf_resp"), 11))
            linhas.append((ev["nsr"], com_crc(corpo)))
        elif t == 6:
            corpo = nsr + "6" + dh(ev["data_hora"]) + num(d.get("codigo"), 2)
            linhas.append((ev["nsr"], corpo))
        else:
            continue
        cont[t] += 1

    # tipo 7, em ordem de NSR, com o hash encadeado
    hash_ant = hash_inicial  # hash do tipo 7 imediatamente anterior ao periodo (cadeia continua)
    for b in sorted(batidas, key=lambda x: int(x["nsr"])):
        cpf = perfis.get(b["colaborador_id"], {}).get("cpf")
        if not cpf:
            raise SystemExit("batida NSR %s sem CPF do colaborador — AFD nao gerado." % b["nsr"])
        campos = campos7(b, cpf)
        h = hashlib.sha256((campos + hash_ant).encode("latin-1")).hexdigest()
        hash_ant = h
        linhas.append((b["nsr"], campos + h))
        cont[7] += 1

    linhas.sort(key=lambda x: int(x[0]))

    ultimo = max([int(n) for n, _ in linhas] or [0])
    ident = emp.get("tipo_ident", "1")
    cab = ("000000000" + "1" + ident + cnpj + num_ou_branco(emp.get("cno"), 14) + alfa(emp["razao"], 150)
           + num(inpi, 17) + ini + fim + dh(gerado_em) + "004" + "1" + num(emp.get("dev_cnpj") or cnpj, 14)
           + alfa("", 30))
    saidas = [com_crc(cab)] + [t for _, t in linhas]
    trailer = ("999999999" + "".join(num(cont[k], 9) for k in (2, 3, 4, 5, 6, 7)) + "9")
    saidas.append(trailer)
    saidas.append(alfa("ASSINATURA_DIGITAL_EM_ARQUIVO_P7S", 100))
    return "\r\n".join(saidas) + "\r\n", cont, ultimo


# ---------------------------------------------------------------- AEJ (Anexo VI / gov.br, versao 002)
def _lat(s, n):
    return str(s or "").encode("latin-1", "replace").decode("latin-1")[:n]


DIAS_SEMANA = ["Segunda-feira", "Terça-feira", "Quarta-feira", "Quinta-feira", "Sexta-feira", "Sábado", "Domingo"]


def _hm_min(t):
    h, m = str(t).split(":")
    return int(h) * 60 + int(m)


def _horario_do_dia(jornada, d):
    """Horario contratual vigente no dia d (date) -> (entrada, saida, refeicao|None) ou None.
    Mesma regra do sistema: jornada raiz, sobrescrita pelo historico_alteracoes mais recente
    cuja data_inicio <= d. 12x36 usa 'horario'; 44h usa escala[dia da semana]."""
    if not isinstance(jornada, dict):
        return None
    vig = jornada
    for h in sorted(jornada.get("historico_alteracoes") or [], key=lambda x: str(x.get("data_inicio") or "")):
        if str(d) >= str(h.get("data_inicio") or "9999"):
            vig = h
    tipo = str(vig.get("tipo") or "")
    ref = vig.get("refeicao")
    if tipo.startswith("12"):
        hor = vig.get("horario")
    else:
        dia = (vig.get("escala") or {}).get(DIAS_SEMANA[d.weekday()]) or {}
        hor = dia.get("horario")
        ref = dia.get("refeicao") or ref
    m = re.match(r"\s*(\d{1,2}:\d{2})\s*às\s*(\d{1,2}:\d{2})", str(hor or ""))
    if not m:
        return None
    r = (ref["inicio"], ref["fim"]) if isinstance(ref, dict) and ref.get("inicio") and ref.get("fim") else None
    return (m.group(1).rjust(5, "0"), m.group(2).rjust(5, "0"), r)


def _duracao_min(ent, sai, ref):
    """Minutos da jornada contratual, sem refeicao; horas noturnas (22h-5h) contadas pela
    hora reduzida de 52min30s (CLT art. 73 par.1) — premissa: nota 3 do registro 04."""
    e = _hm_min(ent)
    total = (_hm_min(sai) - e) % 1440 or 1440
    fora = set()
    if ref:
        r0 = _hm_min(ref[0])
        fora = {(r0 + i) % 1440 for i in range((_hm_min(ref[1]) - r0) % 1440)}
    dia = noite = 0
    for i in range(total):
        mm = (e + i) % 1440
        if mm in fora:
            continue
        if mm >= 1320 or mm < 300:
            noite += 1
        else:
            dia += 1
    return dia + int(round(noite * 60 / 52.5))



# ---------------------------------------------------------------- AEJ registro 07 (ausencias) — SO tipo 2
# Mesma regra que a Clara usa pra cobrar ponto esquecido: dia em que a pessoa deveria trabalhar (escala do mes,
# senao a jornada cadastrada), sem NENHUMA batida valida (desconsiderada pelo RH nao conta; hora corrigida vale),
# sem ausencia aprovada, sem feriado e sem justificativa enviada. Na duvida NAO lanca falta (melhor omitir
# do que acusar falta que nao houve). DSR (1), banco de horas (3) e folga compensatoria de feriado (4) NAO sao gerados.
SIGLAS_FORA = {"F", "FP", "FRD", "FER", "ATM", "AF", "DES", "AD", "AL", "TR", "-", ""}
NOMES_DIA_JS = ["Domingo", "Segunda-feira", "Terça-feira", "Quarta-feira", "Quinta-feira", "Sexta-feira", "Sábado"]


def _norm(t):
    return "".join(c for c in unicodedata.normalize("NFD", str(t or "").lower()) if unicodedata.category(c) != "Mn").strip()


def _parse_h(txt):
    return re.search(r"(\d{1,2}):(\d{2})\s*(?:às|as|-|–)\s*(\d{1,2}):(\d{2})", str(txt or ""), re.I)


def _jor_vigente(jor, ds):
    raiz = jor if isinstance(jor, dict) else {}
    hist = raiz.get("historico_alteracoes") or []
    if hist:
        validos = [h for h in hist if h.get("data_inicio") and str(h["data_inicio"]) <= ds]
        base = validos or hist
        return sorted(base, key=lambda h: str(h.get("data_inicio") or ""), reverse=True)[0]
    return raiz


def deve_trabalhar(jornada, ds, linha_escala):
    """True so quando ha certeza de que o dia e de trabalho."""
    jor = _jor_vigente(jornada, ds) or {}
    if linha_escala:
        dias = linha_escala.get("dias") or {}
        d = dias.get(str(int(ds[8:10]))) or dias.get(int(ds[8:10]))
        if not d:
            return False
        sigla = str(d.get("sigla") or "").upper().strip()
        hor = str(d.get("horario") or "")
        if sigla in SIGLAS_FORA or re.search("folga", hor, re.I):
            return False
        return bool(_parse_h(hor) or _parse_h(jor.get("horario")))
    data = dt.date.fromisoformat(ds)
    if "12x36" in str(jor.get("tipo") or ""):
        if not jor.get("data_inicio") or not jor.get("horario"):
            return False
        diff = (data - dt.date.fromisoformat(str(jor["data_inicio"])[:10])).days
        primeiro = (jor.get("status_inicio") or "Trabalho") == "Trabalho"
        trab = primeiro if diff % 2 == 0 else (not primeiro)
        return bool(trab and _parse_h(jor["horario"]))
    c = (jor.get("escala") or {}).get(NOMES_DIA_JS[(data.weekday() + 1) % 7])
    if c:
        if c.get("status") == "Folga":
            return False
        return bool(_parse_h(c.get("horario")))
    return False


def _hora_valida(cartao, campo):
    c = (cartao.get("correcoes") or {}).get(campo) if isinstance(cartao.get("correcoes"), dict) else None
    if c and c.get("desconsiderada"):
        return None
    if c and c.get("hora"):
        return c["hora"]
    return cartao.get(campo + "_hora")


def calcular_faltas(sb, perfis, ini, fim):
    """-> (lista [(colaborador_id, 'AAAA-MM-DD')], avisos). Nunca levanta: qualquer falha vira aviso."""
    avisos, faltas = [], []
    try:
        ids = sorted(perfis)
        if not ids:
            return [], avisos
        hoje = dt.datetime.now(FUSO).date()
        ult = min(dt.date.fromisoformat(fim), hoje - dt.timedelta(days=1))
        d0 = dt.date.fromisoformat(ini)
        if ult < d0:
            return [], avisos
        lista = ",".join(ids)
        cfg = {c["colaborador_id"]: str(c.get("data_inicio_ponto") or "")[:10]
               for c in sb.select("config_ponto_whatsapp", "select=colaborador_id,data_inicio_ponto&colaborador_id=in.(%s)" % lista)}
        cartoes = {}
        for c in sb.select("pontos_diarios_whatsapp",
                           "select=colaborador_id,data,entrada_hora,ida_refeicao_hora,volta_refeicao_hora,saida_hora,correcoes"
                           "&colaborador_id=in.(%s)&data=gte.%s&data=lte.%s" % (lista, d0, ult)):
            cartoes[(c["colaborador_id"], str(c["data"])[:10])] = c
        aus = sb.select("ausencias", "select=colaborador_id,data_inicio,data_fim&status=eq.Aprovado&colaborador_id=in.(%s)"
                        "&data_inicio=lte.%s&data_fim=gte.%s" % (lista, ult, d0))
        ocs = sb.select("ocorrencias_ponto", "select=colaborador_id,data_falha,status&colaborador_id=in.(%s)"
                        "&data_falha=gte.%s&data_falha=lte.%s" % (lista, d0, ult))
        ferias = sb.select("feriados_unidade", "select=data,unidade,recorrente")
        unidades = sorted({p.get("unidade") for p in perfis.values() if p.get("unidade")})
        meses = sorted({str(d0 + dt.timedelta(days=i))[:7] for i in range((ult - d0).days + 1)})
        escalas = {}
        if unidades:
            q = "select=unidade,mes_ano,dados_escala,created_at&unidade=in.(%s)&mes_ano=in.(%s)&order=created_at.desc" % (
                ",".join(urllib.parse.quote('"%s"' % u) for u in unidades), ",".join(meses))
            for e in sb.select("escalas_mensais", q):
                k = (e["unidade"], e["mes_ano"])
                if k in escalas:
                    continue
                linhas = e.get("dados_escala")
                if isinstance(linhas, str):
                    try:
                        linhas = json.loads(linhas)
                    except Exception:
                        linhas = None
                if isinstance(linhas, list):
                    escalas[k] = linhas

        def e_feriado(ds, unidade):
            for f in ferias:
                fd = str(f.get("data") or "")[:10]
                if not fd or (f.get("unidade") and f["unidade"] != unidade):
                    continue
                if fd == ds or (f.get("recorrente") and fd[5:] == ds[5:]):
                    return True
            return False

        ignorados = 0
        for cid in ids:
            p = perfis[cid]
            inicio = cfg.get(cid)
            if not inicio or p.get("status") != "Ativo":
                ignorados += 1
                continue
            alvo = _norm(p.get("nome"))
            for i in range((ult - d0).days + 1):
                ds = str(d0 + dt.timedelta(days=i))
                if ds < inicio:
                    continue
                arr = escalas.get((p.get("unidade"), ds[:7]))
                linha = None
                if arr:
                    linha = next((l for l in arr if str(l.get("id_colaborador")) == str(cid)), None) or \
                        next((l for l in arr if _norm(l.get("nome")) == alvo), None)
                if not deve_trabalhar(p.get("jornada"), ds, linha):
                    continue
                cartao = cartoes.get((cid, ds))
                if cartao and any(_hora_valida(cartao, k) for k in ("entrada", "ida_refeicao", "volta_refeicao", "saida")):
                    continue
                if any(a["colaborador_id"] == cid and a["data_inicio"] <= ds <= a["data_fim"] for a in aus):
                    continue
                if any(o["colaborador_id"] == cid and str(o["data_falha"])[:10] == ds and o.get("status") != "Aguardando Colaborador" for o in ocs):
                    continue
                if e_feriado(ds, p.get("unidade")):
                    continue
                faltas.append((cid, ds))
        if ignorados:
            avisos.append("registro 07: %d colaborador(es) sem data de inicio do ponto ou nao Ativo(s) ficaram sem faltas calculadas" % ignorados)
    except SystemExit:
        raise
    except Exception as e:
        avisos.append("registro 07 (faltas) NAO gerado por erro: %s" % type(e).__name__)
        return [], avisos
    return faltas, avisos


def montar_aej(emp, batidas, perfis, ini, fim, gerado_em, inpi, dev, faltas07=None):
    """Registros 01, 02, 03, 04, 05, 08 e 99 (campos separados por '|', sem '|' no fim).
    PENDENTE: registro 07 (ausencias/banco de horas) — depende do tratamento de ponto."""
    avisos = ["registro 07: gerado SO o tipo 2 (falta nao justificada); DSR (1), banco de horas (3) e folga compensatoria de feriado (4) NAO gerados (regras a definir)"]
    cnpj = num(emp["cnpj"], 14)
    cab = ["|".join(["01", "1", cnpj, "", "", _lat(emp["razao"], 150), ini, fim, dh(gerado_em), "002"]),
           "|".join(["02", "1", "3", num(inpi, 17)])]
    cont = {k: 0 for k in range(1, 9)}
    cont[1], cont[2] = 1, 1

    por_cpf = {}
    for b in batidas:
        cpf = perfis.get(b["colaborador_id"], {}).get("cpf")
        if not cpf:
            raise SystemExit("batida NSR %s sem CPF do colaborador — AEJ nao gerado." % b["nsr"])
        por_cpf.setdefault(cpf, []).append(b)
    vinc, vincs = {}, []
    for i, cpf in enumerate(sorted(por_cpf), 1):
        vinc[cpf] = i
        pf = next((perfis[x] for x in perfis if perfis[x]["cpf"] == cpf), {})
        vincs.append("|".join(["03", str(i), num(cpf, 11), _lat(pf.get("nome"), 150)]))
        cont[3] += 1

    codigos = {}   # (ent, sai, ref, dur) -> codigo
    marcas = []
    sem_horario = 0
    for cpf, lst in sorted(por_cpf.items(), key=lambda kv: vinc[kv[0]]):
        lst.sort(key=lambda x: int(x["nsr"]))
        jornada = next((perfis[x].get("jornada") for x in perfis if perfis[x]["cpf"] == cpf), None)
        ultimo_tipo, ultimo_ts, seq, aberto = None, None, 0, False
        for b in lst:
            ts = parse_ts(b["data_hora"])
            if ultimo_tipo is None or ultimo_tipo == "saida" or (ts - ultimo_ts) > dt.timedelta(hours=14):
                seq, aberto = 0, False
            t = b["tipo"]
            if t in ("entrada", "volta_refeicao"):
                tp = "E"
            elif t in ("ida_refeicao", "saida"):
                tp = "S"
            else:  # batida extra: alterna com a anterior
                tp = "S" if aberto else "E"
            if tp == "E":
                seq += 1
                aberto = True
            else:
                aberto = False
            cod = ""
            if tp == "E" and seq == 1:
                h = _horario_do_dia(jornada, ts.date())
                if h:
                    chave = (h[0], h[1], h[2], _duracao_min(*h))
                    cod = codigos.setdefault(chave, "H%d" % (len(codigos) + 1))
                else:
                    sem_horario += 1
            marcas.append("|".join(["05", str(vinc[cpf]), dh(b["data_hora"]), "1", tp, str(max(seq, 1)).rjust(3, "0"), "O", cod, ""]))
            cont[5] += 1
            ultimo_tipo, ultimo_ts = t, ts

    horarios = []
    for (ent, sai, ref, dur), cod in sorted(codigos.items(), key=lambda kv: int(kv[1][1:])):
        if ref:
            pares = [ent, ref[0], ref[1], sai]
        else:
            pares = [ent, sai, "", ""]
        horarios.append("|".join(["04", cod, str(dur)] + [x.replace(":", "") for x in pares]))
        cont[4] += 1
    if sem_horario:
        avisos.append("%d jornada(s) sem horario contratual cadastrado (folga/sem jornada): codHorContratual vazio" % sem_horario)
    if not dev.get("email"):
        avisos.append("registro 08 sem e-mail do desenvolvedor (defina DEV_EMAIL)")
    regs07 = []
    for cid, ds in sorted(faltas07 or [], key=lambda x: (perfis.get(x[0], {}).get("cpf") or "", x[1])):
        cpf = perfis.get(cid, {}).get("cpf")
        if cpf in vinc:
            regs07.append("|".join(["07", str(vinc[cpf]), "2", ds, "", ""]))
            cont[7] += 1
    if faltas07 and len(regs07) < len(faltas07):
        avisos.append("registro 07: %d falta(s) de colaborador(es) sem nenhuma batida no periodo ficaram de fora (nao ha vinculo no AEJ)" % (len(faltas07) - len(regs07)))
    L = cab + vincs + horarios + marcas + regs07
    L.append("|".join(["08", _lat(dev["nome"], 150), _lat(dev["versao"], 8), "1", num(dev["cnpj"], 14),
                       _lat(dev["razao"], 150), _lat(dev.get("email"), 50)]))
    cont[8] = 1
    L.append("|".join(["99"] + [str(cont[k]) for k in range(1, 9)]))
    L.append(alfa("ASSINATURA_DIGITAL_EM_ARQUIVO_P7S", 100))
    return "\r\n".join(L) + "\r\n", cont, avisos


# ---------------------------------------------------------------- Supabase (REST)
class Supa:
    def __init__(self, url, key):
        self.url, self.key = url.rstrip("/"), key

    def _req(self, method, path, body=None, headers=None):
        h = {"apikey": self.key, "Authorization": "Bearer " + self.key}
        h.update(headers or {})
        r = urllib.request.Request(self.url + path, data=body, method=method, headers=h)
        try:
            with urllib.request.urlopen(r, timeout=120) as resp:
                return resp.read()
        except urllib.error.HTTPError as e:
            raise SystemExit("Supabase %s %s -> HTTP %s" % (method, path.split("?")[0], e.code))

    def select(self, tabela, query):
        saida, passo, ini = [], 1000, 0
        while True:
            p = "/rest/v1/%s?%s" % (tabela, query)
            dados = json.loads(self._req("GET", p, headers={"Range-Unit": "items", "Range": "%d-%d" % (ini, ini + passo - 1)}))
            saida += dados
            if len(dados) < passo:
                return saida
            ini += passo

    def insert(self, tabela, linhas):
        self._req("POST", "/rest/v1/" + tabela, json.dumps(linhas).encode(),
                  {"Content-Type": "application/json", "Prefer": "return=minimal"})

    def upload(self, caminho, conteudo, mime):
        self._req("POST", "/storage/v1/object/ponto-fiscal/" + urllib.parse.quote(caminho), conteudo,
                  {"Content-Type": mime, "x-upsert": "true"})


def carregar_perfis(sb, ids):
    perfis = {}
    ids = sorted(set(ids))
    for i in range(0, len(ids), 50):
        lote = ",".join(ids[i:i + 50])
        for p in sb.select("perfis", "select=id,nome,unidade,status,dados_admissao&id=in.(%s)" % lote):
            da = p.get("dados_admissao") or {}
            if isinstance(da, str):
                try:
                    da = json.loads(da)
                except Exception:
                    da = {}
            perfis[p["id"]] = {"nome": p.get("nome"), "cpf": "".join(c for c in str(da.get("cpf") or "") if c.isdigit()),
                               "jornada": da.get("jornada"), "unidade": p.get("unidade"), "status": p.get("status")}
    return perfis


def sincronizar(sb, emp, perfis_ids):
    """Cria (uma vez) o registro tipo 2 do empregador e o tipo 5 'I' de cada colaborador que
    ainda nao tem. So INSERE em ponto_eventos (tabela nova, imutavel). Rode ANTES da producao."""
    if not emp.get("cpf_resp"):
        raise SystemExit("--sincronizar exige o CPF do responsavel (CPF_RESPONSAVEL).")
    existentes = sb.select("ponto_eventos", "select=tipo_afd,dados&tipo_afd=in.(2,5)")
    tem2 = any(e["tipo_afd"] == 2 for e in existentes)
    cpfs5 = {(e["dados"] or {}).get("cpf") for e in existentes if e["tipo_afd"] == 5}
    novos = []
    if not tem2:
        novos.append({"tipo_afd": 2, "dados": {"cpf_resp": emp["cpf_resp"], "cnpj": emp["cnpj"],
                                               "razao": emp["razao"], "local": emp.get("local", "")}})
    perfis = carregar_perfis(sb, perfis_ids)
    # Um tipo 2 por posto (local de prestacao de servicos): o hospital/unidade onde o colaborador trabalha.
    locais = {(e["dados"] or {}).get("local") for e in existentes if e["tipo_afd"] == 2}
    for u in sorted({p.get("unidade") for p in perfis.values() if p.get("unidade")}):
        if u not in locais:
            novos.append({"tipo_afd": 2, "dados": {"cpf_resp": emp["cpf_resp"], "cnpj": emp["cnpj"],
                                                   "razao": emp["razao"], "local": u}})
            locais.add(u)
    for pid, p in perfis.items():
        if p["cpf"] and p["cpf"] not in cpfs5:
            novos.append({"tipo_afd": 5, "dados": {"operacao": "I", "cpf": p["cpf"], "nome": p["nome"],
                                                   "cpf_resp": emp["cpf_resp"]}})
            cpfs5.add(p["cpf"])
    for n in novos:  # um a um: o NSR sai na ordem
        sb.insert("ponto_eventos", [n])
    print("sincronizar: %d evento(s) criado(s)." % len(novos))


def assinar_p7s(caminho_txt, pfx_b64, senha):
    with tempfile.TemporaryDirectory() as td:
        pfx, sen, key, crt, ca = [os.path.join(td, n) for n in ("c.pfx", "s", "k.pem", "c.pem", "ca.pem")]
        open(pfx, "wb").write(base64.b64decode(pfx_b64))
        open(sen, "w").write(senha)
        run = lambda a: subprocess.run(a, check=True, capture_output=True)
        run(["openssl", "pkcs12", "-in", pfx, "-legacy", "-passin", "file:" + sen, "-nocerts", "-nodes", "-out", key])
        run(["openssl", "pkcs12", "-in", pfx, "-legacy", "-passin", "file:" + sen, "-clcerts", "-nokeys", "-out", crt])
        cmd = ["openssl", "cms", "-sign", "-binary", "-in", caminho_txt, "-signer", crt, "-inkey", key,
               "-md", "sha256", "-outform", "DER", "-out", caminho_txt + ".p7s"]
        if subprocess.run(["openssl", "pkcs12", "-in", pfx, "-legacy", "-passin", "file:" + sen, "-cacerts", "-nokeys",
                           "-out", ca], capture_output=True).returncode == 0 and os.path.getsize(ca) > 0:
            cmd += ["-certfile", ca]
        run(cmd)  # sem -nodetach = assinatura destacada (.p7s separado)
    return caminho_txt + ".p7s"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ini", required=True, help="AAAA-MM-DD")
    ap.add_argument("--fim", required=True, help="AAAA-MM-DD")
    ap.add_argument("--inpi", default="")
    ap.add_argument("--empresa", default="", help="filtra ponto_batidas.empresa (vazio = todas)")
    ap.add_argument("--sincronizar", action="store_true")
    ap.add_argument("--sem-assinar", action="store_true")
    ap.add_argument("--sem-upload", action="store_true")
    a = ap.parse_args()

    emp = {"cnpj": os.environ["EMP_CNPJ"], "razao": os.environ.get("EMP_RAZAO", ""),
           "local": os.environ.get("EMP_LOCAL", ""), "cpf_resp": os.environ.get("CPF_RESPONSAVEL", "")}
    sb = Supa(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    ini_ts, fim_ts = a.ini + "T00:00:00-03:00", a.fim + "T23:59:59-03:00"
    q = "select=*&data_hora=gte.%s&data_hora=lte.%s&order=nsr.asc" % (urllib.parse.quote(ini_ts), urllib.parse.quote(fim_ts))
    if a.empresa:
        q += "&empresa=eq." + urllib.parse.quote(a.empresa)
    batidas = sb.select("ponto_batidas", q)
    print("batidas no periodo:", len(batidas), "| empresas:", sorted({b.get("empresa") or "" for b in batidas}))

    if a.sincronizar:
        sincronizar(sb, emp, [b["colaborador_id"] for b in batidas])

    eventos = sb.select("ponto_eventos", "select=*&order=nsr.asc")
    perfis = carregar_perfis(sb, [b["colaborador_id"] for b in batidas])
    gerado = dt.datetime.now(FUSO)
    primeiro = min([int(b["nsr"]) for b in batidas], default=None)
    hash_ini = hash_anterior_ao_periodo(sb, primeiro)
    postos = carregar_postos(sb)
    texto, cont, _ = montar_afd(emp, eventos, batidas, perfis, a.ini, a.fim, gerado, a.inpi, hash_ini, postos)
    print("registros por tipo:", cont)
    if not a.inpi:
        print("AVISO: sem numero de registro no INPI — arquivo e um RASCUNHO, nao serve para fiscalizacao.")

    nome = "AFD%s%sREP_P%s.txt" % (num(a.inpi, 17), num(emp["cnpj"], 14), "" if a.inpi else "_RASCUNHO")
    pasta = os.path.join(tempfile.gettempdir(), "afd_out")
    os.makedirs(pasta, exist_ok=True)
    caminho = os.path.join(pasta, nome)
    open(caminho, "wb").write(texto.encode("latin-1"))
    dev = {"nome": "Soul Gestao - Ponto", "versao": os.environ.get("PTRP_VERSAO", "1.0"), "cnpj": emp["cnpj"],
           "razao": emp["razao"], "email": os.environ.get("DEV_EMAIL", "")}
    faltas07, avisos07 = calcular_faltas(sb, perfis, a.ini, a.fim)
    aej, cont_aej, avisos = montar_aej(emp, batidas, perfis, a.ini, a.fim, gerado, a.inpi, dev, faltas07)
    avisos = avisos + avisos07
    print("AEJ registros:", cont_aej)
    for av in avisos:
        print("AVISO AEJ:", av)
    caminho_aej = os.path.join(pasta, "AEJ%s%s%s.txt" % (num(emp["cnpj"], 14), a.ini.replace("-", ""), "" if a.inpi else "_RASCUNHO"))
    open(caminho_aej, "wb").write(aej.encode("latin-1"))
    arquivos = [caminho, caminho_aej]
    if not a.sem_assinar:
        for f in list(arquivos):
            arquivos.append(assinar_p7s(f, os.environ["SEFAZ_CERT_PFX_BASE64"], os.environ["SEFAZ_CERT_SENHA"]))
        print("assinados (.p7s).")
    if not a.sem_upload:
        for f in arquivos:
            sb.upload("%s/%s/%s" % ("aej" if os.path.basename(f).startswith("AEJ") else "afd", a.ini[:7], os.path.basename(f)), open(f, "rb").read(), "application/octet-stream")
        print("enviados para o bucket privado ponto-fiscal (afd/ e aej/ em %s)." % a.ini[:7])


if __name__ == "__main__":
    main()
