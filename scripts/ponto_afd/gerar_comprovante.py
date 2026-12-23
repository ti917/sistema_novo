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

import colorsys, io, json, unicodedata, urllib.request

from reportlab.lib.pagesizes import A5
from reportlab.lib.utils import ImageReader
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


AZUL = (0.12, 0.23, 0.37)        # cor padrao quando nao ha logo (ou a logo nao tem uma cor utilizavel)
CINZA = (0.38, 0.43, 0.50)
LOGOS_FIXOS = {"SOUL": "Logos/logo soul.png", "VILLAC": "Logos/LOGO VILLAC SEM FUNDO (1) (2).png"}


def _norm(t):
    t = unicodedata.normalize("NFD", str(t or "")).encode("ascii", "ignore").decode()
    return " ".join(t.upper().split())


def carregar_empresas_unidades(sb):
    """{nome da unidade normalizado: empresa}. Somente leitura (unidades_oficiais)."""
    mapa = {}
    try:
        for u in sb.select("unidades_oficiais", "select=nome,empresa&ativo=eq.true"):
            if u.get("nome") and u.get("empresa"):
                mapa[_norm(u["nome"])] = str(u["empresa"])
    except (Exception, SystemExit) as ex:
        print("AVISO: nao consegui ler a empresa das unidades:", type(ex).__name__)
    return mapa


def _preparar_logo(dados):
    """Bytes de uma imagem -> dict(png, w, h, claro, cor) ou None. Corta a margem transparente, reduz e acha a cor."""
    try:
        from PIL import Image
        im = Image.open(io.BytesIO(dados))
        im.seek(0)                                   # GIF animado: primeiro quadro
        im = im.convert("RGBA")
        caixa = im.getchannel("A").point(lambda v: 255 if v > 16 else 0).getbbox()
        if caixa:
            im = im.crop(caixa)
        if im.width < 4 or im.height < 4:
            return None
        if im.width > 700:
            im = im.resize((700, max(1, int(im.height * 700 / im.width))), Image.LANCZOS)
        mini = im.resize((48, max(1, int(48 * im.height / im.width))))
        lum, n, baldes = 0.0, 0, {}
        for r, g, b, a in mini.getdata():
            if a < 200:
                continue
            h, l, sat = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
            lum += l
            n += 1
            if sat > 0.3 and 0.12 < l < 0.5:
                k = int(h * 12)
                baldes.setdefault(k, []).append((r, g, b))
        cor = None
        if baldes:
            melhor = max(baldes.values(), key=len)
            if len(melhor) >= 8:
                cor = tuple(sum(c[i] for c in melhor) / len(melhor) / 255 for i in range(3))
        saida = io.BytesIO()
        im.save(saida, "PNG")
        return {"png": saida.getvalue(), "w": im.width, "h": im.height, "claro": bool(n) and lum / n > 0.82, "cor": cor}
    except Exception as ex:
        print("AVISO: logo ignorada (imagem ilegivel):", type(ex).__name__)
        return None


class Logos:
    """Logo de cada empresa: a cadastrada pelo Super Admin (config_sistema.empresas_logos), senao Villac/Soul fixas.
    Tudo e opcional: se nao conseguir baixar, o comprovante sai sem logo (so com o nome da empresa)."""

    def __init__(self, sb):
        self.base = sb.url + "/storage/v1/object/public/documentos/"
        self.cache = {}
        self.custom = {}
        try:
            for r in sb.select("config_sistema", "select=valor&chave=eq.empresas_logos"):
                self.custom = {_norm(k): v for k, v in (json.loads(r["valor"]) or {}).items() if v}
        except (Exception, SystemExit) as ex:
            print("AVISO: nao consegui ler as logos das empresas:", type(ex).__name__)

    def url(self, empresa):
        e = _norm(empresa)
        if e in self.custom:
            return self.custom[e]
        chave = "VILLAC" if "VILLAC" in e else "SOUL"
        return self.base + urllib.parse.quote(LOGOS_FIXOS[chave])

    def para(self, empresa):
        u = self.url(empresa)
        if u not in self.cache:
            try:
                if not u.startswith("https://"):
                    raise ValueError("url")
                with urllib.request.urlopen(u, timeout=20) as r:
                    self.cache[u] = _preparar_logo(r.read(3 * 1024 * 1024))
            except Exception as ex:
                print("AVISO: nao consegui baixar a logo:", type(ex).__name__)
                self.cache[u] = None
        return self.cache[u]


def _secao(c, W, y, titulo, cor):
    c.setFont("Helvetica-Bold", 7.5)
    c.setFillColorRGB(*cor)
    c.drawString(30, y, titulo)
    c.setStrokeColorRGB(0.86, 0.89, 0.93)
    c.setLineWidth(0.8)
    c.line(30 + c.stringWidth(titulo, "Helvetica-Bold", 7.5) + 8, y + 2.6, W - 30, y + 2.6)
    return y - 17


def _campo(c, y, rotulo, valor, tam=10.5, larg=56, x=30, bold=True):
    c.setFont("Helvetica", 7.5)
    c.setFillColorRGB(*CINZA)
    c.drawString(x, y, rotulo)
    c.setFont("Helvetica-Bold" if bold else "Helvetica", tam)
    c.setFillColorRGB(0.07, 0.09, 0.13)
    partes = textwrap.wrap(str(valor), larg) or ["-"]   # o texto do posto (ate 100 caracteres) pode ocupar 2 linhas
    for i, parte in enumerate(partes):
        c.drawString(x, y - 12.5 - 11.5 * i, parte)
    return y - 31 - 11.5 * (len(partes) - 1)


def montar_pdf(caminho, b, colab, emp, inpi="", h="", postos=None, assinado=False, logo=None, empresa_nome=""):
    """b: linha de ponto_batidas; colab: dict(nome, cpf); emp: dict(cnpj, razao, local).
    logo: dict de _preparar_logo (opcional); empresa_nome: empresa da unidade (so para o texto sem logo)."""
    data, hora = _quando(b["data_hora"])
    rascunho = not inpi
    cor = (logo or {}).get("cor") or AZUL
    c = canvas.Canvas(caminho, pagesize=A5)
    c.setTitle("Comprovante de Registro de Ponto - NSR %d" % int(b["nsr"]))
    c.setAuthor(str(emp.get("razao") or "")[:100])
    W, H = A5

    # faixa de cor no topo
    c.setFillColorRGB(*cor)
    c.rect(0, H - 9, W, 9, stroke=0, fill=1)

    # logo (ou o nome da empresa, se nao houver logo)
    y_topo = H - 32
    caixa_w, caixa_h = 190, 54
    if logo:
        esc = min(caixa_w / logo["w"], caixa_h / logo["h"])
        lw, lh = logo["w"] * esc, logo["h"] * esc
        lx, ly = (W - lw) / 2, y_topo - caixa_h + (caixa_h - lh) / 2
        if logo["claro"]:   # logo clara: apoia numa placa escura para nao sumir no papel branco
            c.setFillColorRGB(*AZUL)
            c.roundRect(lx - 14, ly - 8, lw + 28, lh + 16, 6, stroke=0, fill=1)
        c.drawImage(ImageReader(io.BytesIO(logo["png"])), lx, ly, lw, lh, mask="auto")
    else:
        c.setFont("Helvetica-Bold", 13)
        c.setFillColorRGB(*cor)
        c.drawCentredString(W / 2, y_topo - 30, (empresa_nome or str(emp.get("razao") or "")).upper()[:46])

    y = y_topo - caixa_h - 22
    c.setFont("Helvetica-Bold", 13.5)
    c.setFillColorRGB(0.07, 0.09, 0.13)
    c.drawCentredString(W / 2, y, "Comprovante de Registro de Ponto do Trabalhador")
    y -= 12
    c.setFont("Helvetica", 7.5)
    c.setFillColorRGB(*CINZA)
    c.drawCentredString(W / 2, y, "Portaria MTP nº 671/2021, art. 79")
    y -= 8
    if rascunho:
        txt = "RASCUNHO - sem número do INPI" + ("" if assinado else " e sem assinatura digital")
        c.setFont("Helvetica-Bold", 7.5)
        tw = c.stringWidth(txt, "Helvetica-Bold", 7.5)
        c.setFillColorRGB(1, 0.94, 0.94)
        c.setStrokeColorRGB(0.8, 0.2, 0.2)
        c.setLineWidth(0.7)
        c.roundRect((W - tw) / 2 - 9, y - 17, tw + 18, 14, 7, stroke=1, fill=1)
        c.setFillColorRGB(0.72, 0.1, 0.1)
        c.drawCentredString(W / 2, y - 12.5, txt)
        y -= 22
    y -= 10

    # destaque: NSR, data e hora
    alt = 52
    c.setFillColorRGB(0.955, 0.965, 0.98)
    c.setStrokeColorRGB(0.85, 0.88, 0.93)
    c.setLineWidth(0.8)
    c.roundRect(30, y - alt, W - 60, alt, 7, stroke=1, fill=1)
    larg = (W - 60) / 3.0
    blocos = [("NSR", str(int(b["nsr"])), 19), ("DATA DA MARCAÇÃO", data, 12.5), ("HORÁRIO DA MARCAÇÃO", hora.replace(" (UTC-03:00)", ""), 12.5)]
    for k, (rot, val, tam) in enumerate(blocos):
        cx = 30 + larg * k + larg / 2
        c.setFont("Helvetica", 6.8)
        c.setFillColorRGB(*CINZA)
        c.drawCentredString(cx, y - 16, rot)
        c.setFont("Helvetica-Bold", tam)
        c.setFillColorRGB(*cor)
        c.drawCentredString(cx, y - 37, val)
        if k:
            c.setStrokeColorRGB(0.85, 0.88, 0.93)
            c.line(30 + larg * k, y - 9, 30 + larg * k, y - alt + 9)
    c.setFont("Helvetica", 6.3)
    c.setFillColorRGB(*CINZA)
    c.drawCentredString(30 + larg * 2.5, y - 46, "fuso UTC-03:00")
    y -= alt + 18

    y = _secao(c, W, y, "EMPREGADOR", cor)
    y = _campo(c, y, "Nome do empregador", emp.get("razao") or "-")
    y = _campo(c, y, "CNPJ", _cnpj(emp.get("cnpj")))
    y = _campo(c, y, "Local da prestação do serviço", afd.local_posto(b.get("unidade") or emp.get("local") or "-", postos), tam=9.5, larg=62)
    y -= 2
    y = _secao(c, W, y, "EMPREGADO", cor)
    y = _campo(c, y, "Nome do empregado", colab.get("nome") or "-")
    y = _campo(c, y, "CPF", _cpf(colab.get("cpf")))
    y -= 2
    y = _secao(c, W, y, "REGISTRO", cor)
    y = _campo(c, y, "Registro no INPI do programa", str(inpi) if inpi else "(pendente)")

    # hash
    c.setFont("Helvetica", 7.5)
    c.setFillColorRGB(*CINZA)
    c.drawString(30, y, "Hash SHA-256 da marcação")
    c.setFillColorRGB(0.955, 0.965, 0.98)
    c.setStrokeColorRGB(0.85, 0.88, 0.93)
    c.roundRect(30, y - 36, W - 60, 29, 5, stroke=1, fill=1)
    c.setFont("Courier-Bold", 7.6)
    c.setFillColorRGB(0.07, 0.09, 0.13)
    c.drawString(38, y - 19, h[:32])
    c.drawString(38, y - 30, h[32:])

    # rodape
    c.setFont("Helvetica", 6.3)
    c.setFillColorRGB(*CINZA)
    rod = "Comprovante gerado eletronicamente. O hash acima é o mesmo do registro desta marcação no AFD."
    if assinado:
        rod += " Assinado digitalmente (ICP-Brasil)."
    for i, parte in enumerate(textwrap.wrap(rod, 105)):
        c.drawCentredString(W / 2, 30 - 8 * i, parte)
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
