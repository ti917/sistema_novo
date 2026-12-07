#!/usr/bin/env python3
"""Copia (NUNCA apaga) as fotos de crachá do bucket público `documentos` para o bucket privado
`fotos-crachas` e grava o caminho na coluna fotos_cracha.caminho_privado.

- Não mexe em url_foto nem no bucket antigo. Só LÊ de lá.
- Simulação por padrão (DRY_RUN=1). O repositório é público: o log mostra só contagens.
Variáveis: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, DRY_RUN (1/0).
"""
import os, sys, re, json, urllib.parse, urllib.request, urllib.error

URL = os.environ["SUPABASE_URL"].rstrip("/")
KEY = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
DRY = os.environ.get("DRY_RUN", "1") != "0"
BUCKET_ORIG, BUCKET_NOVO = "documentos", "fotos-crachas"
PREFIXO = "/storage/v1/object/public/%s/" % BUCKET_ORIG
H = {"apikey": KEY, "Authorization": "Bearer " + KEY}


def req(metodo, caminho, corpo=None, extra=None, binario=False):
    h = dict(H)
    if extra:
        h.update(extra)
    r = urllib.request.Request(URL + caminho, data=corpo, headers=h, method=metodo)
    with urllib.request.urlopen(r, timeout=45) as resp:
        dados = resp.read()
        return dados if binario else (json.loads(dados) if dados else None)


def caminho_da_url(u):
    if not u or PREFIXO not in u:
        return None
    return urllib.parse.unquote(u.split(PREFIXO, 1)[1].split("?", 1)[0])


def main():
    # Pega todas as fotos e copia as que ainda não têm cópia OU cuja foto foi trocada depois
    # (caminho_privado diferente do caminho atual da url_foto).
    todas = req("GET", "/rest/v1/fotos_cracha?select=id,url_foto,caminho_privado&url_foto=not.is.null&limit=10000")
    linhas = [l for l in todas if caminho_da_url(l.get("url_foto")) != l.get("caminho_privado") or not l.get("caminho_privado")]
    total = len(linhas)
    copiadas = ja_existia = sem_caminho = erros = 0
    for i, l in enumerate(linhas, 1):
        if i % 25 == 0:
            print("progresso: %d/%d (copiadas %d, erros %d)" % (i, total, copiadas, erros), flush=True)
        cam = caminho_da_url(l.get("url_foto"))
        if not cam:
            sem_caminho += 1  # URL de outro lugar/formato: não mexe
            continue
        if DRY:
            copiadas += 1
            continue
        try:
            enc = urllib.parse.quote(cam)
            conteudo = req("GET", "/storage/v1/object/%s/%s" % (BUCKET_ORIG, enc), binario=True)
            try:
                req("POST", "/storage/v1/object/%s/%s" % (BUCKET_NOVO, enc), corpo=conteudo,
                    extra={"Content-Type": "image/jpeg", "x-upsert": "false"}, binario=True)
            except urllib.error.HTTPError as e:
                if e.code not in (400, 409):  # já existe = ok
                    raise
                ja_existia += 1
            req("PATCH", "/rest/v1/fotos_cracha?id=eq.%s" % urllib.parse.quote(str(l["id"])),
                corpo=json.dumps({"caminho_privado": cam}).encode(),
                extra={"Content-Type": "application/json", "Prefer": "return=minimal"}, binario=True)
            copiadas += 1
        except Exception as e:  # sem nome/telefone no log
            erros += 1
            print("erro numa foto:", type(e).__name__, getattr(e, "code", ""))
    print("DRY_RUN=%s | registros sem cópia: %d | %s: %d | já existia no bucket novo: %d | URL fora do padrão (ignorada): %d | erros: %d"
          % (DRY, total, "copiaria" if DRY else "copiadas", copiadas, ja_existia, sem_caminho, erros))
    sys.exit(1 if erros else 0)


main()
