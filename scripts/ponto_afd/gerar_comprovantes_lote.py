#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Comprovante de Registro de Ponto do Trabalhador (Portaria MTP 671/2021, arts. 79, 80 e 88) em LOTE.

Roda no GitHub Actions a cada 15 minutos: acha as batidas que ainda nao tem comprovante, monta o PDF
(reaproveitando gerar_comprovante.montar_pdf), assina com o e-CNPJ da Soul (PAdES, ICP-Brasil), guarda no
bucket PRIVADO `ponto-fiscal` (pasta comprovantes/) e registra em `ponto_comprovantes`. O app baixa o PDF pronto.

HASH: recalculado do zero a cada rodada com a MESMA funcao do AFD (gerar_afd.hash_cadeia), entao o codigo do
comprovante e sempre igual ao do tipo 7 do AFD. So entram batidas com mais de 2 minutos de criadas, para uma
batida que demore a gravar nao mudar o hash das seguintes depois de assinadas.

Este arquivo so tem CODIGO: nenhum dado pessoal vai pro repositorio (publico) nem pro log. Os dados so sao
lidos do Supabase (leitura) e o resultado vai pro bucket privado. Nunca apaga nem altera batida.

Variaveis: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, SEFAZ_CERT_PFX_BASE64, SEFAZ_CERT_SENHA, EMP_CNPJ,
EMP_RAZAO, PONTO_INPI (opcional; vazio = PDF marcado como informativo, sem numero do INPI).
"""
import argparse, base64, datetime as dt, io, os, subprocess, sys, tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gerar_afd as afd
import gerar_comprovante as comp

IDADE_MIN = dt.timedelta(minutes=2)


def preparar_assinador(pfx_b64, senha, pasta):
    """Extrai chave/certificado do .pfx (mesmo caminho do AFD: openssl -legacy) e devolve o SimpleSigner do pyHanko."""
    from pyhanko.sign import signers
    pfx, sen, key, crt, cadeia = (os.path.join(pasta, n) for n in ("c.pfx", "s.txt", "k.pem", "c.pem", "ca.pem"))
    with open(pfx, "wb") as f:
        f.write(base64.b64decode(pfx_b64))
    with open(sen, "w") as f:
        f.write(senha)
    os.chmod(sen, 0o600)

    def run(cmd):
        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    base = ["openssl", "pkcs12", "-in", pfx, "-legacy", "-passin", "file:" + sen]
    run(base + ["-nocerts", "-nodes", "-out", key])
    run(base + ["-clcerts", "-nokeys", "-out", crt])
    tem_cadeia = subprocess.run(base + ["-cacerts", "-nokeys", "-out", cadeia], stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL).returncode == 0 and os.path.getsize(cadeia) > 0
    return signers.SimpleSigner.load(key, crt, ca_chain_files=[cadeia] if tem_cadeia else None)


def assinar_pades(pdf_bytes, assinador):
    from pyhanko.pdf_utils.incremental_writer import IncrementalPdfFileWriter
    from pyhanko.sign import signers
    w = IncrementalPdfFileWriter(io.BytesIO(pdf_bytes))
    meta = signers.PdfSignatureMetadata(field_name="Assinatura", md_algorithm="sha256", reason="Comprovante de Registro de Ponto do Trabalhador")
    saida = signers.sign_pdf(w, meta, signer=assinador)
    return saida.getvalue()


def processar(sb, emp, inpi, assinador, limite, simular, agora=None):
    agora = agora or dt.datetime.now(dt.timezone.utc)
    batidas = sb.select("ponto_batidas", "select=nsr,data_hora,criado_em,origem,alerta,colaborador_id,unidade&order=nsr.asc")
    if not batidas:
        return 0, 0
    perfis = afd.carregar_perfis(sb, [b["colaborador_id"] for b in batidas])
    hashes = afd.hash_cadeia(batidas, perfis)
    feitos = {int(x["nsr"]) for x in sb.select("ponto_comprovantes", "select=nsr")}
    postos = afd.carregar_postos(sb)
    emp_un = comp.carregar_empresas_unidades(sb)   # unidade -> empresa (para escolher a logo)
    logos = comp.Logos(sb)
    novos = [b for b in batidas if int(b["nsr"]) not in feitos
             and afd.parse_ts(b["criado_em"]).astimezone(dt.timezone.utc) <= agora - IDADE_MIN]
    gerados = 0
    for b in novos[:limite]:
        nsr = int(b["nsr"])
        colab = perfis.get(b["colaborador_id"]) or {}
        with tempfile.TemporaryDirectory() as t:
            caminho = os.path.join(t, "c.pdf")
            empresa_un = emp_un.get(comp._norm(b.get("unidade"))) or ""
            comp.montar_pdf(caminho, b, colab, emp, inpi, hashes[nsr], postos, assinado=assinador is not None,
                            logo=logos.para(empresa_un), empresa_nome=empresa_un)
            dados = open(caminho, "rb").read()
        assinado = False
        if assinador is not None:
            dados = assinar_pades(dados, assinador)
            assinado = True
        # Producao (base nova, NSR a partir de 1 — sql_extra/ponto_producao_base_nova.sql) fica em comprovantes/prod/:
        # os PDFs de teste (NSR antigos, mesma numeracao) continuam em comprovantes/ e nao sao sobrescritos.
        arq = "comprovantes/prod/NSR%09d.pdf" % nsr
        if not simular:
            sb.upload(arq, dados, "application/pdf")
            sb.insert("ponto_comprovantes", [{"nsr": nsr, "colaborador_id": b["colaborador_id"], "hash": hashes[nsr],
                                              "arquivo": arq, "assinado": assinado, "inpi": inpi or None}])
        gerados += 1
    return gerados, len(novos) - gerados


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--limite", type=int, default=200, help="maximo de comprovantes por rodada")
    ap.add_argument("--simular", action="store_true", help="nao envia nada nem grava (so conta)")
    a = ap.parse_args()
    emp = {"cnpj": os.environ["EMP_CNPJ"], "razao": os.environ.get("EMP_RAZAO", ""), "local": os.environ.get("EMP_LOCAL", "")}
    inpi = os.environ.get("PONTO_INPI", "").strip()
    sb = afd.Supa(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    with tempfile.TemporaryDirectory() as pasta:
        pfx, senha = os.environ.get("SEFAZ_CERT_PFX_BASE64", ""), os.environ.get("SEFAZ_CERT_SENHA", "")
        assinador = preparar_assinador(pfx, senha, pasta) if pfx and senha else None
        if assinador is None:
            print("AVISO: certificado nao informado; PDFs gerados SEM assinatura digital.")
        g, f = processar(sb, emp, inpi, assinador, a.limite, a.simular)
    print("comprovantes gerados: %d; ainda na fila: %d%s" % (g, f, " (simulacao)" if a.simular else ""))


if __name__ == "__main__":
    main()
