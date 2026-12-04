import { serve } from "https://deno.land/std@0.168.0/http/server.ts";

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

// =========================================================================
// gemini-ocr-laudo (04/12/2026)
// Lê um LAUDO TÉCNICO (PCMSO, LTCAT, PGR, Laudo de Insalubridade ou Laudo de Periculosidade — PDF com texto,
// PDF escaneado ou foto) e devolve uma SUGESTÃO: tipo, unidade e vigência.
// Esta function NÃO grava nada no banco — só lê e responde. Quem decide é o RH,
// na tela Laudos Técnicos (index.html), que mostra o que a Clara leu pra conferir.
//
// Mesma estratégia da gemini-ocr-contrato: 2 modelos x 1 tentativa x 60s por tentativa,
// QUALQUER falha (HTTP ou timeout) avança pro próximo modelo. Mesma chave: GEMINI_API_KEY.
// =========================================================================
const TIMEOUT_POR_TENTATIVA_MS = 60000;
const MODELO_PRINCIPAL = "gemini-2.5-flash";
const MODELO_RESERVA = "gemini-3.1-flash-lite";
const MODELOS_PARA_TENTAR = [MODELO_PRINCIPAL, MODELO_RESERVA];
const TAMANHO_MAX_BASE64 = 14 * 1024 * 1024; // ~10 MB de arquivo
const TIPOS_VALIDOS = ["PCMSO", "LTCAT", "PGR", "INSALUBRIDADE", "PERICULOSIDADE"];

function resp(corpo: unknown, status = 200) {
  return new Response(JSON.stringify(corpo), { status, headers: { ...corsHeaders, 'Content-Type': 'application/json' } });
}

async function tentarModelo(modelo: string, chave: string, payload: unknown): Promise<{ ok: boolean; texto?: string; erro?: string }> {
  const controller = new AbortController();
  const idTimeout = setTimeout(() => controller.abort(), TIMEOUT_POR_TENTATIVA_MS);
  try {
    const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${modelo}:generateContent?key=${chave}`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload),
      signal: controller.signal,
    });
    if (!r.ok) return { ok: false, erro: `HTTP ${r.status} (${modelo})` };
    const j = await r.json();
    const partes = j?.candidates?.[0]?.content?.parts || [];
    const texto = partes.map((p: { text?: string }) => p.text || "").join("").trim();
    if (!texto) return { ok: false, erro: `resposta vazia (${modelo})` };
    return { ok: true, texto };
  } catch (e) {
    return { ok: false, erro: (e as Error).name === "AbortError" ? `tempo esgotado (${modelo})` : `falha (${modelo})` };
  } finally {
    clearTimeout(idTimeout);
  }
}

function dataIso(v: unknown): string | null {
  const s = String(v ?? "").trim();
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
  if (!m) return null;
  const y = +m[1], mo = +m[2], d = +m[3];
  if (y < 1990 || y > 2100 || mo < 1 || mo > 12 || d < 1 || d > 31) return null;
  const dt = new Date(Date.UTC(y, mo - 1, d));
  if (dt.getUTCMonth() !== mo - 1) return null;
  return s;
}

function limpaTexto(v: unknown, max: number): string | null {
  const s = String(v ?? "").replace(/\s+/g, " ").trim();
  return s ? s.slice(0, max) : null;
}

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  try {
    const chave = Deno.env.get("GEMINI_API_KEY");
    if (!chave) return resp({ erro: "Chave da IA não configurada no servidor." });

    const body = await req.json().catch(() => null);
    const arquivos = Array.isArray(body?.arquivos) ? body.arquivos : [];
    if (!arquivos.length) return resp({ erro: "Nenhum arquivo enviado." }, 400);
    let total = 0;
    for (const a of arquivos) {
      if (!a?.base64Puro || !["application/pdf", "image/jpeg", "image/png"].includes(a?.mimeType)) {
        return resp({ erro: "A Clara lê PDF, JPG ou PNG." }, 400);
      }
      total += String(a.base64Puro).length;
    }
    if (total > TAMANHO_MAX_BASE64) return resp({ erro: "Arquivo grande demais para a Clara ler (limite ~10 MB)." }, 400);

    const unidades: string[] = Array.isArray(body?.contexto?.unidades_cadastradas)
      ? body.contexto.unidades_cadastradas.map((u: unknown) => String(u)).slice(0, 300) : [];

    const hoje = new Date().toISOString().slice(0, 10);
    const instrucao = `Você é a Clara, assistente de RH. Leia o documento anexado: é um LAUDO TÉCNICO de saúde e segurança do trabalho do Brasil (PCMSO, LTCAT, PGR, Laudo de Insalubridade ou Laudo de Periculosidade). Responda SOMENTE com um JSON válido, sem texto fora dele.

Hoje é ${hoje}.

Campos do JSON:
{
  "tipo_documento": "PCMSO" | "LTCAT" | "PGR" | "INSALUBRIDADE" | "PERICULOSIDADE" | null,
  "unidade_nome_no_documento": texto com o estabelecimento / local de trabalho / unidade que o laudo cobre (ex.: nome do hospital e cidade), ou null,
  "unidade_sugerida": o nome EXATO de uma unidade da lista abaixo que corresponde a esse local, ou null se nenhuma bater com segurança,
  "data_elaboracao": "AAAA-MM-DD" da elaboração/emissão/data do laudo, ou null,
  "vigencia_inicio": "AAAA-MM-DD" do início da vigência, ou null,
  "vigencia_fim": "AAAA-MM-DD" do fim da vigência, ou null,
  "prazo_valor": número inteiro do prazo de vigência, ou null,
  "prazo_unidade": "meses" | "dias" | null,
  "responsavel_tecnico": nome do profissional/empresa responsável, ou null,
  "resumo": uma frase curta dizendo o que é o documento,
  "alertas": [lista de avisos curtos para o RH conferir; vazia se não houver]
}

Regras IMPORTANTES:
- NUNCA invente. Se a informação não está escrita no documento, use null.
- Datas sempre em AAAA-MM-DD (o documento usa DD/MM/AAAA).
- Nos laudos da empresa normalmente NÃO vem escrita a data de fim: vem o início e um prazo (ex.: "vigência de 12 meses a partir de 05/03/2026" ou "validade de 2 anos"). Nesse caso preencha vigencia_inicio e prazo_valor/prazo_unidade (converta anos para meses: 2 anos = 24 meses) e deixe vigencia_fim null. Só preencha vigencia_fim quando o documento escrever a data final.
- Se o documento traz só a data de elaboração e NENHUMA vigência/prazo, preencha data_elaboracao, deixe vigencia_* e prazo null e inclua o alerta "O laudo não informa a vigência".
- tipo_documento: PCMSO = Programa de Controle Médico de Saúde Ocupacional; LTCAT = Laudo Técnico das Condições Ambientais do Trabalho; PGR = Programa de Gerenciamento de Riscos (inclui o inventário de riscos); INSALUBRIDADE = laudo/perícia de insalubridade (adicional de insalubridade); PERICULOSIDADE = laudo/perícia de periculosidade (adicional de periculosidade). Se não der para saber, null.
- Se o documento tiver vários locais/unidades, use a principal e avise em "alertas".

Unidades cadastradas no sistema (para unidade_sugerida):
${unidades.length ? unidades.map((u) => "- " + u).join("\n") : "(lista não informada)"}`;

    const payload = {
      contents: [{
        role: "user",
        parts: [
          { text: instrucao },
          ...arquivos.map((a: { mimeType: string; base64Puro: string }) => ({ inline_data: { mime_type: a.mimeType, data: a.base64Puro } })),
        ],
      }],
      generationConfig: { temperature: 0, responseMimeType: "application/json" },
    };

    let texto = "";
    const erros: string[] = [];
    for (const modelo of MODELOS_PARA_TENTAR) {
      const r = await tentarModelo(modelo, chave, payload);
      if (r.ok && r.texto) { texto = r.texto; break; }
      erros.push(r.erro || modelo);
    }
    if (!texto) return resp({ erro: "A Clara não conseguiu ler agora. Tente de novo em instantes.", detalhe: erros });

    let j: Record<string, unknown> = {};
    try {
      j = JSON.parse(texto.replace(/^```json\s*/i, "").replace(/```\s*$/, ""));
    } catch {
      return resp({ erro: "A Clara devolveu uma resposta que não consegui entender. Tente de novo." });
    }

    const tipo = TIPOS_VALIDOS.includes(String(j.tipo_documento)) ? String(j.tipo_documento) : null;
    const unSug = unidades.includes(String(j.unidade_sugerida)) ? String(j.unidade_sugerida) : null;
    let pv = Number(j.prazo_valor);
    if (!Number.isFinite(pv) || pv < 1 || pv > 1200) pv = NaN;
    const pu = j.prazo_unidade === "meses" || j.prazo_unidade === "dias" ? String(j.prazo_unidade) : null;
    const alertas = Array.isArray(j.alertas) ? j.alertas.map((a) => limpaTexto(a, 200)).filter(Boolean).slice(0, 5) : [];

    return resp({
      tipo_documento: tipo,
      unidade_nome_no_documento: limpaTexto(j.unidade_nome_no_documento, 200),
      unidade_sugerida: unSug,
      data_elaboracao: dataIso(j.data_elaboracao),
      vigencia_inicio: dataIso(j.vigencia_inicio),
      vigencia_fim: dataIso(j.vigencia_fim),
      prazo_valor: Number.isFinite(pv) && pu ? Math.round(pv) : null,
      prazo_unidade: Number.isFinite(pv) && pu ? pu : null,
      responsavel_tecnico: limpaTexto(j.responsavel_tecnico, 160),
      resumo: limpaTexto(j.resumo, 240),
      alertas,
    });
  } catch (e) {
    return resp({ erro: "Erro ao ler o laudo: " + ((e as Error).message || "desconhecido") });
  }
});
