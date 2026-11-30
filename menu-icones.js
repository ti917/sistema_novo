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
        '@media (prefers-reduced-motion:reduce){.ic3 *{animation:none!important}}'
    ].join('\n');

    function injetarCss() {
        if (document.getElementById('menu-icones-css')) return;
        var st = document.createElement('style');
        st.id = 'menu-icones-css';
        st.textContent = css;
        document.head.appendChild(st);
    }

    function trocarIcones(menu) {
        var botoes = menu.querySelectorAll('.nav-btn[data-target]');
        for (var k = 0; k < botoes.length; k++) {
            var btn = botoes[k];
            if (btn.getAttribute('data-mi')) continue;
            var svg = ICONES[btn.getAttribute('data-target')];
            if (!svg) continue;
            var antigo = null;
            for (var c = 0; c < btn.children.length; c++) { if (btn.children[c].tagName === 'I') { antigo = btn.children[c]; break; } }
            if (!antigo) continue;
            var novo = document.createElement('i');
            novo.className = 'ic3';
            novo.setAttribute('aria-hidden', 'true');
            novo.innerHTML = svg;
            btn.replaceChild(novo, antigo);
            btn.setAttribute('data-mi', '1');
        }
    }

    function iniciar() {
        var menu = document.getElementById('menu-navegacao');
        if (!menu) return;
        injetarCss();
        try { trocarIcones(menu); } catch (e) { /* se algo falhar, ficam os ícones antigos */ }
        var agendado = false;
        new MutationObserver(function () {
            if (agendado) return;
            agendado = true;
            requestAnimationFrame(function () {
                agendado = false;
                try { trocarIcones(menu); } catch (e) { }
            });
        }).observe(menu, { childList: true, subtree: true });
    }

    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', iniciar);
    else iniciar();
})();
