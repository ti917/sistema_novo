#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Comprovante de Registro de Ponto do Trabalhador (Portaria MTP 671/2021, art. 79) em PDF.

RASCUNHO / SEM ASSINATURA: este script so monta o PDF com TODOS os campos do art. 79.
A assinatura digital PAdES (ICP-Brasil, e-CNPJ da Soul, arts. 80 e 88) e o numero do INPI
ainda NAO existem; sem eles o PDF sai marcado como RASCUNHO e nao vale como comprovante oficial.

Campos (art. 79): titulo, NSR, nome e CNPJ do empregador, local da prestacao do servico (quando fora
do estabelecimento), nome e CPF do empregado, data e hora da marcacao, numero do INPI e hash SHA-256
da marcacao.

HASH: o MESMO hash encadeado do registro tipo 7 do AFD (parecer da advogada, 04/12/2026): SHA-256 dos
campos NSR+tipo+data/hora+CPF+criado_em+coletor+on/off-line + hash do tipo 7 anterior. A cadeia e unica e
continua por NSR (gerar_afd.hash_cadeia), entao o codigo do comprovante bate com o do AFD de qualquer periodo.

Uso (le do Supabase, so leitura; nao grava nada):
  SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... EMP_CNPJ=... EMP_RAZAO=... \
  python3 gerar_comprovante.py --nsr 123 [--inpi 0000...] [--saida pasta]
"""
import textwrap
import argparse, datetime as dt, hashlib, os, sys, urllib.parse

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gerar_afd as afd  # reutiliza num(), dh(), COLETOR, Supa e FUSO (nada e alterado la)

from reportlab.lib.pagesizes import A5
from reportlab.pdfgen import canvas


def _cpf(c):
    c = "".join(ch for ch in str(c or "") if ch.isdigit())
    return "%s.%s.%s-%s" % (c[:3], c[3:6], c[6:9], c[9:]) if len(c) == 11 else (c or "-")


def _cnpj(c):
    c = "".join(ch for ch in str(c or "") if ch.isdigit())
    return "%s.%s.%s/%s-%s" % (c[:2], c[2:5], c[5:8], c[8:12], c[12:]) if len(c) == 14 else (c or "-")


def hash_marcacao(sb, b):
    """Hash encadeado da marcacao b (igual ao do AFD). Le as batidas com NSR ate a dela, somente leitura."""
    ate = sb.select("ponto_batidas", "select=nsr,data_hora,criado_em,origem,alerta,colaborador_id&nsr=lte.%d&order=nsr.asc" % int(b["nsr"]))
    perfis = afd.carregar_perfis(sb, [x["colaborador_id"] for x in ate])
    return afd.hash_cadeia(ate, perfis)[int(b["nsr"])]


def _quando(iso):
    d = dt.datetime.fromisoformat(str(iso).replace("Z", "+00:00")).astimezone(afd.FUSO)
    return d.strftime("%d/%m/%Y"), d.strftime("%H:%M:%S") + " (UTC-03:00)"


def montar_pdf(caminho, b, colab, emp, inpi="", h="", postos=None, assinado=False):
    """b: linha de ponto_batidas; colab: dict(nome, cpf); emp: dict(cnpj, razao, local)."""
    data, hora = _quando(b["data_hora"])
    rascunho = not inpi
    c = canvas.Canvas(caminho, pagesize=A5)
    W, H = A5
    y = H - 40
    c.setFont("Helvetica-Bold", 13)
    c.drawCentredString(W / 2, y, "Comprovante de Registro de Ponto do Trabalhador")
    y -= 14
    if rascunho:
        c.setFont("Helvetica-Bold", 9)
        c.setFillColorRGB(0.75, 0.1, 0.1)
        c.drawCentredString(W / 2, y, "RASCUNHO - sem numero do INPI" + ("" if assinado else " e sem assinatura digital"))
        c.setFillColorRGB(0, 0, 0)
    y -= 26
    linhas = [
        ("NSR", str(int(b["nsr"]))),
        ("Empregador", str(emp.get("razao") or "-")),
        ("CNPJ do empregador", _cnpj(emp.get("cnpj"))),
        ("Local da prestacao do servico", afd.local_posto(b.get("unidade") or emp.get("local") or "-", postos)),
        ("Empregado", str(colab.get("nome") or "-")),
        ("CPF do empregado", _cpf(colab.get("cpf"))),
        ("Data da marcacao", data),
        ("Horario da marcacao", hora),
        ("Registro no INPI do programa", str(inpi) if inpi else "(pendente)"),
    ]
    for k, v in linhas:
        c.setFont("Helvetica", 8)
        c.setFillColorRGB(0.35, 0.4, 0.5)
        c.drawString(30, y, k)
        c.setFont("Helvetica-Bold", 10)
        c.setFillColorRGB(0, 0, 0)
        partes = textwrap.wrap(v, 52) or ["-"]   # o texto do posto (ate 100 caracteres) pode ocupar 2 linhas
        for i, parte in enumerate(partes):
            c.drawString(30, y - 12 - 11 * i, parte)
        y -= 31 + 11 * (len(partes) - 1)
    c.setFont("Helvetica", 8)
    c.setFillColorRGB(0.35, 0.4, 0.5)
    c.drawString(30, y, "Hash SHA-256 da marcacao")
    c.setFont("Courier", 7)
    c.setFillColorRGB(0, 0, 0)
    c.drawString(30, y - 11, h[:32])
    c.drawString(30, y - 20, h[32:])
    c.showPage()
    c.save()
    return h


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--nsr", required=True, type=int)
    ap.add_argument("--inpi", default="")
    ap.add_argument("--saida", default=".")
    a = ap.parse_args()
    emp = {"cnpj": os.environ["EMP_CNPJ"], "razao": os.environ.get("EMP_RAZAO", ""), "local": os.environ.get("EMP_LOCAL", "")}
    sb = afd.Supa(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    bs = sb.select("ponto_batidas", "select=*&nsr=eq.%d" % a.nsr)
    if not bs:
        raise SystemExit("NSR %d nao encontrado." % a.nsr)
    b = bs[0]
    perfis = afd.carregar_perfis(sb, [b["colaborador_id"]])
    colab = perfis.get(b["colaborador_id"]) or {}
    if not colab.get("cpf"):
        raise SystemExit("colaborador sem CPF cadastrado — comprovante nao gerado.")
    os.makedirs(a.saida, exist_ok=True)
    nome = os.path.join(a.saida, "comprovante_NSR%09d%s.pdf" % (a.nsr, "" if a.inpi else "_RASCUNHO"))
    print("hash:", montar_pdf(nome, b, colab, emp, a.inpi, hash_marcacao(sb, b), afd.carregar_postos(sb)))
    print("gerado:", nome)


if __name__ == "__main__":
    main()
