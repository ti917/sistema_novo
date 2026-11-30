/* Ícones do menu lateral — desenhados do zero em SVG, cada um com a animação do que ele faz.
   SÓ APARÊNCIA: não mexe em permissões, rotas nem cliques. Troca apenas o <i class="fa-..."> de cada
   botão do menu (#menu-navegacao) por um <svg> leve. Se um item não estiver no mapa, o ícone antigo
   continua. Para desfazer: tirar a linha <script src="menu-icones.js"> do index.html. */
(function () {
    'use strict';
    var S = function (b) { return '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false">' + b + '</svg>'; };
    var CAL = '<rect x="4" y="5" width="16" height="15" rx="2"/><path d="M8 3v4M16 3v4M4 10h16"/>';
    var DOC = '<path d="M7 3h7l5 5v12a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z"/><path d="M14 3v5h5"/>';
    var D = function (cls, d, extra) { return '<path class="' + cls + '" pathLength="1" stroke-dasharray="1" d="' + d + '"' + (extra || '') + '/>'; };

    var casa = S('<path d="M5 11v8a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-8"/><path d="M10 20v-5h4v5"/><path class="g a-roof" d="M3 12l9-8 9 8"/>');
    var escala = S(CAL + '<path class="g a-leaf" d="M7.5 13h9v4.5h-9z" fill="currentColor" fill-opacity=".25"/>');
    var baixar = S('<path d="M7 17a4 4 0 0 1-.6-7.95A5.5 5.5 0 0 1 17 8.5 3.8 3.8 0 0 1 17.5 17"/><g class="g a-arrow"><path d="M12 11v8M9 16.5l3 3 3-3"/></g>');
    var calCheck = S(CAL + D('a-draw', 'M8.5 15l2.5 2.5 4.5-4.5'));
    var pizza = S('<path d="M11 13V5a8 8 0 1 0 8 8z"/><path class="g a-slice" d="M13 11V3a8 8 0 0 1 8 8z"/>');
    var sino = S('<g class="g a-bell"><path d="M6 17V11a6 6 0 0 1 12 0v6l1.5 2h-15z"/></g><path class="a-clap" d="M10 21.5h4"/>');
    var calMais = S(CAL + '<g class="g a-spin"><path d="M12 12.5v5M9.5 15h5"/></g>');
    var pasta = S('<path d="M3.5 7a1.5 1.5 0 0 1 1.5-1.5h4l2 2.2h7.5A1.5 1.5 0 0 1 20 9.2V18a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 4 18z"/><path class="g a-flap" d="M3.8 11h16.4l-1.4 7.5a1.5 1.5 0 0 1-1.5 1H5.2" fill="currentColor" fill-opacity=".2"/>');
    var pessoas = S('<circle cx="9" cy="8.5" r="3"/><path d="M3.5 19a5.5 5.5 0 0 1 11 0"/><g class="g a-bob"><circle cx="17" cy="9.5" r="2.4"/><path d="M16.5 14.2a4.5 4.5 0 0 1 4.5 4.3"/></g>');
    var pessoaRelogio = S('<circle cx="9" cy="8" r="3.5"/><path d="M3.5 19.5a5.5 5.5 0 0 1 7-5.3"/><circle cx="17" cy="16.5" r="4.2"/><path class="a-hand" style="transform-origin:17px 16.5px" d="M17 14.3v2.4l1.6 1"/>');
    var aviao = S('<path d="M3 20.5h18"/><g class="g a-fly"><path d="M21 11c0 1-1 1.7-2.2 1.7H12.5l-3.3 5.3H7l1.8-5.3H5.5L4 14H2.5l1-3-1-3H4l1.5 2h3.3L7 5h2.2l3.3 5.3h6.3C20 10.3 21 10 21 11z" stroke-width="1.5"/></g>');
    var pessoaCorte = S('<circle cx="9.5" cy="8" r="3.5"/><path d="M3.5 19.5a6 6 0 0 1 12 0"/>' + D('a-draw', 'M4 4l16 16'));
    var escudo = S('<path d="M12 3l7 3v5c0 4.5-3 8-7 10-4-2-7-5.5-7-10V6z"/>' + D('a-draw', 'M9 12l2.2 2.2L15.5 10'));
    var pessoaLapis = S('<circle cx="9" cy="8" r="3.5"/><path d="M3.5 19.5a5.5 5.5 0 0 1 9-4"/><g class="g a-write"><path d="M14 20l.6-2.6 5-5a1.4 1.4 0 0 1 2 2l-5 5z"/></g>');
    var martelo = S('<path d="M11 20.5h9"/><g class="a-gavel" style="transform-origin:4.5px 17.5px"><rect x="8" y="5" width="12" height="6" rx="1.2" transform="rotate(45 14 8)"/><path d="M11.5 10.5L4.5 17.5"/></g>');
    var maleta = S('<rect x="3" y="8" width="18" height="12" rx="2"/><path d="M3 13h18"/><g class="g a-handle"><path d="M9 8V6.5A1.5 1.5 0 0 1 10.5 5h3A1.5 1.5 0 0 1 15 6.5V8"/></g>');
    var troca = S('<g class="g a-r"><path d="M4 8h14M14.5 4.5L18 8l-3.5 3.5"/></g><g class="g a-l"><path d="M20 16H6M9.5 12.5L6 16l3.5 3.5"/></g>');
    var relogio = S('<circle cx="12" cy="12" r="8.5"/><path class="a-hand" style="transform-origin:12px 12px" d="M12 7v5l3 2"/>');
    var prancheta = S('<rect x="5" y="4" width="14" height="17" rx="2"/><path d="M9 4h6v2.5H9z"/>' + D('a-draw', 'M9 11h6') + D('a-draw d2', 'M9 14.5h6') + D('a-draw d3', 'M9 18h4'));
    var capacete = S('<g class="g a-nod"><path d="M4.5 15.5a7.5 7.5 0 0 1 15 0"/><path d="M9.5 8.5v7M14.5 8.5v7"/><path d="M3 15.5h18"/></g><path d="M5.5 19h13"/>');
    var holerite = S(DOC + '<g class="g a-coin"><path d="M12 11.5v6M14 12.5h-3a1.3 1.3 0 0 0 0 2.6h2a1.3 1.3 0 0 1 0 2.6h-3"/></g>');
    var caixas = S('<g class="g a-boxtop"><rect x="8" y="3.5" width="8" height="6" rx="1"/></g><rect x="3.5" y="13" width="8" height="7" rx="1"/><rect x="12.5" y="13" width="8" height="7" rx="1"/>');
    var maoMoeda = S('<g class="g a-drop"><circle cx="12" cy="4.5" r="1.8"/></g><path d="M4 9.5A2.5 2.5 0 0 1 6.5 7H18"/><rect x="4" y="9" width="16" height="11" rx="2"/><circle class="g a-clasp" cx="16.5" cy="14.5" r="1.1" fill="currentColor"/>');
    var qr = S('<rect x="4" y="4" width="6" height="6" rx="1"/><rect x="14" y="4" width="6" height="6" rx="1"/><rect x="4" y="14" width="6" height="6" rx="1"/><path d="M14 14h2v2h-2zM18 14h2M14 18h2M18 18h2v2"/><path class="a-scan" d="M3 12h18"/>');
    var arvore = S('<rect x="4" y="4" width="8" height="5" rx="1"/><path d="M8 9v9M8 13h4M8 18h4"/><rect class="g a-ch1" x="12" y="11" width="8" height="4" rx="1"/><rect class="g a-ch2" x="12" y="16" width="8" height="4" rx="1"/>');
    var docScan = S(DOC + '<path class="a-scan2" d="M8.5 12h7"/>');
    var barras = S('<path d="M4 20h16"/><rect class="g a-b1" x="5.5" y="12" width="3" height="8" rx=".8"/><rect class="g a-b2" x="10.5" y="7" width="3" height="13" rx=".8"/><rect class="g a-b3" x="15.5" y="4" width="3" height="16" rx=".8"/>');
    var chat = S('<path d="M4 5.5A1.5 1.5 0 0 1 5.5 4h13A1.5 1.5 0 0 1 20 5.5v9a1.5 1.5 0 0 1-1.5 1.5H10l-4.5 4v-4A1.5 1.5 0 0 1 4 14.5z"/><circle class="a-d1" cx="8.5" cy="10" r=".9" fill="currentColor"/><circle class="a-d2" cx="12" cy="10" r=".9" fill="currentColor"/><circle class="a-d3" cx="15.5" cy="10" r=".9" fill="currentColor"/>');
    var recrutar = S('<circle cx="9" cy="8" r="3.5"/><path d="M3.5 19a5.5 5.5 0 0 1 8-4.8"/><g class="g a-lens"><circle cx="16" cy="16" r="3"/><path d="M18.3 18.3L21 21"/></g>');
    var olho = S('<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><g class="a-pupil"><circle cx="12" cy="12" r="2.8"/></g>');
    var capelo = S('<path d="M2 9.5L12 5l10 4.5-10 4.5z"/><path d="M6 11.5v4.5c0 1.2 2.7 2.5 6 2.5s6-1.3 6-2.5v-4.5"/><g class="g a-tassel"><path d="M22 9.5v5"/></g>');
    var lousa = S('<rect x="3" y="4" width="18" height="12" rx="1.5"/><path d="M8 20h8M12 16v4"/>' + D('a-draw', 'M7 12l3-4 3 3 3-4'));
    var historico = S('<g class="a-ccw" style="transform-origin:12px 12px"><path d="M4 12a8 8 0 1 0 2.6-5.9"/><path d="M4 5v4.5h4.5"/></g><path d="M12 8v4l2.5 1.5"/>');
    var estrela = S('<path class="g a-star" d="M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.9L12 17l-5.2 2.7 1-5.9-4.3-4.1 5.9-.8z"/>');
    var tendencia = S('<path d="M4 4v16h16"/>' + D('a-draw', 'M7.5 15l3.5-4 3 2.5 4.5-6'));
    var docSobe = S(DOC + '<g class="g a-up"><path d="M12 18v-6M9.5 14.2L12 11.7l2.5 2.5"/></g>');
    var docLinhas = S(DOC + D('a-draw', 'M9 13h6') + D('a-draw d2', 'M9 16h6') + D('a-draw d3', 'M9 19h3'));
    var carrinho = S('<g class="g a-cart"><path d="M3 4h2.2l2.1 10h9.4l2-7.5H6.2"/><circle cx="9" cy="18.5" r="1.4"/><circle cx="16" cy="18.5" r="1.4"/></g>');

    /* ---- ícones extras (Financeiro / Comercial) ---- */
    var banco = S('<path class="g a-roof" d="M3 9.5L12 4l9 5.5z"/><path d="M5.5 12v5.5M10 12v5.5M14 12v5.5M18.5 12v5.5M3.5 20h17"/>');
    var cartao = S('<rect x="3" y="5.5" width="18" height="13" rx="2"/><path class="a-stripe" d="M3 10h18" stroke-width="2.4"/><path d="M6.5 15h4"/>');
    var bandeja = S('<path d="M3.5 13.5l2.2-7A1.5 1.5 0 0 1 7.100 5.500h9.800a1.5 1.5 0 0 1 1.400 1l2.200 7"/><path d="M3.500 13.500v4a1.500 1.500 0 0 0 1.500 1.500h14a1.500 1.500 0 0 0 1.500-1.500v-4h-5l-1 2h-5l-1-2z"/><g class="g a-drop"><path d="M12 3.500v5M9.800 6.500l2.200 2.200 2.200-2.200"/></g>');
    var pacote = S('<path d="M4 8.500l8 3.500 8-3.500"/><path d="M4 8.500v8l8 3.500 8-3.500v-8"/><path d="M12 12v8"/><g class="g a-boxtop"><path d="M4 8.500L12 5l8 3.500"/></g>');
    var etiqueta = S('<g class="g a-tag" style="transform-origin:5px 5px"><path d="M3.500 4.500v6.200a1.500 1.500 0 0 0 .44 1.060l8.300 8.300a1.500 1.500 0 0 0 2.120 0l5.900-5.900a1.500 1.500 0 0 0 0-2.120l-8.300-8.300A1.500 1.500 0 0 0 10.700 3H5A1.500 1.500 0 0 0 3.500 4.500z"/><circle cx="8" cy="8" r="1.200"/></g>');
    var caminhao = S('<g class="g a-truck"><path d="M2.500 6.500h10.500v10.500H2.500zM13 10h4.200l3.300 3.300V17H13"/><circle cx="7" cy="18" r="1.800"/><circle cx="17" cy="18" r="1.800"/></g>');
    var infinito = S('<path pathLength="1" stroke-dasharray="1" class="a-draw" d="M12 12c-2-3-3.500-4-5.500-4a4 4 0 0 0 0 8c2 0 3.500-1 5.500-4s3.500-4 5.500-4a4 4 0 0 1 0 8c-2 0-3.500-1-5.500-4z"/>');
    var balanca = S('<path d="M12 4v16M8 20h8"/><g class="g a-tilt" style="transform-origin:12px 6px"><path d="M4.500 7h15"/><path d="M4.500 7l-2.500 6a3 3 0 0 0 5 0zM19.500 7l-2.500 6a3 3 0 0 0 5 0z"/></g>');
    var chave = S('<g class="g a-wrench"><path d="M14.500 4a4.500 4.500 0 0 0-4.200 6.100L3.800 16.600a1.900 1.900 0 0 0 2.700 2.700l6.500-6.500A4.500 4.500 0 0 0 19 8.500l-2.600 2.600-2.400-.5-.5-2.400L16 5.600A4.500 4.500 0 0 0 14.500 4z"/></g>');
    var engrenagem = S('<g class="a-cog" style="transform-origin:12px 12px"><circle cx="12" cy="12" r="3"/><path d="M12 3v2.500M12 18.500V21M3 12h2.500M18.500 12H21M5.600 5.600l1.800 1.800M16.600 16.600l1.800 1.800M5.600 18.400l1.800-1.800M16.600 7.400l1.800-1.800"/></g>');
    var pessoaEngr = S('<circle cx="9" cy="8" r="3.500"/><path d="M3.500 19.500a5.500 5.500 0 0 1 8-4.900"/><g class="a-cog" style="transform-origin:17px 16.500px"><circle cx="17" cy="16.500" r="1.800"/><path d="M17 12.500v1.200M17 19.300v1.200M13 16.500h1.200M19.800 16.500H21M14.200 13.700l.9.9M18.900 18.400l.9.9M14.200 19.300l.9-.9M18.900 14.600l.9-.9"/></g>');
    var livro = S('<path d="M6 3.500h11a1.500 1.500 0 0 1 1.500 1.500v14a1.500 1.500 0 0 1-1.500 1.500H6z"/><path d="M6 3.500v17M4 7.500h2M4 12h2M4 16.500h2"/><g class="g a-bob"><circle cx="12.500" cy="10" r="2"/><path d="M9.500 16a3 3 0 0 1 6 0"/></g>');
    var contrato = S(DOC + D('a-draw', 'M9 17c1-2 1.800-2 2.300-1s1.200 1 2.200-.5'));
    var checklist = S('<path d="M4 6.500l1.600 1.600L8.500 5M4 12.500l1.600 1.600 2.900-3.100M4 18.500l1.600 1.600 2.900-3.100" class="a-draw" pathLength="1" stroke-dasharray="1"/>' + D('a-draw d2', 'M12 7h8') + D('a-draw d3', 'M12 13h8') + D('a-draw d3', 'M12 19h8'));

    var ICONES = {
        'tela-inicio': casa, 'tela-escala': escala, 'tela-downloads': baixar, 'tela-escala-prevista': calCheck,
        'tela-bi': pizza, 'tela-solicitacoes': sino, 'tela-agenda': calMais, 'tela-admissoes': pasta,
        'tela-usuarios': pessoas, 'tela-ausencias-admin': pessoaRelogio, 'tela-ausencias': pessoaRelogio,
        'tela-ferias-admin': aviao, 'tela-ferias': aviao, 'tela-rescisoes-aprovadas': pessoaCorte,
        'tela-rescisao': escudo, 'tela-alteracoes-admin': pessoaLapis, 'tela-solicitar-alteracao': pessoaLapis,
        'tela-advertencias-admin': martelo, 'tela-advertencia': martelo, 'tela-ft-admin': maleta, 'tela-ft': maleta,
        'tela-trocas-admin': troca, 'tela-troca-turno': troca, 'tela-ponto-whatsapp-teste': relogio,
        'tela-ocorrencias-admin': prancheta, 'tela-nova-ocorrencia': prancheta, 'tela-pedidos-selecao': prancheta,
        'tela-escala-epi': capacete, 'tela-holerites': holerite, 'tela-estoque': caixas, 'tela-beneficios': maoMoeda,
        'tela-patrimonios': qr, 'tela-documentos': arvore, 'tela-digitalizar-documentos': docScan,
        'tela-relatorios-admin': barras, 'tela-whatsapp': chat, 'tela-captacao': recrutar, 'tela-auditoria': olho,
        'tela-tutorial': capelo, 'tela-tutorial-admin': lousa, 'tela-meus-historicos': historico,
        'tela-experiencia': estrela, 'tela-desempenho': tendencia, 'tela-enviar-documentos': docSobe,
        'tela-relatorio-atividades': docLinhas, 'tela-compras-pedido': carrinho
    };

    /* Financeiro: por data-target (itens) e g:<data-grupo> (títulos de grupo). Comercial: por id. */
    var ICONES_SIDEBAR = {
        'tela-dashboard-fin': pizza, 'tela-centro-custos': banco, 'tela-notas-receber': holerite,
        'tela-notas-fiscais': docLinhas, 'tela-almoxarifado': caixas, 'tela-compras': carrinho,
        'tela-conciliacao-bancaria': troca, 'tela-cartoes-corporativos': cartao,
        'tela-solicitacoes-comprovantes': bandeja, 'tela-insumos': pacote, 'tela-categorias': etiqueta,
        'tela-fornecedores': caminhao, 'tela-contas-fixas': infinito, 'tela-rescisoes': maoMoeda,
        'tela-ferias-fin': aviao, 'tela-dre': balanca, 'tela-relatorios-atividades': docLinhas,
        'tela-auditoria': olho, 'tela-ordens-servico': chave, 'tela-config-usuarios-financeiro': pessoaEngr,
        'tela-licitacoes': martelo,
        'g:lanc': holerite, 'g:cad': livro, 'g:pess': pessoas, 'g:rel': tendencia, 'g:op': engrenagem,
        'propostas': contrato, 'em-breve': calMais, 'crm': pessoas, 'tarefas': checklist, 'orcamentos-site': holerite
    };

    var css = [
        '.nav-btn i.ic3{display:inline-flex;align-items:center;justify-content:center;width:25px;height:25px;flex-shrink:0;font-size:0;line-height:0}',
        '.nav-btn i.ic3 svg{width:22px;height:22px;display:block;overflow:visible;fill:none;stroke:currentColor;stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round}',
        '.nav-btn:hover i.ic3,.nav-btn.active i.ic3{transform:none!important;text-shadow:none}',
        '.ic3 .g{transform-box:fill-box;transform-origin:center}',
        '@keyframes mi-roof{0%,100%{transform:translateY(0)}40%{transform:translateY(-2.5px)}}',
        '@keyframes mi-leaf{0%{transform:scaleY(1)}45%{transform:scaleY(0)}100%{transform:scaleY(1)}}',
        '@keyframes mi-arrow{0%,100%{transform:translateY(0)}50%{transform:translateY(3px)}}',
        '@keyframes mi-draw{0%{stroke-dashoffset:1}100%{stroke-dashoffset:0}}',
        '@keyframes mi-grow{0%{transform:scaleY(.25)}100%{transform:scaleY(1)}}',
        '@keyframes mi-bell{0%,100%{transform:rotate(0)}20%{transform:rotate(16deg)}40%{transform:rotate(-14deg)}60%{transform:rotate(9deg)}80%{transform:rotate(-5deg)}}',
        '@keyframes mi-clap{0%,100%{transform:translateX(0)}30%{transform:translateX(-1.5px)}60%{transform:translateX(1.5px)}}',
        '@keyframes mi-spin{to{transform:rotate(90deg)}}',
        '@keyframes mi-turn{to{transform:rotate(360deg)}}',
        '@keyframes mi-ccw{to{transform:rotate(-360deg)}}',
        '@keyframes mi-lens{0%,100%{transform:translate(0,0)}25%{transform:translate(-2px,-1px)}50%{transform:translate(0,-2px)}75%{transform:translate(2px,-1px)}}',
        '@keyframes mi-flap{0%,100%{transform:skewX(0)}50%{transform:skewX(-14deg)}}',
        '@keyframes mi-bob{0%,100%{transform:translateY(0)}50%{transform:translateY(-2.5px)}}',
        '@keyframes mi-write{0%,100%{transform:translate(0,0)}25%{transform:translate(-1.5px,1.5px)}50%{transform:translate(1px,0)}75%{transform:translate(-1px,1.5px)}}',
        '@keyframes mi-fly{0%{transform:translate(0,0);opacity:1}45%{transform:translate(12px,-12px);opacity:0}46%{transform:translate(-12px,12px);opacity:0}100%{transform:translate(0,0);opacity:1}}',
        '@keyframes mi-hit{0%{transform:rotate(-28deg)}60%{transform:rotate(6deg)}100%{transform:rotate(0)}}',
        '@keyframes mi-lift{0%,100%{transform:translateY(0)}50%{transform:translateY(-2.5px)}}',
        '@keyframes mi-swr{0%,100%{transform:translateX(0)}50%{transform:translateX(3px)}}',
        '@keyframes mi-swl{0%,100%{transform:translateX(0)}50%{transform:translateX(-3px)}}',
        '@keyframes mi-nod{0%,100%{transform:rotate(0)}40%{transform:rotate(-9deg)}70%{transform:rotate(4deg)}}',
        '@keyframes mi-flip{0%{transform:scaleX(1)}50%{transform:scaleX(0)}100%{transform:scaleX(1)}}',
        '@keyframes mi-drop{0%{transform:translateY(-3px)}60%{transform:translateY(1px)}100%{transform:translateY(0)}}',
        '@keyframes mi-scan{0%{opacity:1;transform:translateY(-6px)}100%{opacity:1;transform:translateY(6px)}}',
        '.ic3 .a-scan,.ic3 .a-scan2{opacity:0}',
        '@keyframes mi-pop{0%{transform:scale(1)}50%{transform:scale(1.8)}100%{transform:scale(1)}}',
        '.nav-btn:hover .a-clasp{animation:mi-pop .5s ease}',
        '@keyframes mi-in{0%{transform:translateX(-5px);opacity:.2}100%{transform:translateX(0);opacity:1}}',
        '@keyframes mi-dot{0%,100%{transform:translateY(0)}40%{transform:translateY(-2.5px)}}',
        '@keyframes mi-look{0%,100%{transform:translateX(0)}30%{transform:translateX(-3px)}70%{transform:translateX(3px)}}',
        '@keyframes mi-swing{0%,100%{transform:rotate(0)}30%{transform:rotate(18deg)}70%{transform:rotate(-14deg)}}',
        '@keyframes mi-star{0%{transform:rotate(0) scale(1)}60%{transform:rotate(72deg) scale(1.2)}100%{transform:rotate(72deg) scale(1)}}',
        '@keyframes mi-up{0%,100%{transform:translateY(0)}50%{transform:translateY(-2.5px)}}',
        '@keyframes mi-roll{0%{transform:translateX(0)}40%{transform:translateX(3px)}100%{transform:translateX(0)}}',
        '@keyframes mi-slice{0%,100%{transform:translate(0,0)}50%{transform:translate(1.6px,-1.6px)}}',
        '.nav-btn:hover .a-roof{animation:mi-roof .5s ease}',
        '.nav-btn:hover .a-leaf{animation:mi-leaf .6s ease;transform-origin:50% 0}',
        '.nav-btn:hover .a-arrow{animation:mi-arrow .6s ease}',
        '.nav-btn:hover .a-draw{animation:mi-draw .5s ease}',
        '.nav-btn:hover .a-draw.d2{animation-delay:.12s;animation-fill-mode:backwards}',
        '.nav-btn:hover .a-draw.d3{animation-delay:.24s;animation-fill-mode:backwards}',
        '.nav-btn:hover .a-b1{animation:mi-grow .5s ease;transform-origin:50% 100%}',
        '.nav-btn:hover .a-b2{animation:mi-grow .5s ease .08s both;transform-origin:50% 100%}',
        '.nav-btn:hover .a-b3{animation:mi-grow .5s ease .16s both;transform-origin:50% 100%}',
        '.nav-btn:hover .a-bell{animation:mi-bell .7s ease;transform-origin:50% 0}',
        '.nav-btn:hover .a-clap{animation:mi-clap .7s ease}',
        '.nav-btn:hover .a-spin{animation:mi-spin .45s ease}',
        '.nav-btn:hover .a-hand{animation:mi-turn .9s ease}',
        '.nav-btn:hover .a-ccw{animation:mi-ccw .8s ease}',
        '.nav-btn:hover .a-lens{animation:mi-lens .8s ease}',
        '.nav-btn:hover .a-flap{animation:mi-flap .5s ease;transform-origin:0 100%}',
        '.nav-btn:hover .a-bob{animation:mi-bob .5s ease}',
        '.nav-btn:hover .a-write{animation:mi-write .6s ease}',
        '.nav-btn:hover .a-fly{animation:mi-fly .9s ease}',
        '.nav-btn:hover .a-gavel{animation:mi-hit .5s ease}',
        '.nav-btn:hover .a-handle{animation:mi-lift .5s ease}',
        '.nav-btn:hover .a-r{animation:mi-swr .6s ease}',
        '.nav-btn:hover .a-l{animation:mi-swl .6s ease}',
        '.nav-btn:hover .a-nod{animation:mi-nod .6s ease;transform-origin:50% 100%}',
        '.nav-btn:hover .a-coin{animation:mi-flip .6s ease}',
        '.nav-btn:hover .a-boxtop{animation:mi-lift .5s ease}',
        '.nav-btn:hover .a-drop{animation:mi-drop .55s ease}',
        '.nav-btn:hover .a-scan{animation:mi-scan .7s ease}',
        '.nav-btn:hover .a-scan2{animation:mi-scan .8s ease}',
        '.nav-btn:hover .a-ch1{animation:mi-in .4s ease}',
        '.nav-btn:hover .a-ch2{animation:mi-in .4s ease .12s both}',
        '.nav-btn:hover .a-d1{animation:mi-dot .6s ease}',
        '.nav-btn:hover .a-d2{animation:mi-dot .6s ease .1s}',
        '.nav-btn:hover .a-d3{animation:mi-dot .6s ease .2s}',
        '.nav-btn:hover .a-pupil{animation:mi-look .9s ease}',
        '.nav-btn:hover .a-tassel{animation:mi-swing .7s ease;transform-origin:50% 0}',
        '.nav-btn:hover .a-star{animation:mi-star .6s ease}',
        '.nav-btn:hover .a-up{animation:mi-up .6s ease}',
        '.nav-btn:hover .a-cart{animation:mi-roll .6s ease}',
        '.nav-btn:hover .a-slice{animation:mi-slice .6s ease}',
        '@keyframes mi-stripe{0%{transform:translateX(-6px);opacity:0}100%{transform:translateX(0);opacity:1}}',
        '@keyframes mi-tilt{0%,100%{transform:rotate(0)}30%{transform:rotate(-9deg)}70%{transform:rotate(9deg)}}',
        '@keyframes mi-wrench{0%,100%{transform:rotate(0)}40%{transform:rotate(-22deg)}70%{transform:rotate(10deg)}}',
        '@keyframes mi-cog{to{transform:rotate(180deg)}}',
        '@keyframes mi-tag{0%,100%{transform:rotate(0)}35%{transform:rotate(-14deg)}70%{transform:rotate(7deg)}}',
        '@keyframes mi-truck{0%{transform:translateX(0)}45%{transform:translateX(9px);opacity:0}46%{transform:translateX(-9px);opacity:0}100%{transform:translateX(0);opacity:1}}',
        '.nav-btn:hover .a-stripe{animation:mi-stripe .5s ease}',
        '.nav-btn:hover .a-tilt{animation:mi-tilt .7s ease}',
        '.nav-btn:hover .a-wrench{animation:mi-wrench .6s ease}',
        '.nav-btn:hover .a-cog{animation:mi-cog .8s ease}',
        '.nav-btn:hover .a-tag{animation:mi-tag .6s ease}',
        '.nav-btn:hover .a-truck{animation:mi-truck .8s ease}',
        '@media (prefers-reduced-motion:reduce){.ic3 *{animation:none!important}}'
    ].join('\n');

    function injetarCss(modoSidebar) {
        if (document.getElementById('menu-icones-css')) return;
        var texto = css;
        if (modoSidebar) {
            // Financeiro/Comercial: mesmas regras, valendo para .sidebar-item e títulos de grupo
            var linhas = css.split('\n'), extra = [];
            for (var i = 0; i < linhas.length; i++) {
                var l = linhas[i];
                if (l.indexOf('.nav-btn') === -1) continue;
                extra.push(l.replace(/\.nav-btn/g, '.sidebar-item'));
                extra.push(l.replace(/\.nav-btn/g, '.menu-grupo-titulo'));
            }
            extra.push('.sidebar i.ic3{min-width:32px;width:32px;height:25px}');
            texto = css + '\n' + extra.join('\n');
        }
        var st = document.createElement('style');
        st.id = 'menu-icones-css';
        st.textContent = texto;
        document.head.appendChild(st);
    }

    function trocarUm(btn, chave, mapa) {
        if (btn.getAttribute('data-mi')) return;
        var svg = mapa[chave];
        if (!svg) return;
        var antigo = null;
        for (var c = 0; c < btn.children.length; c++) { if (btn.children[c].tagName === 'I') { antigo = btn.children[c]; break; } }
        if (!antigo) return;
        var novo = document.createElement('i');
        novo.className = 'ic3';
        novo.setAttribute('aria-hidden', 'true');
        novo.innerHTML = svg;
        btn.replaceChild(novo, antigo);
        btn.setAttribute('data-mi', '1');
    }

    function trocarIcones(menu) {
        var botoes = menu.querySelectorAll('.nav-btn[data-target]');
        for (var k = 0; k < botoes.length; k++) trocarUm(botoes[k], botoes[k].getAttribute('data-target'), ICONES);
    }

    function trocarIconesSidebar(menu) {
        var itens = menu.querySelectorAll('.sidebar-item');
        for (var k = 0; k < itens.length; k++) {
            var b = itens[k];
            trocarUm(b, b.getAttribute('data-target') || b.id, ICONES_SIDEBAR);
        }
        var grupos = menu.querySelectorAll('.menu-grupo[data-grupo] > .menu-grupo-titulo');
        for (var g = 0; g < grupos.length; g++) {
            trocarUm(grupos[g], 'g:' + grupos[g].parentNode.getAttribute('data-grupo'), ICONES_SIDEBAR);
        }
    }

    function iniciar() {
        var menu = document.getElementById('menu-navegacao');
        var trocar = trocarIcones, sidebar = false;
        if (!menu) {
            menu = document.querySelector('.sidebar');
            trocar = trocarIconesSidebar; sidebar = true;
        }
        if (!menu) return;
        injetarCss(sidebar);
        try { trocar(menu); } catch (e) { /* se algo falhar, ficam os ícones antigos */ }
        var agendado = false;
        new MutationObserver(function () {
            if (agendado) return;
            agendado = true;
            requestAnimationFrame(function () {
                agendado = false;
                try { trocar(menu); } catch (e) { }
            });
        }).observe(menu, { childList: true, subtree: true });
    }

    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', iniciar);
    else iniciar();
})();
