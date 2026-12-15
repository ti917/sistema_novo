/* ===== PATRIMONIOS no Financeiro (copia do modulo do RH, ligada as MESMAS tabelas) — 15/12/2026 =====
   Gerado a partir do index.html (bloco "QR CODE PATRIMONIO"). Todo usuario do Financeiro age como Admin aqui.
   Diferenca: no card de Solicitacao de Ajuste existe o botao "Abrir cotacao" (PF_cotarAjuste). */
(function(){
if (window.__patrimoniosFinCarregado) return; window.__patrimoniosFinCarregado = true;
window.__patriAdmin = function(){ return true; };
try { if (!Object.getOwnPropertyDescriptor(window, 'empresaSelecionadaFiltro')) Object.defineProperty(window, 'empresaSelecionadaFiltro', { configurable: true, get: function(){ try { return (typeof empresaFinanceiraSelecionada !== 'undefined' && empresaFinanceiraSelecionada) ? empresaFinanceiraSelecionada : 'Todas'; } catch(e){ return 'Todas'; } } }); } catch(e){}
window.subirDocumentos = window.subirDocumentos || async function(caminhoBase, arquivos){
    var urls = [];
    for (var i = 0; i < arquivos.length; i++){
        var arq = arquivos[i], limpo = (arq.name || 'foto.jpg').replace(/[^a-zA-Z0-9.]/g, '_');
        var caminho = caminhoBase + '/' + Date.now() + '_' + limpo;
        var up = await supabaseClient.storage.from('documentos').upload(caminho, arq);
        if (up.error) throw new Error('O arquivo "' + arq.name + '" foi rejeitado pelo servidor. Detalhe: ' + up.error.message);
        urls.push(supabaseClient.storage.from('documentos').getPublicUrl(caminho).data.publicUrl);
    }
    return urls;
};
window.inserirLogoNoQrCode = function(idContainer) {
    const container = document.getElementById(idContainer);
    if (!container) return;
    const canvas = container.querySelector('canvas');
    if (!canvas) return; // navegador sem suporte a canvas (raro) — QR normal continua funcionando, só sem a logo

    const ctx = canvas.getContext('2d');
    const logo = new Image();
    logo.crossOrigin = 'anonymous';
    logo.onload = function() {
        const tamanhoLogo = canvas.width * 0.22; // ~22% do QR — dentro da margem de correção de erro H
        const x = (canvas.width - tamanhoLogo) / 2;
        const y = (canvas.height - tamanhoLogo) / 2;
        const padding = tamanhoLogo * 0.14;
        const raio = 10;
        const rx = x - padding, ry = y - padding, rw = tamanhoLogo + padding * 2, rh = tamanhoLogo + padding * 2;

        // Fundo branco arredondado atrás da logo, pra não "sujar" os módulos do QR ao redor dela
        ctx.fillStyle = '#ffffff';
        ctx.beginPath();
        ctx.moveTo(rx + raio, ry);
        ctx.arcTo(rx + rw, ry, rx + rw, ry + rh, raio);
        ctx.arcTo(rx + rw, ry + rh, rx, ry + rh, raio);
        ctx.arcTo(rx, ry + rh, rx, ry, raio);
        ctx.arcTo(rx, ry, rx + rw, ry, raio);
        ctx.closePath();
        ctx.fill();

        // Converte a logo pra preto e branco (escala de cinza) antes de desenhar —
        // fica mais discreta em cima do QR e não precisa de cor nenhuma.
        const canvasCinza = document.createElement('canvas');
        canvasCinza.width = logo.naturalWidth || logo.width;
        canvasCinza.height = logo.naturalHeight || logo.height;
        const ctxCinza = canvasCinza.getContext('2d');
        ctxCinza.drawImage(logo, 0, 0, canvasCinza.width, canvasCinza.height);
        try {
            const imgData = ctxCinza.getImageData(0, 0, canvasCinza.width, canvasCinza.height);
            const px = imgData.data;
            for (let i = 0; i < px.length; i += 4) {
                const cinza = px[i] * 0.299 + px[i + 1] * 0.587 + px[i + 2] * 0.114;
                px[i] = px[i + 1] = px[i + 2] = cinza;
            }
            ctxCinza.putImageData(imgData, 0, 0);
        } catch (e) {
            console.error('Não foi possível converter a logo para preto e branco, usando colorida:', e);
        }

        ctx.drawImage(canvasCinza, x, y, tamanhoLogo, tamanhoLogo);

        // A lib qrcodejs, alguns instantes depois de desenhar no canvas, tira uma
        // "foto" dele e passa a exibir uma <img> por cima (escondendo o canvas) —
        // se a gente só mexer no canvas, a logo fica "invisível" porque quem
        // aparece na tela já é a <img> antiga. Por isso atualizamos a <img>
        // também, com o canvas JÁ com a logo desenhada.
        const imgVisivel = container.querySelector('img');
        if (imgVisivel) {
            imgVisivel.src = canvas.toDataURL('image/png');
        }
    };
    logo.onerror = function() {
        console.error('Não foi possível carregar a logo para sobrepor no QR Code.');
    };
    logo.src = 'https://kefvwdxebzgedugqeimz.supabase.co/storage/v1/object/public/documentos/Logos/logo%20soul.png';
};

// =========================================================================
// 🆕 QR CODE PATRIMÔNIO — cadastro de patrimônios/equipamentos com QR Code.
// Categorias com prefixo numérico fixo + código sequencial automático de 5
// dígitos por categoria (gerado atomicamente via RPC incrementar_sequencial_
// patrimonio, pra nunca repetir mesmo com dois cadastros ao mesmo tempo).
// O QR de cada item aponta pra página pública patrimonio.html?id=<uuid>,
// onde Encarregados e Gestores com colaborador vinculado (validados por CPF
// via RPC validar_acesso_ajuste_patrimonio) podem abrir uma "Solicitação de
// Ajuste" (observação + foto), que cai na aba "Solicitações de Ajustes" aqui.
// =========================================================================
window.URL_BASE_PATRIMONIO_PUBLICO = 'https://soulgestao.online/patrimonio.html';
window.categoriasPatrimonioEmMemoria = [];
window.itensPatrimonioEmMemoria = [];
window.subAbaAtivaAjustesPatrimonio = 'Pendente';

// --- Troca de sub-aba (Categorias / Itens / Ajustes) ---
window.trocarSubAbaPatrimonio = function(subaba) {
    document.querySelectorAll('.btn-aba-patrimonio').forEach(b => {
        const ativo = b.getAttribute('data-subaba') === subaba;
        b.style.background = ativo ? '#ff7043' : 'rgba(255,255,255,0.05)';
        b.style.color = ativo ? '#000' : '#fff';
        b.style.border = ativo ? 'none' : '1px solid var(--cor-borda)';
        b.classList.toggle('active', ativo);
    });
    document.querySelectorAll('.conteudo-aba-patrimonio').forEach(aba => aba.classList.add('hidden'));
    document.getElementById(subaba)?.classList.remove('hidden');

    if (subaba === 'aba-patrimonio-itens') window.carregarItensPatrimonio();
    if (subaba === 'aba-patrimonio-ajustes') window.carregarAjustesPatrimonio();
    if (subaba === 'aba-patrimonio-vistorias') {
        window.carregarVistoriasPatrimonio();
        // Entrou na aba de Vistorias — marca todas como "vistas" e zera o badge
        // delas (o badge de Ajustes continua ligado ao status Pendente/Resolvido).
        window.marcarVistoriasPatrimonioComoVistas();
    }
};

window.inicializarTelaPatrimonios = async function() {
    // 🆕 Gestor só cadastra/vê os ITENS da(s) unidade(s) dele — "Categorias" (taxonomia
    // central, definida pelo Admin), "Solicitações de Ajustes" e "Vistorias" (auditoria)
    // continuam exclusivas do Admin. Esconde as abas que ele não deve usar e já abre
    // direto na aba "Itens Cadastrados".
    const souGestorPatrimonio = false;
    ['aba-patrimonio-categorias', 'aba-patrimonio-ajustes', 'aba-patrimonio-vistorias'].forEach((subaba) => {
        const btnSubaba = document.querySelector(`.btn-aba-patrimonio[data-subaba="${subaba}"]`);
        if (btnSubaba) btnSubaba.classList.toggle('hidden', souGestorPatrimonio);
    });

    // Precisa rodar pra QUALQUER perfil: alimenta window.categoriasPatrimonioEmMemoria e o
    // <select> de categoria usado no modal de "Cadastrar Patrimônio" — mesmo o Gestor, que não
    // vê a aba "Categorias", precisa dessa lista pronta pra classificar o item que ele cadastrar.
    await window.carregarCategoriasPatrimonio();
    await window.popularFiltroUnidadePatrimonio();

    if (souGestorPatrimonio) {
        window.trocarSubAbaPatrimonio('aba-patrimonio-itens');
    } else {
        await window.atualizarBadgePatrimonios();
    }
};

// 🆕 Popula o filtro de Unidade da aba "Itens Cadastrados": pro Admin traz TODAS as
// unidades oficiais (mesma fonte/regras de empresa que o resto do sistema já usa); pro
// Gestor traz só as unidades que ele mesmo gerencia (usuarioAtual.unidade), já que os
// itens dele nunca saem dessa lista mesmo (ver window.carregarItensPatrimonio) — este
// filtro só ajuda a achar mais rápido quando o Gestor administra mais de uma unidade.
window.popularFiltroUnidadePatrimonio = async function() {
    const selUnidade = document.getElementById('patrimonio-itens-filtro-unidade');
    if (!selUnidade) return;
    const valorAtual = selUnidade.value;

    // window.buscarUnidadesOficiaisPatrimonio() já devolve só as unidades do Gestor quando
    // é ele quem está logado (ver a própria função) — aqui não precisa filtrar de novo.
    const unidades = await window.buscarUnidadesOficiaisPatrimonio();

    selUnidade.innerHTML = '<option value="">Todas as unidades</option>' + unidades.map(u => `<option value="${u}">${u}</option>`).join('');
    if (unidades.includes(valorAtual)) selUnidade.value = valorAtual;
};

// --- Controle de "visto/não visto" das Vistorias (não têm status Pendente
// como os Ajustes, então contamos como "novas" as vistorias registradas
// depois da última vez que alguém abriu essa aba nesse navegador). ---
window.CHAVE_ULTIMA_VISUALIZACAO_VISTORIAS = 'patrimonio_vistorias_ultima_visualizacao';
// 🔒 A "última visualização" agora fica no BANCO (perfis.patrimonio_vistorias_visto_em), por
// usuário — assim entrar de outro notebook/navegador não faz tudo voltar como "novo".
// O localStorage continua como reserva (e se a coluna ainda não existir, tudo segue como antes).
window.obterUltimaVisualizacaoVistoriasPatrimonio = function() {
    let local = '1970-01-01T00:00:00.000Z';
    try { local = localStorage.getItem(window.CHAVE_ULTIMA_VISUALIZACAO_VISTORIAS) || local; } catch (e) { /* sem localStorage */ }
    const banco = (typeof usuarioAtual !== 'undefined' && usuarioAtual && usuarioAtual.patrimonio_vistorias_visto_em) || null;
    const bancoISO = banco ? new Date(banco).toISOString() : null;
    return (bancoISO && bancoISO > local) ? bancoISO : local;
};
window.marcarVistoriasPatrimonioComoVistas = function() {
    const agoraISO = new Date().toISOString();
    try {
        localStorage.setItem(window.CHAVE_ULTIMA_VISUALIZACAO_VISTORIAS, agoraISO);
    } catch (e) { /* localStorage indisponível — só não zera o badge, sem quebrar nada */ }
    // Grava no banco, no perfil de quem viu (em segundo plano; se a coluna não existir, só ignora)
    if (typeof usuarioAtual !== 'undefined' && usuarioAtual && usuarioAtual.id) {
        usuarioAtual.patrimonio_vistorias_visto_em = agoraISO;
        supabaseClient.from('perfis').update({ patrimonio_vistorias_visto_em: agoraISO }).eq('id', usuarioAtual.id)
            .then(({ error }) => { if (error) console.warn('Não consegui salvar "vistorias vistas" no banco:', error.message); });
    }
    window.atualizarBadgePatrimonios();
};

// --- Badge de pendentes/novas (menu lateral + cada sub-aba) ---
window.atualizarBadgePatrimonios = async function() {
    try {
        const [{ count: countAjustes, error: erroAjustes }, { count: countVistorias, error: erroVistorias }] = await Promise.all([
            supabaseClient.from('patrimonio_solicitacoes_ajuste').select('id', { count: 'exact', head: true }).eq('status', 'Pendente'),
            supabaseClient.from('patrimonio_vistorias').select('id', { count: 'exact', head: true }).gt('criado_em', window.obterUltimaVisualizacaoVistoriasPatrimonio())
        ]);
        if (erroAjustes) throw erroAjustes;
        if (erroVistorias) throw erroVistorias;

        const nAjustes = countAjustes || 0;
        const nVistorias = countVistorias || 0;
        const nTotal = nAjustes + nVistorias;

        const aplicarBadge = (id, n) => {
            const el = document.getElementById(id);
            if (!el) return;
            el.textContent = n;
            el.classList.toggle('hidden', n === 0);
        };
        aplicarBadge('badge-patrimonios-ajustes', nTotal); // badge do menu lateral = soma dos dois
        aplicarBadge('badge-subaba-ajustes', nAjustes);
        aplicarBadge('badge-subaba-vistorias', nVistorias);
    } catch (e) {
        console.error('Erro ao atualizar badge de Patrimônios:', e);
    }
};

// =========================================================================
// CATEGORIAS
// =========================================================================
window.carregarCategoriasPatrimonio = async function() {
    const tbody = document.getElementById('lista-patrimonio-categorias');
    try {
        const { data: categorias, error } = await supabaseClient.from('patrimonio_categorias').select('*').order('prefixo');
        if (error) throw error;
        window.categoriasPatrimonioEmMemoria = categorias || [];

        // Popula o select de filtro da aba "Itens" também
        const selFiltro = document.getElementById('patrimonio-itens-filtro-categoria');
        if (selFiltro) {
            const valorAtual = selFiltro.value;
            selFiltro.innerHTML = '<option value="">Todas as categorias</option>' + window.categoriasPatrimonioEmMemoria.map(c => `<option value="${c.id}">${c.prefixo} — ${c.nome}</option>`).join('');
            selFiltro.value = valorAtual;
        }

        if (!window.categoriasPatrimonioEmMemoria.length) {
            tbody.innerHTML = '<tr><td colspan="5" style="text-align:center;">Nenhuma categoria cadastrada ainda. Clique em "Nova Categoria" para começar.</td></tr>';
            return;
        }

        // Conta quantos itens cada categoria já tem, pra mostrar na tabela
        const { data: contagens } = await supabaseClient.from('patrimonios').select('categoria_id');
        const mapaContagem = {};
        (contagens || []).forEach(p => { mapaContagem[p.categoria_id] = (mapaContagem[p.categoria_id] || 0) + 1; });

        tbody.innerHTML = window.categoriasPatrimonioEmMemoria.map(c => `
            <tr>
                <td><b>${c.prefixo}</b></td>
                <td>${c.nome}</td>
                <td>${c.prefixo}${String(c.proximo_sequencial).padStart(5, '0')}</td>
                <td>${mapaContagem[c.id] || 0}</td>
                <td>
                    <button class="btn-secondary" style="padding: 6px 12px; font-size: 0.8rem;" onclick="window.abrirModalCategoriaPatrimonio('${c.id}')"><i class="fa-solid fa-pen"></i></button>
                    ${window.__patriAdmin() ? ((mapaContagem[c.id] || 0) === 0
                        ? `<button class="btn-secondary" style="padding: 6px 12px; font-size: 0.8rem; color: var(--cor-perigo); border-color: var(--cor-perigo);" onclick="window.excluirCategoriaPatrimonio('${c.id}')"><i class="fa-solid fa-trash"></i></button>`
                        : `<button style="padding: 6px 12px; font-size: 0.8rem; " class="btn-secondary btn-excluir-bloqueado" data-aviso="Não é possível excluir: ${mapaContagem[c.id]} item(ns) usando esta categoria" onclick="mostrarAlerta('Não é possível excluir a categoria &quot;${String(c.nome).replace(/'/g, '').replace(/"/g, '')}&quot;: ${mapaContagem[c.id]} item(ns) cadastrado(s) usando ela. Exclua ou mude esses itens antes.', 'aviso')"><i class="fa-solid fa-trash"></i></button>`) : ''}
                </td>
            </tr>
        `).join('');
    } catch (e) {
        console.error('Erro ao carregar categorias de patrimônio:', e);
        tbody.innerHTML = '<tr><td colspan="5" style="text-align:center; color: var(--cor-perigo);">Erro ao carregar. A tabela "patrimonio_categorias" existe no banco? (rode o patrimonio.sql)</td></tr>';
    }
};

// Sugere prefixos livres: o menor número ainda não usado e o seguinte ao maior já usado
window.sugestaoPrefixosPatrimonio = function() {
    const usados = new Set((window.categoriasPatrimonioEmMemoria || []).map(c => parseInt(c.prefixo, 10)).filter(n => !isNaN(n)));
    let menor = 1; while (usados.has(menor)) menor++;
    const proximo = (usados.size ? Math.max(...usados) : 0) + 1;
    const chip = (n, rotulo) => `<button type="button" class="btn-secondary" style="padding:3px 10px; font-size:0.8rem; margin-right:6px;" onclick="document.getElementById('input-categoria-patrimonio-prefixo').value='${n}'">${rotulo}: <b>${n}</b></button>`;
    return 'Livres: ' + chip(menor, 'menor livre') + (proximo !== menor ? chip(proximo, 'depois do maior') : '');
};

window.abrirModalCategoriaPatrimonio = function(idCategoria = null) {
    const categoria = idCategoria ? window.categoriasPatrimonioEmMemoria.find(c => c.id === idCategoria) : null;
    document.getElementById('modal-categoria-patrimonio')?.remove();
    const modalHtml = `
    <div id="modal-categoria-patrimonio" class="modal-arquivo-overlay" style="z-index: 100005; display: flex; justify-content: center; align-items: center; padding: 20px;">
        <div class="glass-card" style="width: 100%; max-width: 420px; border: 1px solid #ff7043; position: relative;">
            <button onclick="document.getElementById('modal-categoria-patrimonio').remove()" style="position: absolute; top: 15px; right: 15px; background: none; border: none; color: #fff; cursor: pointer; font-size: 1.2rem;"><i class="fa-solid fa-xmark"></i></button>
            <h3 style="color: #ff7043; margin-bottom: 20px;"><i class="fa-solid fa-tags"></i> ${categoria ? 'Editar' : 'Nova'} Categoria</h3>
            <div class="form-group" style="margin-bottom: 15px;">
                <label>Nome da Categoria <span style="color: var(--cor-perigo);">*</span></label>
                <input type="text" id="input-categoria-patrimonio-nome" placeholder="Ex: Equipamento de Limpeza" value="${categoria ? categoria.nome.replace(/"/g, '&quot;') : ''}">
            </div>
            <div class="form-group" style="margin-bottom: 20px;">
                <label>Prefixo Numérico <span style="color: var(--cor-perigo);">*</span></label>
                <input type="text" id="input-categoria-patrimonio-prefixo" placeholder="Ex: 102" maxlength="10" value="${categoria ? categoria.prefixo : ''}" ${categoria && categoria.proximo_sequencial > 1 ? 'disabled title="Não é possível trocar o prefixo depois que já existem itens usando ele."' : ''}>
                ${categoria ? '' : `<div id="cat-pat-sugestao" style="margin-top:6px; font-size:0.85rem;">${window.sugestaoPrefixosPatrimonio()}</div>`}
                <small style="color: var(--cor-texto-secundario);">Cada item dessa categoria vai receber o código <b>${categoria ? categoria.prefixo : 'PREFIXO'}</b> + um número sequencial de 5 dígitos (ex: <b>${categoria ? categoria.prefixo : '102'}00001</b>).</small>
            </div>
            <button class="btn-primary" style="width: 100%; justify-content: center; background: #ff7043; color: #000; border: none; font-weight: bold; height: 48px;" onclick="window.salvarCategoriaPatrimonio(${categoria ? `'${categoria.id}'` : 'null'})"><i class="fa-solid fa-check"></i> Salvar</button>
        </div>
    </div>`;
    document.body.insertAdjacentHTML('beforeend', modalHtml);
};

window.salvarCategoriaPatrimonio = async function(idCategoria) {
    const nome = document.getElementById('input-categoria-patrimonio-nome').value.trim();
    const prefixo = document.getElementById('input-categoria-patrimonio-prefixo').value.trim();
    if (!nome || !prefixo) { mostrarAlerta('Preencha o nome e o prefixo da categoria.', 'aviso'); return; }
    if (!/^[0-9]+$/.test(prefixo)) { mostrarAlerta('O prefixo deve conter apenas números.', 'aviso'); return; }

    try {
        if (idCategoria) {
            // O prefixo só pode mudar enquanto nenhum item usa a categoria (mesma regra do campo desabilitado).
            const atual = (window.categoriasPatrimonioEmMemoria || []).find(c => c.id === idCategoria);
            const podeTrocarPrefixo = atual && !(atual.proximo_sequencial > 1);
            const dadosUpd = { nome };
            if (podeTrocarPrefixo && String(atual.prefixo) !== prefixo) {
                const dona = (window.categoriasPatrimonioEmMemoria || []).find(c => c.id !== idCategoria && String(c.prefixo) === prefixo);
                if (dona) throw new Error(`O prefixo "${prefixo}" já é usado pela categoria "${dona.nome}". Escolha outro.`);
                dadosUpd.prefixo = prefixo;
            }
            const { error } = await supabaseClient.from('patrimonio_categorias').update(dadosUpd).eq('id', idCategoria);
            if (error) {
                if (error.code === '23505') throw new Error(`O prefixo "${prefixo}" já está em uso por outra categoria.`);
                throw error;
            }
        } else {
            const { error } = await supabaseClient.from('patrimonio_categorias').insert({ nome, prefixo, criado_por: usuarioAtual?.nome || '-' });
            if (error) {
                if (error.code === '23505') {
                    const dona = (window.categoriasPatrimonioEmMemoria || []).find(c => String(c.prefixo) === prefixo);
                    throw new Error(`O prefixo "${prefixo}" já é usado pela categoria ${dona ? '"' + dona.nome + '"' : 'existente'}. Escolha outro (veja as sugestões abaixo do campo).`);
                }
                throw error;
            }
        }
        document.getElementById('modal-categoria-patrimonio')?.remove();
        mostrarAlerta('Categoria salva com sucesso!', 'sucesso');
        window.carregarCategoriasPatrimonio();
    } catch (e) {
        console.error('Erro ao salvar categoria de patrimônio:', e);
        mostrarAlerta('Erro ao salvar: ' + (e.message || e), 'erro');
    }
};

window.excluirCategoriaPatrimonio = async function(idCategoria) {
    if (!window.__patriAdmin()) { mostrarAlerta('Apenas o Administrador pode excluir categoria.', 'erro'); return; }
    const confirmado = await mostrarConfirmacao('Excluir esta categoria? Só é possível excluir categorias sem nenhum item cadastrado.', 'Excluir Categoria');
    if (!confirmado) return;
    try {
        const { error } = await supabaseClient.from('patrimonio_categorias').delete().eq('id', idCategoria);
        if (error) throw error;
        mostrarAlerta('Categoria excluída.', 'sucesso');
        window.carregarCategoriasPatrimonio();
    } catch (e) {
        mostrarAlerta('Erro ao excluir: ' + (e.message || e), 'erro');
    }
};

// =========================================================================
// ITENS DE PATRIMÔNIO
// =========================================================================
window.carregarItensPatrimonio = async function() {
    const tbody = document.getElementById('lista-patrimonio-itens');
    if (!tbody) return;
    tbody.innerHTML = '<tr><td colspan="8" style="text-align:center;">Carregando...</td></tr>';
    try {
        const filtroCategoria = document.getElementById('patrimonio-itens-filtro-categoria')?.value || '';
        const filtroUnidade = document.getElementById('patrimonio-itens-filtro-unidade')?.value || '';
        const busca = (document.getElementById('patrimonio-itens-busca')?.value || '').trim().toLowerCase();

        let query = supabaseClient.from('patrimonios').select('*, patrimonio_categorias(nome, prefixo), patrimonio_setores(nome)').order('criado_em', { ascending: false });
        if (filtroCategoria) query = query.eq('categoria_id', filtroCategoria);

        // 🆕 Gestor só pode ver os itens da(s) unidade(s) que ele mesmo gerencia — nunca de
        // todas as unidades como o Admin vê. Filtra direto na consulta (não só escondendo na
        // tela) pra nem trafegar os dados das outras unidades.
        if (false) {
            const minhasUnidades = usuarioAtual.unidade ? usuarioAtual.unidade.split(',').map(u => u.trim()).filter(Boolean) : [];
            // Sem nenhuma unidade cadastrada pro Gestor, não mostra nada (em vez de vazar tudo
            // por engano caso o filtro abaixo não fosse aplicado).
            query = query.in('unidade', minhasUnidades.length ? minhasUnidades : ['__nenhuma_unidade__']);
        }
        // 🆕 Filtro opcional de Unidade (dropdown "Todas as unidades" da tela) — pro Admin
        // buscar uma unidade específica, ou pro Gestor com mais de uma unidade restringir
        // ainda mais dentre as dele.
        if (filtroUnidade) query = query.eq('unidade', filtroUnidade);

        const { data, error } = await query;
        if (error) throw error;

        let itens = data || [];
        if (busca) itens = itens.filter(i => i.codigo.toLowerCase().includes(busca) || i.nome.toLowerCase().includes(busca));
        window.itensPatrimonioEmMemoria = itens;
        window.__patrimonioPaginaAtual = 1; // 🆕 toda vez que filtra/busca de novo, volta pra página 1
        window.__renderizarPaginaPatrimonio();
    } catch (e) {
        console.error('Erro ao carregar itens de patrimônio:', e);
        tbody.innerHTML = '<tr><td colspan="8" style="text-align:center; color: var(--cor-perigo);">Erro ao carregar itens.</td></tr>';
    }
};

// 🆕 Paginação da lista de Itens Cadastrados (Patrimônio) — a busca/filtro já trouxe tudo
// do banco (poucos itens, lista inteira cabe na memória); aqui só fatia pra mostrar um
// pedaço de cada vez, sem precisar ir no banco de novo pra trocar de página.
window.__patrimonioItensPorPagina = 20;
window.__patrimonioPaginaAtual = 1;
window.__renderizarPaginaPatrimonio = function() {
    const tbody = document.getElementById('lista-patrimonio-itens');
    const paginacaoCont = document.getElementById('paginacao-patrimonio-itens');
    if (!tbody) return;

    const todosItens = window.itensPatrimonioEmMemoria || [];
    if (!todosItens.length) {
        tbody.innerHTML = '<tr><td colspan="8" style="text-align:center;">Nenhum item encontrado.</td></tr>';
        if (paginacaoCont) paginacaoCont.innerHTML = '';
        return;
    }

    const porPagina = window.__patrimonioItensPorPagina;
    const totalPaginas = Math.max(1, Math.ceil(todosItens.length / porPagina));
    if (window.__patrimonioPaginaAtual > totalPaginas) window.__patrimonioPaginaAtual = totalPaginas;
    if (window.__patrimonioPaginaAtual < 1) window.__patrimonioPaginaAtual = 1;
    const pagina = window.__patrimonioPaginaAtual;
    const inicio = (pagina - 1) * porPagina;
    const itensDaPagina = todosItens.slice(inicio, inicio + porPagina);

    // 🔒 Só o Admin edita e exclui item de patrimônio; Gestor vê o item e o QR, sem esses botões
    const souAdminPatrimonioLista = window.__patriAdmin();
    tbody.innerHTML = itensDaPagina.map(i => {
        // 🆕 fotos_urls (array, até 3) é o campo novo; foto_url (1 só) é o campo antigo —
        // junta os dois pra sempre ter a lista completa de fotos do item, nessa ordem.
        const fotosItem = (i.fotos_urls && i.fotos_urls.length > 0) ? i.fotos_urls : (i.foto_url ? [i.foto_url] : []);
        const fotosJson = JSON.stringify(fotosItem).replace(/"/g, '&quot;');
        const nomeEsc = (i.nome || '').replace(/"/g, '&quot;');
        const celulaFoto = fotosItem.length > 0
            ? `<div style="position:relative; width:46px; height:46px; cursor:pointer;" onclick="window.abrirGaleriaPatrimonio(${fotosJson}, &quot;${nomeEsc}&quot;, 0)">
                    <img src="${fotosItem[0]}" style="width:46px; height:46px; object-fit:cover; border-radius:10px; border:1px solid var(--cor-borda); box-shadow: 0 2px 8px rgba(0,0,0,0.25); transition: transform 0.15s;" onmouseover="this.style.transform='scale(1.08)'" onmouseout="this.style.transform='scale(1)'">
                    ${fotosItem.length > 1 ? `<span style="position:absolute; bottom:-4px; right:-4px; background:var(--cor-acento); color:#fff; font-size:0.62rem; font-weight:800; padding:1px 5px; border-radius:8px; border:2px solid var(--cor-fundo-principal, #0d1117); line-height:1.3;"><i class="fa-solid fa-images" style="font-size:0.6rem;"></i> ${fotosItem.length}</span>` : ''}
               </div>`
            : '<div style="width:46px; height:46px; border-radius:10px; border:1px dashed var(--cor-borda); display:flex; align-items:center; justify-content:center;"><i class="fa-solid fa-image" style="color: var(--cor-texto-secundario);"></i></div>';
        return `
        <tr>
            <td>${celulaFoto}</td>
            <td><b>${i.codigo}</b></td>
            <td>${i.nome}</td>
            <td>${i.patrimonio_categorias ? i.patrimonio_categorias.nome : '-'}</td>
            <td>${i.unidade || '-'}</td>
            <td>${i.patrimonio_setores ? i.patrimonio_setores.nome : '-'}</td>
            <td><span style="padding: 3px 10px; border-radius: 12px; font-size: 0.75rem; font-weight: bold; ${i.status === 'Ativo' ? 'background: rgba(40,167,69,0.15); color: #28a745;' : 'background: rgba(220,53,69,0.15); color: var(--cor-perigo);'}">${i.status}</span></td>
            <td style="white-space: nowrap;">
                <button class="btn-secondary" style="padding: 6px 12px; font-size: 0.8rem; border-color: #ff7043; color: #ff7043;" onclick="window.abrirModalQrCodePatrimonio('${i.id}')"><i class="fa-solid fa-qrcode"></i> QR</button>
                <button class="btn-secondary" style="padding: 6px 12px; font-size: 0.8rem;" title="Abrir uma cotação para este item" onclick="window.PF_cotarItem('${i.id}')"><i class="fa-solid fa-scale-balanced"></i> Cotar</button>
                ${souAdminPatrimonioLista ? `<button class="btn-secondary" style="padding: 6px 12px; font-size: 0.8rem;" onclick="window.abrirModalItemPatrimonio('${i.id}')"><i class="fa-solid fa-pen"></i></button>
                <button class="btn-secondary" style="padding: 6px 12px; font-size: 0.8rem; color: var(--cor-perigo); border-color: var(--cor-perigo);" onclick="window.excluirItemPatrimonio('${i.id}')"><i class="fa-solid fa-trash"></i></button>` : ''}
            </td>
        </tr>
    `;
    }).join('');

    // Controles de paginação — só aparecem quando tem mais de 1 página
    if (paginacaoCont) {
        if (totalPaginas <= 1) {
            paginacaoCont.innerHTML = '';
        } else {
            paginacaoCont.innerHTML = `
                <button class="btn-secondary" style="padding: 6px 14px; font-size: 0.85rem;" ${pagina <= 1 ? 'disabled' : ''} onclick="window.mudarPaginaPatrimonio(-1)"><i class="fa-solid fa-chevron-left"></i> Anterior</button>
                <span style="color: var(--cor-texto-secundario); font-size: 0.85rem;">Página ${pagina} de ${totalPaginas} <span style="opacity:0.7;">(${todosItens.length} ${todosItens.length === 1 ? 'item' : 'itens'})</span></span>
                <button class="btn-secondary" style="padding: 6px 14px; font-size: 0.85rem;" ${pagina >= totalPaginas ? 'disabled' : ''} onclick="window.mudarPaginaPatrimonio(1)">Próxima <i class="fa-solid fa-chevron-right"></i></button>
            `;
        }
    }
};
window.mudarPaginaPatrimonio = function(passo) {
    window.__patrimonioPaginaAtual = (window.__patrimonioPaginaAtual || 1) + passo;
    window.__renderizarPaginaPatrimonio();
    document.getElementById('aba-patrimonio-itens')?.scrollIntoView({ behavior: 'smooth', block: 'start' });
};

// 🆕 Galeria/carrossel das fotos de um item de Patrimônio, aberta a partir da listinha
// (clicando na miniatura). Com 1 foto só, mostra ela em tela cheia normal; com mais de
// 1, mostra com setinhas pra passar e também dá pra arrastar/deslizar no celular — mesmo
// padrão visual já usado no abrirFotoPontoModal, só que agora navegável.
window.__galeriaPatrimonioFotos = [];
window.__galeriaPatrimonioIdx = 0;
window.abrirGaleriaPatrimonio = function(fotos, nomeItem, indiceInicial) {
    const existente = document.getElementById('modal-galeria-patrimonio');
    if (existente) existente.remove();
    if (!fotos || !fotos.length) return;

    window.__galeriaPatrimonioFotos = fotos;
    window.__galeriaPatrimonioIdx = indiceInicial || 0;

    const temVarias = fotos.length > 1;
    const modalHtml = `
        <div id="modal-galeria-patrimonio" style="position: fixed; top: 0; left: 0; width: 100%; height: 100%; background: rgba(0,0,0,0.92); z-index: 106650; display: flex; flex-direction: column; justify-content: center; align-items: center; padding: 20px;" onclick="if(event.target===this) this.remove()">
            <div style="position:relative; max-width: 520px; width:100%; text-align:center;">
                <button onclick="document.getElementById('modal-galeria-patrimonio').remove()" style="position: absolute; top: -40px; right: 0; background: none; border: none; color: #fff; cursor: pointer; font-size: 1.6rem;"><i class="fa-solid fa-xmark"></i></button>
                <p style="color:#ffb300; font-weight:bold; margin-bottom:14px;">${(nomeItem || '').replace(/</g, '&lt;')}${temVarias ? ` <span id="galeria-patrimonio-contador" style="color: var(--cor-texto-secundario); font-weight:normal; font-size:0.85rem;">(1/${fotos.length})</span>` : ''}</p>
                <div style="position:relative;">
                    ${temVarias ? `<button type="button" onclick="event.stopPropagation(); window.__galeriaPatrimonioNavegar(-1)" style="position:absolute; top:50%; left:8px; transform:translateY(-50%); width:38px; height:38px; border-radius:50%; background:rgba(255,255,255,0.1); border:1px solid rgba(255,255,255,0.2); color:#fff; font-size:1.1rem; cursor:pointer; z-index:2;"><i class="fa-solid fa-chevron-left"></i></button>` : ''}
                    <img id="galeria-patrimonio-img" src="${fotos[window.__galeriaPatrimonioIdx]}" alt="Foto do item" style="width:100%; max-height:70vh; object-fit:contain; border-radius:12px; border:1px solid #ffb300; background:#111;" onerror="this.replaceWith(Object.assign(document.createElement('p'), {textContent: 'Não consegui carregar essa foto.', style: 'color:var(--cor-perigo); padding:20px;'}))">
                    ${temVarias ? `<button type="button" onclick="event.stopPropagation(); window.__galeriaPatrimonioNavegar(1)" style="position:absolute; top:50%; right:8px; transform:translateY(-50%); width:38px; height:38px; border-radius:50%; background:rgba(255,255,255,0.1); border:1px solid rgba(255,255,255,0.2); color:#fff; font-size:1.1rem; cursor:pointer; z-index:2;"><i class="fa-solid fa-chevron-right"></i></button>` : ''}
                </div>
            </div>
        </div>`;
    document.body.insertAdjacentHTML('beforeend', modalHtml);

    if (temVarias) {
        let xInicio = null;
        const modalEl = document.getElementById('modal-galeria-patrimonio');
        modalEl.addEventListener('touchstart', (e) => { xInicio = e.touches[0].clientX; }, { passive: true });
        modalEl.addEventListener('touchend', (e) => {
            if (xInicio === null) return;
            const diff = e.changedTouches[0].clientX - xInicio;
            if (Math.abs(diff) > 40) window.__galeriaPatrimonioNavegar(diff > 0 ? -1 : 1);
            xInicio = null;
        }, { passive: true });
    }
};
window.__galeriaPatrimonioNavegar = function(passo) {
    const fotos = window.__galeriaPatrimonioFotos;
    if (!fotos || fotos.length < 2) return;
    window.__galeriaPatrimonioIdx = (window.__galeriaPatrimonioIdx + passo + fotos.length) % fotos.length;
    const img = document.getElementById('galeria-patrimonio-img');
    const contador = document.getElementById('galeria-patrimonio-contador');
    if (img) img.src = fotos[window.__galeriaPatrimonioIdx];
    if (contador) contador.textContent = `(${window.__galeriaPatrimonioIdx + 1}/${fotos.length})`;
};

// Busca as unidades oficiais cadastradas no sistema (mesma tabela/regra que o
// resto do RH usa: unidades_oficiais, só as ativas, respeitando o filtro de
// empresa do Admin), pra popular o <select> de Unidade do modal de patrimônio.
// 🐛 CORREÇÃO/NOVO: pro Gestor, restringe SEMPRE às unidades que ele mesmo gerencia
// (usuarioAtual.unidade) — sem isso, um Gestor de uma unidade só conseguiria cadastrar
// um patrimônio "pertencendo" a outra unidade da mesma empresa que não é dele. Centralizado
// aqui porque essa função alimenta tanto o filtro da lista quanto o modal de cadastro/edição.
window.buscarUnidadesOficiaisPatrimonio = async function() {
    try {
        let query = supabaseClient.from('unidades_oficiais').select('nome, empresa').eq('ativo', true).order('nome');
        if (window.__patriAdmin() && typeof empresaSelecionadaFiltro !== 'undefined' && empresaSelecionadaFiltro !== 'Todas') {
            query = query.eq('empresa', empresaSelecionadaFiltro);
        } else if (usuarioAtual?.empresa) {
            query = query.eq('empresa', usuarioAtual.empresa);
        }
        const { data, error } = await query;
        if (error) throw error;
        let unidades = [...new Set((data || []).map(u => u.nome.trim()))].filter(Boolean);

        if (false && usuarioAtual?.unidade) {
            const minhasUnidades = usuarioAtual.unidade.split(',').map(u => u.trim()).filter(Boolean);
            unidades = unidades.filter(u => minhasUnidades.includes(u));
        }

        return unidades;
    } catch (e) {
        console.error('Erro ao buscar unidades oficiais para patrimônio:', e);
        return [];
    }
};

// Setores de patrimônio ficam numa tabela simples (patrimonio_setores) e podem
// crescer direto na hora de cadastrar um item, sem precisar de tela própria.
window.setoresPatrimonioEmMemoria = [];
window.buscarSetoresPatrimonio = async function() {
    try {
        const { data, error } = await supabaseClient.from('patrimonio_setores').select('*').order('nome');
        if (error) throw error;
        window.setoresPatrimonioEmMemoria = data || [];
        return window.setoresPatrimonioEmMemoria;
    } catch (e) {
        console.error('Erro ao buscar setores de patrimônio:', e);
        return [];
    }
};

// Modal completo de "Gerenciar Setores": criar, editar (renomear) e excluir
// (só libera excluir quando nenhum item estiver usando aquele setor).
window.criarSetorPatrimonioRapido = async function() {
    document.getElementById('modal-setor-patrimonio')?.remove();
    const modalHtml = `
    <div id="modal-setor-patrimonio" class="modal-arquivo-overlay" style="z-index: 100006; display: flex; justify-content: center; align-items: center; padding: 20px;">
        <div class="glass-card" style="width: 100%; max-width: 440px; border: 1px solid #ff7043; position: relative; max-height: 85vh; overflow-y: auto;">
            <div style="position: sticky; top: 0; height: 0; z-index: 6; display: flex; justify-content: flex-end; pointer-events: none;"><button onclick="document.getElementById('modal-setor-patrimonio').remove()" style="pointer-events: auto; background: none; border: none; color: var(--cor-texto-principal); cursor: pointer; font-size: 1.2rem;"><i class="fa-solid fa-xmark"></i></button></div>
            <h3 style="color: #ff7043; margin-bottom: 20px;"><i class="fa-solid fa-sitemap"></i> Gerenciar Setores</h3>
            <div class="form-group" style="margin-bottom: 10px;">
                <label>Novo Setor</label>
                <div style="display: flex; gap: 8px;">
                    <input type="text" id="input-novo-setor-patrimonio-nome" placeholder="Ex: Limpeza, Manutenção, Recepção..." style="flex: 1;" onkeydown="if(event.key==='Enter'){event.preventDefault(); window.salvarSetorPatrimonioRapido();}">
                    <button class="btn-secondary" style="padding: 0 16px; background: #ff7043; color: #000; border: none;" onclick="window.salvarSetorPatrimonioRapido()"><i class="fa-solid fa-plus"></i></button>
                </div>
            </div>
            <hr style="border-color: var(--cor-borda); margin: 20px 0;">
            <div id="lista-setores-modal-patrimonio" style="display: flex; flex-direction: column; gap: 8px;">
                <p style="text-align:center; color: var(--cor-texto-secundario);">Carregando...</p>
            </div>
        </div>
    </div>`;
    document.body.insertAdjacentHTML('beforeend', modalHtml);
    setTimeout(() => document.getElementById('input-novo-setor-patrimonio-nome')?.focus(), 100);
    window.renderizarListaSetoresModal();
};

window.renderizarListaSetoresModal = async function() {
    const container = document.getElementById('lista-setores-modal-patrimonio');
    if (!container) return;
    container.innerHTML = '<p style="text-align:center; color: var(--cor-texto-secundario);">Carregando...</p>';
    try {
        await window.buscarSetoresPatrimonio();
        const { data: itensComSetor } = await supabaseClient.from('patrimonios').select('setor_id');
        const mapaContagem = {};
        (itensComSetor || []).forEach(i => { if (i.setor_id) mapaContagem[i.setor_id] = (mapaContagem[i.setor_id] || 0) + 1; });

        if (!window.setoresPatrimonioEmMemoria.length) {
            container.innerHTML = '<p style="text-align:center; color: var(--cor-texto-secundario);">Nenhum setor cadastrado ainda.</p>';
            return;
        }

        container.innerHTML = window.setoresPatrimonioEmMemoria.map(s => {
            const emUso = mapaContagem[s.id] || 0;
            return `
            <div style="display: flex; align-items: center; gap: 8px; background: rgba(255,255,255,0.03); padding: 10px 12px; border-radius: 8px;">
                <span style="flex: 1;" id="setor-nome-${s.id}">${s.nome}</span>
                <span style="font-size: 0.75rem; color: var(--cor-texto-secundario);">${emUso} item(ns)</span>
                ${window.__patriAdmin() ? `<button class="btn-secondary" style="padding: 6px 10px; font-size: 0.8rem;" onclick="window.renomearSetorPatrimonio('${s.id}', '${s.nome.replace(/'/g, "\\'")}')"><i class="fa-solid fa-pen"></i></button>` : ''}
                ${window.__patriAdmin() ? `<button class="btn-secondary ${emUso > 0 ? 'btn-excluir-bloqueado' : ''}" style="padding: 6px 10px; font-size: 0.8rem; color: var(--cor-perigo); border-color: var(--cor-perigo);" ${emUso > 0 ? `data-aviso="Não é possível excluir: ${emUso} item(ns) usando este setor" onclick="mostrarAlerta('Não é possível excluir o setor &quot;${String(s.nome).replace(/'/g, '').replace(/"/g, '')}&quot;: ${emUso} item(ns) cadastrado(s) usando ele. Exclua ou mude esses itens antes.', 'aviso')"` : `onclick="window.excluirSetorPatrimonio('${s.id}')"`}><i class="fa-solid fa-trash"></i></button>` : ''}
            </div>`;
        }).join('');
    } catch (e) {
        console.error('Erro ao listar setores de patrimônio:', e);
        container.innerHTML = '<p style="text-align:center; color: var(--cor-perigo);">Erro ao carregar setores.</p>';
    }
};

window.renomearSetorPatrimonio = async function(idSetor, nomeAtual) {
    // Só o Admin pode renomear setor (esconder o botão não basta: dá pra chamar pelo console).
    if (!window.__patriAdmin()) {
        mostrarAlerta('Apenas o Administrador pode editar o nome do setor.', 'erro');
        return;
    }
    const novoNome = (window.prompt('Novo nome do setor:', nomeAtual) || '').trim();
    if (!novoNome || novoNome === nomeAtual) return;
    try {
        const { error } = await supabaseClient.from('patrimonio_setores').update({ nome: novoNome }).eq('id', idSetor);
        if (error) {
            if (error.code === '23505') throw new Error(`Já existe um setor chamado "${novoNome}".`);
            throw error;
        }
        mostrarAlerta('Setor renomeado!', 'sucesso');
        window.renderizarListaSetoresModal();
        const selSetor = document.getElementById('input-item-patrimonio-setor');
        if (selSetor) selSetor.innerHTML = '<option value="">Sem setor definido</option>' + window.setoresPatrimonioEmMemoria.map(s => `<option value="${s.id}" ${selSetor.value === s.id ? 'selected' : ''}>${s.nome}</option>`).join('');
    } catch (e) {
        mostrarAlerta('Erro ao renomear: ' + (e.message || e), 'erro');
    }
};

window.excluirSetorPatrimonio = async function(idSetor) {
    if (!window.__patriAdmin()) { mostrarAlerta('Apenas o Administrador pode excluir setor.', 'erro'); return; }
    const confirmado = await mostrarConfirmacao('Excluir este setor? Essa ação não pode ser desfeita.', 'Excluir Setor');
    if (!confirmado) return;
    try {
        const { error } = await supabaseClient.from('patrimonio_setores').delete().eq('id', idSetor);
        if (error) throw error;
        mostrarAlerta('Setor excluído.', 'sucesso');
        window.renderizarListaSetoresModal();
        const selSetor = document.getElementById('input-item-patrimonio-setor');
        if (selSetor) selSetor.innerHTML = '<option value="">Sem setor definido</option>' + window.setoresPatrimonioEmMemoria.map(s => `<option value="${s.id}">${s.nome}</option>`).join('');
    } catch (e) {
        mostrarAlerta('Erro ao excluir: ' + (e.message || e), 'erro');
    }
};

window.salvarSetorPatrimonioRapido = async function() {
    const nome = (document.getElementById('input-novo-setor-patrimonio-nome')?.value || '').trim();
    if (!nome) { mostrarAlerta('Digite o nome do setor.', 'aviso'); return; }
    try {
        const { data, error } = await supabaseClient.from('patrimonio_setores').insert({ nome, criado_por: usuarioAtual?.nome || '-' }).select().single();
        if (error) {
            if (error.code === '23505') throw new Error(`Já existe um setor chamado "${nome}".`);
            throw error;
        }
        await window.buscarSetoresPatrimonio();
        const selSetor = document.getElementById('input-item-patrimonio-setor');
        if (selSetor) {
            selSetor.innerHTML = '<option value="">Sem setor definido</option>' + window.setoresPatrimonioEmMemoria.map(s => `<option value="${s.id}">${s.nome}</option>`).join('');
            selSetor.value = data.id;
        }
        document.getElementById('input-novo-setor-patrimonio-nome').value = '';
        window.renderizarListaSetoresModal();
        mostrarAlerta('Setor criado!', 'sucesso');
    } catch (e) {
        mostrarAlerta('Erro ao criar setor: ' + (e.message || e), 'erro');
    }
};

window.abrirModalItemPatrimonio = async function(idItem = null) {
    if (idItem && !window.__patriAdmin()) { mostrarAlerta('Só o Admin pode editar patrimônio.', 'aviso'); return; }
    if (!window.categoriasPatrimonioEmMemoria.length) { mostrarAlerta('Cadastre uma categoria primeiro, na aba "Categorias".', 'aviso'); return; }
    const item = idItem ? window.itensPatrimonioEmMemoria.find(i => i.id === idItem) : null;
    document.getElementById('modal-item-patrimonio')?.remove();

    // 🆕 Estado das fotos do item (até 3) — cada uma é {tipo:'existente', url} (já salva
    // no storage) ou {tipo:'nova', file} (escolhida agora, ainda não subiu). Reinicia
    // sempre que o modal abre, carregando as já salvas quando for edição.
    const fotosJaSalvas = item ? ((item.fotos_urls && item.fotos_urls.length > 0) ? item.fotos_urls : (item.foto_url ? [item.foto_url] : [])) : [];
    window.__fotosPatrimonioModal = fotosJaSalvas.map(url => ({ tipo: 'existente', url, previewUrl: url }));

    const opcoesCategorias = window.categoriasPatrimonioEmMemoria.map(c => `<option value="${c.id}" ${item && item.categoria_id === c.id ? 'selected' : ''}>${c.prefixo} — ${c.nome}</option>`).join('');
    const [unidadesOficiais] = await Promise.all([window.buscarUnidadesOficiaisPatrimonio(), window.buscarSetoresPatrimonio()]);
    const opcoesUnidades = '<option value="">Selecione a unidade...</option>' + unidadesOficiais.map(u => `<option value="${u}" ${item && item.unidade === u ? 'selected' : ''}>${u}</option>`).join('');
    const opcoesSetores = '<option value="">Sem setor definido</option>' + window.setoresPatrimonioEmMemoria.map(s => `<option value="${s.id}" ${item && item.setor_id === s.id ? 'selected' : ''}>${s.nome}</option>`).join('');
    const estiloTextarea = 'width: 100%; padding: 12px 15px; border-radius: 8px; border: 1px solid var(--cor-borda); background-color: var(--cor-fundo-input); color: var(--cor-texto-principal); font-size: 1rem; outline: none; transition: 0.3s; resize: vertical; min-height: 70px; font-family: inherit;';
    const modalHtml = `
    <div id="modal-item-patrimonio" class="modal-arquivo-overlay" style="z-index: 100005; display: flex; justify-content: center; align-items: center; padding: 20px; overflow-y: auto;">
        <div class="glass-card" style="width: 100%; max-width: 480px; border: 1px solid #ff7043; position: relative; margin: auto;">
            <button onclick="document.getElementById('modal-item-patrimonio').remove()" style="position: absolute; top: 15px; right: 15px; background: none; border: none; color: #fff; cursor: pointer; font-size: 1.2rem;"><i class="fa-solid fa-xmark"></i></button>
            <h3 style="color: #ff7043; margin-bottom: 20px;"><i class="fa-solid fa-boxes-stacked"></i> ${item ? 'Editar' : 'Cadastrar'} Patrimônio</h3>
            ${item ? `<p style="margin-bottom: 15px;"><b>Código:</b> ${item.codigo} <small style="color: var(--cor-texto-secundario);">(não muda depois de gerado)</small></p>` : ''}
            <div class="form-group" style="margin-bottom: 15px;">
                <label>Categoria <span style="color: var(--cor-perigo);">*</span></label>
                <select id="input-item-patrimonio-categoria" ${item ? 'disabled title="Não é possível trocar a categoria de um item já cadastrado."' : ''}>${opcoesCategorias}</select>
            </div>
            <div class="form-group" style="margin-bottom: 15px;">
                <label>Nome do Item <span style="color: var(--cor-perigo);">*</span></label>
                <input type="text" id="input-item-patrimonio-nome" placeholder="Ex: Enceradeira Industrial" value="${item ? item.nome.replace(/"/g, '&quot;') : ''}">
            </div>
            <div class="form-group" style="margin-bottom: 15px;">
                <label>Descrição</label>
                <textarea id="input-item-patrimonio-descricao" rows="2" placeholder="Marca, modelo, número de série..." style="${estiloTextarea}">${item ? (item.descricao || '') : ''}</textarea>
            </div>
            <div class="form-group" style="margin-bottom: 15px;">
                <label>Unidade <span style="color: var(--cor-perigo);">*</span></label>
                <select id="input-item-patrimonio-unidade">${opcoesUnidades}</select>
                ${!unidadesOficiais.length ? '<small style="color: var(--cor-texto-secundario);">Nenhuma unidade ativa encontrada para esta empresa.</small>' : ''}
            </div>
            <div class="form-group" style="margin-bottom: 15px;">
                <label>Setor</label>
                <div style="display: flex; gap: 8px;">
                    <select id="input-item-patrimonio-setor" style="flex: 1;">${opcoesSetores}</select>
                    <button type="button" class="btn-secondary" style="padding: 0 16px;" onclick="window.criarSetorPatrimonioRapido()" title="Criar novo setor"><i class="fa-solid fa-plus"></i></button>
                </div>
            </div>
            <div class="form-group" style="margin-bottom: 20px;">
                <label>Fotos do Item <span style="color:#dc3545;">*</span> <small style="font-weight:normal; color: var(--cor-texto-secundario);">(obrigatório, até 3)</small></label>
                <input type="file" id="input-item-patrimonio-fotos" accept="image/*" multiple style="display:none;" onchange="window.adicionarFotosPatrimonioModal(this.files); this.value='';">
                <div id="lista-fotos-patrimonio-preview" style="display:flex; gap:10px; flex-wrap:wrap; margin-top:8px; margin-bottom:8px;"></div>
                <button type="button" id="btn-adicionar-foto-patrimonio" class="btn-secondary" style="padding: 8px 16px; font-size: 0.85rem;" onclick="document.getElementById('input-item-patrimonio-fotos').click()"><i class="fa-solid fa-camera"></i> Adicionar foto</button>
            </div>
            <button class="btn-primary" style="width: 100%; justify-content: center; background: #ff7043; color: #000; border: none; font-weight: bold; height: 48px;" onclick="window.salvarItemPatrimonio(this, ${item ? `'${item.id}'` : 'null'})"><i class="fa-solid fa-check"></i> Salvar</button>
        </div>
    </div>`;
    document.body.insertAdjacentHTML('beforeend', modalHtml);
    window.renderizarFotosPatrimonioModal();
};

// 🆕 Renderiza as miniaturas das fotos selecionadas (já salvas + novas) no modal de
// cadastro/edição de Patrimônio, com botão de remover em cada uma, e esconde o botão
// "Adicionar foto" quando já tiver 3 (o máximo).
window.renderizarFotosPatrimonioModal = function() {
    const cont = document.getElementById('lista-fotos-patrimonio-preview');
    const btnAdd = document.getElementById('btn-adicionar-foto-patrimonio');
    if (!cont) return;
    const fotos = window.__fotosPatrimonioModal || [];
    cont.innerHTML = fotos.map((f, idx) => `
        <div style="position:relative; width:70px; height:70px;">
            <img src="${f.previewUrl}" style="width:100%; height:100%; object-fit:cover; border-radius:8px; border:1px solid var(--cor-borda);">
            <button type="button" onclick="window.removerFotoPatrimonioModal(${idx})" title="Remover foto" style="position:absolute; top:-6px; right:-6px; width:20px; height:20px; border-radius:50%; background:#dc3545; color:#fff; border:none; cursor:pointer; font-size:0.65rem; line-height:1; display:flex; align-items:center; justify-content:center;"><i class="fa-solid fa-xmark"></i></button>
        </div>
    `).join('');
    if (btnAdd) btnAdd.style.display = fotos.length >= 3 ? 'none' : 'inline-flex';
};

// 🆕 Comprime (reaproveita o comprimirImagemPatrimonio já existente) e adiciona cada
// foto escolhida ao estado do modal, respeitando o limite de 3 no total.
window.adicionarFotosPatrimonioModal = async function(fileList) {
    const atuais = window.__fotosPatrimonioModal || [];
    const espacoLivre = 3 - atuais.length;
    if (espacoLivre <= 0) { mostrarAlerta('Máximo de 3 fotos por item.', 'aviso'); return; }
    const arquivos = Array.from(fileList).slice(0, espacoLivre);
    if (Array.from(fileList).length > espacoLivre) {
        mostrarAlerta(`Só cabem mais ${espacoLivre} foto${espacoLivre === 1 ? '' : 's'} (máximo de 3 no total). O resto não foi adicionado.`, 'aviso');
    }
    for (const arquivo of arquivos) {
        try {
            const comprimida = await window.comprimirImagemPatrimonio(arquivo);
            atuais.push({ tipo: 'nova', file: comprimida, previewUrl: URL.createObjectURL(comprimida) });
        } catch (e) {
            console.error('Erro ao comprimir foto do patrimônio:', e);
        }
    }
    window.__fotosPatrimonioModal = atuais;
    window.renderizarFotosPatrimonioModal();
};

window.removerFotoPatrimonioModal = function(idx) {
    const atuais = window.__fotosPatrimonioModal || [];
    atuais.splice(idx, 1);
    window.__fotosPatrimonioModal = atuais;
    window.renderizarFotosPatrimonioModal();
};

window.salvarItemPatrimonio = async function(botao, idItem) {
    const categoriaId = document.getElementById('input-item-patrimonio-categoria').value;
    const nome = document.getElementById('input-item-patrimonio-nome').value.trim();
    const descricao = document.getElementById('input-item-patrimonio-descricao').value.trim();
    const unidade = document.getElementById('input-item-patrimonio-unidade').value.trim();
    const setorId = document.getElementById('input-item-patrimonio-setor').value || null;
    if (!categoriaId || !nome) { mostrarAlerta('Preencha a categoria e o nome do item.', 'aviso'); return; }
    if (!unidade) { mostrarAlerta('É obrigatório selecionar a unidade do item.', 'aviso'); return; }
    if (!(window.__fotosPatrimonioModal || []).length) { mostrarAlerta('É obrigatório adicionar ao menos 1 foto do item.', 'aviso'); return; }

    const htmlOriginal = botao.innerHTML;
    botao.disabled = true; botao.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Salvando...';

    try {
        // 🆕 Monta a lista final de fotos (até 3): sobe só as novas, mantém as já
        // existentes na ordem em que estão no modal.
        const fotosModal = window.__fotosPatrimonioModal || [];
        const fotosFinais = [];
        for (const f of fotosModal) {
            if (f.tipo === 'existente') {
                fotosFinais.push(f.url);
            } else {
                const [url] = await window.subirDocumentos('Patrimonios', [f.file]);
                fotosFinais.push(url);
            }
        }
        const fotoUrl = fotosFinais[0] || null;

        if (idItem) {
            const payload = { nome, descricao, unidade, setor_id: setorId, foto_url: fotoUrl, fotos_urls: fotosFinais };
            const { error } = await supabaseClient.from('patrimonios').update(payload).eq('id', idItem);
            if (error) throw error;
        } else {
            const { data: numero, error: errRpc } = await supabaseClient.rpc('incrementar_sequencial_patrimonio', { p_categoria_id: categoriaId });
            if (errRpc) throw errRpc;
            const categoria = window.categoriasPatrimonioEmMemoria.find(c => c.id === categoriaId);
            const codigo = `${categoria.prefixo}${String(numero).padStart(5, '0')}`;

            const { error } = await supabaseClient.from('patrimonios').insert({
                categoria_id: categoriaId, codigo, nome, descricao: descricao || null, unidade: unidade || null,
                setor_id: setorId, empresa: usuarioAtual?.empresa || null, foto_url: fotoUrl, fotos_urls: fotosFinais, criado_por: usuarioAtual?.nome || '-'
            });
            if (error) throw error;
        }

        document.getElementById('modal-item-patrimonio')?.remove();
        mostrarAlerta('Patrimônio salvo com sucesso!', 'sucesso');
        window.carregarCategoriasPatrimonio();
        window.carregarItensPatrimonio();
    } catch (e) {
        console.error('Erro ao salvar item de patrimônio:', e);
        mostrarAlerta('Erro ao salvar: ' + (e.message || e), 'erro');
        botao.disabled = false; botao.innerHTML = htmlOriginal;
    }
};

window.excluirItemPatrimonio = async function(idItem) {
    if (!window.__patriAdmin()) { mostrarAlerta('Só o Admin pode excluir patrimônio.', 'aviso'); return; }
    const confirmado = await mostrarConfirmacao('Excluir este patrimônio? O QR Code impresso dele deixará de funcionar.', 'Excluir Patrimônio');
    if (!confirmado) return;
    try {
        const { error } = await supabaseClient.from('patrimonios').delete().eq('id', idItem);
        if (error) throw error;
        mostrarAlerta('Patrimônio excluído.', 'sucesso');
        window.carregarCategoriasPatrimonio();
        window.carregarItensPatrimonio();
    } catch (e) {
        mostrarAlerta('Erro ao excluir: ' + (e.message || e), 'erro');
    }
};

// =========================================================================
// 🏷️ QR CODE DO PATRIMÔNIO — visual de PLAQUETA FÍSICA, diferente do QR da
// Central de Documentos (que é um cartaz A4 de compartilhamento). Aqui é uma
// plaquinha compacta pensada pra colar direto no equipamento, com o código
// do patrimônio em destaque.
// =========================================================================
window.abrirModalQrCodePatrimonio = function(idItem) {
    const item = (window.itensPatrimonioEmMemoria || []).find(i => i.id === idItem);
    if (!item) { mostrarAlerta('Item não encontrado. Recarregue a lista e tente de novo.', 'erro'); return; }

    document.getElementById('modal-qrcode-patrimonio')?.remove();
    const urlQr = `${window.URL_BASE_PATRIMONIO_PUBLICO}?id=${item.id}`;

    const modalHtml = `
    <div id="modal-qrcode-patrimonio" class="modal-arquivo-overlay" style="z-index: 100005; display: flex; justify-content: center; align-items: center; padding: 20px;">
        <div class="glass-card" style="width: 100%; max-width: 380px; border: 1px solid #ff7043; position: relative; text-align: center;">
            <button onclick="document.getElementById('modal-qrcode-patrimonio').remove()" style="position: absolute; top: 15px; right: 15px; background: none; border: none; color: #fff; cursor: pointer; font-size: 1.2rem;"><i class="fa-solid fa-xmark"></i></button>

            <div style="display: inline-flex; align-items: center; gap: 8px; background: rgba(255,112,67,0.12); border: 1px solid rgba(255,112,67,0.3); color: #ff7043; padding: 6px 16px; border-radius: 20px; font-weight: 800; font-size: 0.75rem; letter-spacing: 0.5px; text-transform: uppercase; margin-bottom: 16px;">
                <i class="fa-solid fa-box-open"></i> Plaqueta de Patrimônio
            </div>

            <p style="font-family: 'Montserrat', sans-serif; font-size: 1.8rem; font-weight: 900; color: #ff7043; letter-spacing: 1px; margin-bottom: 4px;">${item.codigo}</p>
            <p style="color: var(--cor-texto-secundario); font-size: 0.95rem; margin-bottom: 20px;">${item.nome}</p>

            <div style="background: #fff; padding: 20px; border-radius: 12px; display: inline-block; margin-bottom: 20px; box-shadow: 0 5px 15px rgba(0,0,0,0.3);" id="caixa-qrcode-patrimonio-modal"></div>

            <p style="color: var(--cor-texto-secundario); font-size: 0.8rem; margin-bottom: 20px; line-height: 1.5;">
                Imprima e cole essa plaqueta no próprio equipamento. Quem escanear o QR abre a página de vistoria/ajuste desse item.
            </p>

            <div style="display: flex; gap: 10px; width: 100%;">
                <button class="btn-secondary" style="flex: 1; height: 50px; justify-content: center; border-color: #ff7043; color: #ff7043; font-weight: bold;" onclick="window.imprimirPlaquetaPatrimonio('${item.id}')">
                    <i class="fa-solid fa-print"></i> Imprimir Plaqueta
                </button>
                <button class="btn-primary" style="flex: 1; justify-content: center; background: #ff7043; color: #000; border: none; font-weight: bold; height: 50px;" onclick="document.getElementById('modal-qrcode-patrimonio').remove()">
                    Concluído
                </button>
            </div>
        </div>
    </div>`;

    document.body.insertAdjacentHTML('beforeend', modalHtml);

    new QRCode(document.getElementById("caixa-qrcode-patrimonio-modal"), {
        text: urlQr,
        width: 200,
        height: 200,
        colorDark: "#000000",
        colorLight: "#ffffff",
        correctLevel: QRCode.CorrectLevel.H
    });

    // Logo da Soul em P&B no centro do QR (mesma função usada no resto do sistema)
    setTimeout(() => window.inserirLogoNoQrCode('caixa-qrcode-patrimonio-modal'), 100);
};

// 🖨️ Impressão da PLAQUETA física do patrimônio — tamanho bem compacto
// (40mm x 25mm), bem diferente da folha A4 usada pro cartaz de documentos.
window.imprimirPlaquetaPatrimonio = function(idItem) {
    const item = (window.itensPatrimonioEmMemoria || []).find(i => i.id === idItem);
    if (!item) return;

    const qrContainer = document.getElementById('caixa-qrcode-patrimonio-modal');
    if (!qrContainer) return;

    let qrImgUrl = '';
    const canvas = qrContainer.querySelector('canvas');
    const img = qrContainer.querySelector('img');
    if (img && img.src && img.src.startsWith('data:image')) {
        qrImgUrl = img.src;
    } else if (canvas) {
        qrImgUrl = canvas.toDataURL('image/png');
    } else {
        mostrarAlerta("Aguarde um instante o QR Code carregar totalmente...", "aviso");
        return;
    }

    let urlLogoReal = 'https://kefvwdxebzgedugqeimz.supabase.co/storage/v1/object/public/documentos/Logos/logo%20soul.png';
    if (usuarioAtual && usuarioAtual.empresa && usuarioAtual.empresa.trim().toUpperCase().includes('VILLAC')) {
        urlLogoReal = 'https://kefvwdxebzgedugqeimz.supabase.co/storage/v1/object/public/documentos/Logos/LOGO%20VILLAC%20SEM%20FUNDO%20(1)%20(2).png';
    }

    const categoriaNome = item.patrimonio_categorias ? item.patrimonio_categorias.nome : '';

    const htmlPrint = `
        <!DOCTYPE html>
        <html lang="pt-BR">
        <head>
            <meta charset="UTF-8">
            <title>Plaqueta - ${item.codigo}</title>
            <style>
                * { box-sizing: border-box; }
                body { font-family: 'Helvetica Neue', Helvetica, Arial, sans-serif; margin: 0; padding: 0; background: #fff; color: #000; }
                /* Plaqueta de patrimônio: 40mm x 25mm — bem compacta, tamanho de plaqueta
                   adesiva pequena pra colar direto no equipamento físico (bem menor que o
                   cartaz A4 usado pro QR de compartilhamento de documentos). */
                .plaqueta {
                    width: 40mm; height: 25mm;
                    padding: 1.5mm 2mm;
                    border: 1px solid #002347;
                    border-radius: 1.2mm;
                    display: flex; flex-direction: column;
                    page-break-inside: avoid;
                }
                .plaqueta-topo { display: flex; align-items: center; justify-content: space-between; margin-bottom: 0.8mm; }
                .plaqueta-logo { max-height: 3mm; max-width: 13mm; object-fit: contain; object-position: left; display: block; }
                .plaqueta-selo { font-size: 4.5pt; font-weight: 800; color: #ff7043; text-transform: uppercase; letter-spacing: 0.2px; }
                .plaqueta-corpo { flex: 1; display: flex; align-items: center; gap: 1.5mm; min-height: 0; }
                .plaqueta-info { flex: 1; min-width: 0; overflow: hidden; }
                .plaqueta-codigo { font-size: 9.5pt; font-weight: 900; color: #002347; line-height: 1.05; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
                .plaqueta-nome { font-size: 5.5pt; font-weight: 700; color: #000; line-height: 1.2; margin-top: 0.5mm; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
                .plaqueta-qr-box { flex-shrink: 0; text-align: center; }
                .plaqueta-qr-box img { width: 15mm; height: 15mm; display: block; }
                @media print {
                    body { padding: 0; }
                    @page { size: 40mm 25mm; margin: 0; }
                }
            </style>
        </head>
        <body>
            <div class="plaqueta">
                <div class="plaqueta-topo">
                    <img src="${urlLogoReal}" class="plaqueta-logo" alt="Logo" crossorigin="anonymous">
                    <span class="plaqueta-selo">Patrim.</span>
                </div>
                <div class="plaqueta-corpo">
                    <div class="plaqueta-info">
                        <div class="plaqueta-codigo">${item.codigo}</div>
                        <div class="plaqueta-nome">${item.nome}</div>
                    </div>
                    <div class="plaqueta-qr-box">
                        <img src="${qrImgUrl}" alt="QR Code Patrimônio">
                    </div>
                </div>
            </div>
        </body>
        </html>
    `;

    mostrarAlerta("Preparando plaqueta para impressão...", "sucesso");

    const novaJanela = window.open('', '_blank');
    novaJanela.document.write(htmlPrint);
    novaJanela.document.close();

    setTimeout(() => {
        novaJanela.onafterprint = function() { novaJanela.close(); };
        novaJanela.print();
    }, 500);
};

// Compressor de imagem client-side (mesmo padrão "Compressor Ninja" usado no resto do sistema)
window.comprimirImagemPatrimonio = function(arquivo) {
    return new Promise((resolve, reject) => {
        const MAX_LARGURA = 1200, MAX_ALTURA = 1200;
        const leitor = new FileReader();
        leitor.onload = (e) => {
            const img = new Image();
            img.onload = () => {
                let { width, height } = img;
                if (width > height) { if (width > MAX_LARGURA) { height *= MAX_LARGURA / width; width = MAX_LARGURA; } }
                else { if (height > MAX_ALTURA) { width *= MAX_ALTURA / height; height = MAX_ALTURA; } }
                const canvas = document.createElement('canvas');
                canvas.width = width; canvas.height = height;
                canvas.getContext('2d').drawImage(img, 0, 0, width, height);
                canvas.toBlob((blob) => {
                    resolve(new File([blob], arquivo.name.replace(/\.[^/.]+$/, '.jpg'), { type: 'image/jpeg' }));
                }, 'image/jpeg', 0.7);
            };
            img.onerror = reject;
            img.src = e.target.result;
        };
        leitor.onerror = reject;
        leitor.readAsDataURL(arquivo);
    });
};

// =========================================================================
// SOLICITAÇÕES DE AJUSTES
// =========================================================================
window.filtrarAjustesPatrimonio = function(status) {
    window.subAbaAtivaAjustesPatrimonio = status;
    document.querySelectorAll('.btn-subfiltro-ajustes-patrimonio').forEach(b => {
        const ativo = b.getAttribute('data-status') === status;
        b.style.background = ativo ? '#ff7043' : 'rgba(255,255,255,0.05)';
        b.style.color = ativo ? '#000' : '#fff';
        b.style.border = ativo ? 'none' : '1px solid var(--cor-borda)';
        b.classList.toggle('active', ativo);
    });
    window.carregarAjustesPatrimonio();
};

window.carregarAjustesPatrimonio = async function() {
    const container = document.getElementById('lista-patrimonio-ajustes');
    if (!container) return;
    container.innerHTML = '<p style="text-align:center; color: var(--cor-texto-secundario);">Carregando...</p>';
    try {
        const { data, error } = await supabaseClient.from('patrimonio_solicitacoes_ajuste')
            .select('*, patrimonios(codigo, nome, foto_url)')
            .eq('status', window.subAbaAtivaAjustesPatrimonio)
            .order('criado_em', { ascending: false });
        if (error) throw error;

        if (!data || !data.length) {
            container.innerHTML = `<p style="text-align:center; color: var(--cor-texto-secundario);">Nenhuma solicitação ${window.subAbaAtivaAjustesPatrimonio === 'Pendente' ? 'pendente' : 'resolvida'} no momento.</p>`;
            return;
        }

        container.innerHTML = data.map(s => `
            <div class="glass-card" style="padding: 18px; border-left: 3px solid ${s.status === 'Pendente' ? '#ff7043' : '#28a745'};">
                <div style="display: flex; justify-content: space-between; align-items: flex-start; flex-wrap: wrap; gap: 10px; margin-bottom: 10px;">
                    <div>
                        <b style="color: #ff7043;">${s.patrimonios ? `${s.patrimonios.codigo} — ${s.patrimonios.nome}` : 'Patrimônio removido'}</b>
                        <p style="margin: 4px 0 0 0; font-size: 0.85rem; color: var(--cor-texto-secundario);">Solicitado por <b>${s.nome_solicitante || 'não identificado'}</b> em ${new Date(s.criado_em).toLocaleString('pt-BR')}</p>
                    </div>
                    ${s.patrimonios && s.patrimonios.foto_url ? `<img src="${s.patrimonios.foto_url}" style="width: 50px; height: 50px; object-fit: cover; border-radius: 8px;">` : ''}
                </div>
                <p style="background: rgba(255,255,255,0.05); padding: 12px; border-radius: 8px; font-size: 0.9rem; margin-bottom: 10px;">"${s.observacao}"</p>
                ${s.foto_url ? `<a href="${s.foto_url}" target="_blank" style="color: #4fc3f7; font-size: 0.85rem;"><i class="fa-solid fa-image"></i> Ver foto anexada</a>` : ''}
                <div style="margin-top: 12px; display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
                    <div>${s.status !== 'Pendente' ? `<p style="margin: 0; font-size: 0.8rem; color: var(--cor-texto-secundario);">Resolvido por ${s.respondido_por || '-'} em ${s.respondido_em ? new Date(s.respondido_em).toLocaleString('pt-BR') : '-'}</p>` : ''}</div>
                    <div style="display: flex; gap: 8px;">
                        ${s.status === 'Pendente' && s.patrimonios ? `<button class="btn-success" style="background: linear-gradient(135deg,#f39c12,#e67e22); color: #1b1100; border: none; padding: 8px 16px; font-weight: 800;" onclick="window.PF_cotarAjuste('${s.id}')"><i class="fa-solid fa-scale-balanced"></i> Abrir cotação</button>` : ''}
                        ${s.status === 'Pendente' ? `<button class="btn-success" style="background: #28a745; color: #fff; border: none; padding: 8px 16px;" onclick="window.marcarAjustePatrimonioResolvido('${s.id}')"><i class="fa-solid fa-check"></i> Marcar como Resolvido</button>` : ''}
                        <button class="btn-secondary" style="color: var(--cor-perigo); border-color: var(--cor-perigo); padding: 8px 16px;" onclick="window.excluirAjustePatrimonio('${s.id}')"><i class="fa-solid fa-trash"></i> Excluir</button>
                    </div>
                </div>
            </div>
        `).join('');
    } catch (e) {
        console.error('Erro ao carregar solicitações de ajuste de patrimônio:', e);
        container.innerHTML = '<p style="text-align:center; color: var(--cor-perigo);">Erro ao carregar solicitações.</p>';
    }
};

window.marcarAjustePatrimonioResolvido = async function(idSolicitacao) {
    try {
        const { error } = await supabaseClient.from('patrimonio_solicitacoes_ajuste').update({
            status: 'Resolvido', respondido_por: usuarioAtual?.nome || '-', respondido_em: new Date().toISOString()
        }).eq('id', idSolicitacao);
        if (error) throw error;
        mostrarAlerta('Solicitação marcada como resolvida!', 'sucesso');
        window.carregarAjustesPatrimonio();
        window.atualizarBadgePatrimonios();
    } catch (e) {
        mostrarAlerta('Erro ao atualizar: ' + (e.message || e), 'erro');
    }
};

window.excluirAjustePatrimonio = async function(idSolicitacao) {
    const confirmado = await mostrarConfirmacao('Excluir esta solicitação de ajuste? Essa ação não pode ser desfeita.', 'Excluir Solicitação');
    if (!confirmado) return;
    try {
        const { error } = await supabaseClient.from('patrimonio_solicitacoes_ajuste').delete().eq('id', idSolicitacao);
        if (error) throw error;
        mostrarAlerta('Solicitação excluída.', 'sucesso');
        window.carregarAjustesPatrimonio();
        window.atualizarBadgePatrimonios();
    } catch (e) {
        mostrarAlerta('Erro ao excluir: ' + (e.message || e), 'erro');
    }
};

// =========================================================================
// VISTORIAS (AUDITORIA) — histórico de quem escaneou o QR Code e registrou
// uma inspeção de rotina (data, estado de conservação, foto opcional).
// =========================================================================
window.vistoriasPatrimonioEmMemoria = [];
window.carregarVistoriasPatrimonio = async function() {
    const tbody = document.getElementById('lista-patrimonio-vistorias');
    if (!tbody) return;
    tbody.innerHTML = '<tr><td colspan="7" style="text-align:center;">Carregando...</td></tr>';
    try {
        const busca = (document.getElementById('patrimonio-vistorias-busca')?.value || '').trim().toLowerCase();
        const { data, error } = await supabaseClient
            .from('patrimonio_vistorias')
            .select('*, patrimonios(codigo, nome)')
            .order('criado_em', { ascending: false })
            .limit(300);
        if (error) throw error;

        window.vistoriasPatrimonioEmMemoria = data || [];
        let vistorias = data || [];
        if (busca) {
            vistorias = vistorias.filter(v =>
                (v.patrimonios?.codigo || '').toLowerCase().includes(busca) ||
                (v.patrimonios?.nome || '').toLowerCase().includes(busca)
            );
        }

        if (!vistorias.length) {
            tbody.innerHTML = '<tr><td colspan="7" style="text-align:center;">Nenhuma vistoria registrada ainda.</td></tr>';
            return;
        }

        const coresEstado = {
            'Ótimo': '#28a745', 'Bom': '#4fc3f7', 'Regular': '#ff9800', 'Ruim': '#ef4444', 'Danificado': '#dc3545'
        };

        tbody.innerHTML = vistorias.map(v => `
            <tr>
                <td>${v.patrimonios ? `<b>${v.patrimonios.codigo}</b> — ${v.patrimonios.nome}` : 'Item removido'}</td>
                <td>${v.nome_vistoriador || '-'}</td>
                <td>${new Date(v.criado_em).toLocaleString('pt-BR')}</td>
                <td><span style="padding: 3px 10px; border-radius: 12px; font-size: 0.75rem; font-weight: bold; color: #fff; background: ${coresEstado[v.estado_conservacao] || '#6c757d'};">${v.estado_conservacao}</span></td>
                <td>${v.observacao ? `"${v.observacao}"` : '<span style="color: var(--cor-texto-secundario);">-</span>'}</td>
                <td>${v.foto_url ? `<a href="${v.foto_url}" target="_blank"><img src="${v.foto_url}" style="width: 36px; height: 36px; object-fit: cover; border-radius: 6px;"></a>` : '-'}</td>
                <td style="white-space: nowrap;">
                    <button class="btn-secondary" style="padding: 6px 10px; font-size: 0.8rem; width: auto; margin: 0 4px 0 0;" onclick="window.abrirModalEditarVistoriaPatrimonio('${v.id}')"><i class="fa-solid fa-pen"></i></button>
                    <button class="btn-secondary" style="padding: 6px 10px; font-size: 0.8rem; width: auto; margin: 0; color: var(--cor-perigo); border-color: var(--cor-perigo);" onclick="window.excluirVistoriaPatrimonio('${v.id}')"><i class="fa-solid fa-trash"></i></button>
                </td>
            </tr>
        `).join('');
    } catch (e) {
        console.error('Erro ao carregar vistorias de patrimônio:', e);
        tbody.innerHTML = '<tr><td colspan="7" style="text-align:center; color: var(--cor-perigo);">Erro ao carregar vistorias. A tabela "patrimonio_vistorias" existe no banco? (rode o patrimonio.sql atualizado)</td></tr>';
    }
};

window.abrirModalEditarVistoriaPatrimonio = function(idVistoria) {
    const v = (window.vistoriasPatrimonioEmMemoria || []).find(x => x.id === idVistoria);
    if (!v) { mostrarAlerta('Vistoria não encontrada. Recarregue a lista e tente de novo.', 'erro'); return; }
    document.getElementById('modal-editar-vistoria-patrimonio')?.remove();
    const estados = ['Ótimo', 'Bom', 'Regular', 'Ruim', 'Danificado'];
    const estiloTextarea = 'width: 100%; padding: 12px 15px; border-radius: 8px; border: 1px solid var(--cor-borda); background-color: var(--cor-fundo-input); color: var(--cor-texto-principal); font-size: 1rem; outline: none; transition: 0.3s; resize: vertical; min-height: 70px; font-family: inherit;';
    const modalHtml = `
    <div id="modal-editar-vistoria-patrimonio" class="modal-arquivo-overlay" style="z-index: 100006; display: flex; justify-content: center; align-items: center; padding: 20px;">
        <div class="glass-card" style="width: 100%; max-width: 440px; border: 1px solid #ff9800; position: relative; max-height: 85vh; overflow-y: auto;">
            <div style="position: sticky; top: 0; height: 0; z-index: 6; display: flex; justify-content: flex-end; pointer-events: none;"><button onclick="document.getElementById('modal-editar-vistoria-patrimonio').remove()" style="pointer-events: auto; background: none; border: none; color: var(--cor-texto-secundario); font-size: 1.2rem; cursor: pointer;"><i class="fa-solid fa-xmark"></i></button></div>
            <h3 style="color: #ff9800; margin-bottom: 20px;"><i class="fa-solid fa-pen"></i> Editar Vistoria</h3>
            <p style="color: var(--cor-texto-secundario); font-size: 0.85rem; margin-bottom: 15px;">${v.patrimonios ? `<b>${v.patrimonios.codigo}</b> — ${v.patrimonios.nome}` : 'Item removido'}</p>
            <div class="form-group" style="margin-bottom: 15px;">
                <label>Estado de Conservação</label>
                <select id="input-editar-vistoria-estado">
                    ${estados.map(e => `<option value="${e}" ${v.estado_conservacao === e ? 'selected' : ''}>${e}</option>`).join('')}
                </select>
            </div>
            <div class="form-group" style="margin-bottom: 20px;">
                <label>Observação</label>
                <textarea id="input-editar-vistoria-observacao" style="${estiloTextarea}">${v.observacao || ''}</textarea>
            </div>
            <button class="btn-primary" style="width: 100%;" onclick="window.salvarEdicaoVistoriaPatrimonio('${v.id}', this)"><i class="fa-solid fa-floppy-disk"></i> Salvar Alterações</button>
        </div>
    </div>`;
    document.body.insertAdjacentHTML('beforeend', modalHtml);
};

window.salvarEdicaoVistoriaPatrimonio = async function(idVistoria, botao) {
    const estado = document.getElementById('input-editar-vistoria-estado')?.value;
    const observacao = (document.getElementById('input-editar-vistoria-observacao')?.value || '').trim();
    if (!estado) { mostrarAlerta('Selecione o estado de conservação.', 'aviso'); return; }
    const textoOriginal = botao.innerHTML;
    botao.disabled = true;
    botao.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Salvando...';
    try {
        const { error } = await supabaseClient
            .from('patrimonio_vistorias')
            .update({ estado_conservacao: estado, observacao: observacao || null })
            .eq('id', idVistoria);
        if (error) throw error;
        mostrarAlerta('Vistoria atualizada!', 'sucesso');
        document.getElementById('modal-editar-vistoria-patrimonio')?.remove();
        window.carregarVistoriasPatrimonio();
    } catch (e) {
        mostrarAlerta('Erro ao salvar: ' + (e.message || e), 'erro');
        botao.disabled = false;
        botao.innerHTML = textoOriginal;
    }
};

window.excluirVistoriaPatrimonio = async function(idVistoria) {
    const confirmado = await mostrarConfirmacao('Excluir este registro de vistoria? Essa ação não pode ser desfeita.', 'Excluir Vistoria');
    if (!confirmado) return;
    try {
        const { error } = await supabaseClient.from('patrimonio_vistorias').delete().eq('id', idVistoria);
        if (error) throw error;
        mostrarAlerta('Vistoria excluída.', 'sucesso');
        window.carregarVistoriasPatrimonio();
    } catch (e) {
        mostrarAlerta('Erro ao excluir: ' + (e.message || e), 'erro');
    }
};
// Abrir cotacao a partir de uma solicitacao de ajuste (o modal e a criacao ficam em CQ_cotarAjuste, no bloco de Cotacoes)
// Abrir cotacao direto de um item cadastrado (ex.: comprar outro igual) — mesma janela e mesmo fluxo da cotacao de ajuste
window.PF_cotarItem = async function(idItem){
    try {
        var r = await supabaseClient.from('patrimonios').select('codigo, nome, unidade').eq('id', idItem).single();
        if (r.error) throw r.error;
        if (!window.CQ_cotarAjuste) return mostrarAlerta('A tela de Cotações ainda não carregou. Tente de novo em instantes.', 'aviso');
        window.CQ_cotarAjuste({ ajusteId: null, codigo: r.data.codigo || '', nome: r.data.nome || 'Patrimônio', unidade: r.data.unidade || '', observacao: '' });
    } catch(e){ mostrarAlerta('Erro ao abrir a cotação: ' + (e.message || e), 'erro'); }
};
window.PF_cotarAjuste = async function(idSolicitacao){
    try {
        var r = await supabaseClient.from('patrimonio_solicitacoes_ajuste').select('*, patrimonios(codigo, nome, unidade)').eq('id', idSolicitacao).single();
        if (r.error) throw r.error;
        var s = r.data, p = s.patrimonios || {};
        if (!window.CQ_cotarAjuste) return mostrarAlerta('A tela de Cotações ainda não carregou. Tente de novo em instantes.', 'aviso');
        window.CQ_cotarAjuste({ ajusteId: s.id, codigo: p.codigo || '', nome: p.nome || 'Patrimônio', unidade: p.unidade || '', observacao: s.observacao || '' });
    } catch(e){ mostrarAlerta('Erro ao abrir a cotação: ' + (e.message || e), 'erro'); }
};
// Badge de solicitacoes pendentes no menu (depois do login)
window.addEventListener('load', function(){ setTimeout(function(){ try { if (typeof usuarioAtual !== 'undefined' && usuarioAtual && window.atualizarBadgePatrimonios) window.atualizarBadgePatrimonios(); } catch(e){} }, 4000); });
})();
