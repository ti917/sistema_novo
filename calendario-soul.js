/* Calendário do Soul Gestão — troca o seletor branco nativo do Chrome (campos de DATA e de MÊS)
   por um calendário no padrão visual do sistema (escuro, e claro quando o tema claro está ligado).
   SÓ APARÊNCIA: o campo continua sendo o mesmo <input type="date"|"month">; o valor e os eventos
   (input/change) são os mesmos de antes, então nenhuma tela precisa mudar.
   - Só age em computador (mouse). No celular continua o seletor nativo, que já é bom.
   - Em campo de data, dá para digitar normalmente; o calendário abre no ícone à direita.
   - Se algo falhar, o seletor nativo do Chrome continua funcionando.
   Para desfazer: tirar a linha <script src="calendario-soul.js"> das páginas. */
(function () {
    'use strict';
    if (window.__calSoul) return;
    window.__calSoul = true;
    var fino = false;
    try { fino = !!(window.matchMedia && window.matchMedia('(pointer: fine)').matches); } catch (_e) { }
    if (!fino) return;

    var MESES = ['janeiro', 'fevereiro', 'mar\u00e7o', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
    var MESES_CURTO = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
    var DIAS_SEM = ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'];

    // ---------- estilo ----------
    var ICONE_ESCURO = "url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%23cbd5e1' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E%3Crect x='3.5' y='5' width='17' height='15.5' rx='2.5'/%3E%3Cpath d='M8 3v4M16 3v4M3.5 10h17'/%3E%3C/svg%3E\")";
    var ICONE_CLARO = ICONE_ESCURO.replace('%23cbd5e1', '%23475569');
    var css = ''
        + 'input[type="date"]::-webkit-calendar-picker-indicator,input[type="month"]::-webkit-calendar-picker-indicator{display:none!important}'
        + 'input[type="date"],input[type="month"]{background-image:' + ICONE_ESCURO + '!important;background-repeat:no-repeat!important;background-position:right 11px center!important;background-size:16px 16px!important;cursor:pointer}'
        + '[data-theme="light"] input[type="date"],[data-theme="light"] input[type="month"]{background-image:' + ICONE_CLARO + '!important}'
        + '.calsoul{position:fixed;z-index:2147483600;width:286px;box-sizing:border-box;padding:12px;border-radius:14px;font-family:Inter,"Segoe UI",system-ui,sans-serif;font-size:14px;'
        + 'background:#0b2342;color:#fff;border:1px solid rgba(255,255,255,.16);box-shadow:0 18px 44px rgba(0,0,0,.55);animation:calsoulIn .12s ease-out;user-select:none}'
        + '@keyframes calsoulIn{from{opacity:0;transform:translateY(-4px)}to{opacity:1;transform:none}}'
        + '.calsoul *{box-sizing:border-box}'
        + '.calsoul button{font-family:inherit;cursor:pointer;border:0;background:transparent;color:inherit}'
        + '.calsoul .cs-topo{display:flex;align-items:center;justify-content:space-between;gap:6px;margin-bottom:10px}'
        + '.calsoul .cs-nav{width:32px;height:32px;border-radius:9px;font-size:18px;line-height:1;display:flex;align-items:center;justify-content:center;color:#cbd5e1}'
        + '.calsoul .cs-nav:hover{background:rgba(255,255,255,.12);color:#fff}'
        + '.calsoul .cs-titulo{flex:1;height:32px;border-radius:9px;font-weight:700;font-size:14.5px;text-transform:capitalize;letter-spacing:.2px}'
        + '.calsoul .cs-titulo:hover{background:rgba(255,255,255,.12)}'
        + '.calsoul .cs-sem{display:grid;grid-template-columns:repeat(7,1fr);margin-bottom:4px}'
        + '.calsoul .cs-sem span{text-align:center;font-size:11.5px;font-weight:700;color:#8fa3c0;padding:4px 0}'
        + '.calsoul .cs-dias{display:grid;grid-template-columns:repeat(7,1fr);gap:2px}'
        + '.calsoul .cs-grade{display:grid;grid-template-columns:repeat(3,1fr);gap:6px}'
        + '.calsoul .cs-d{height:34px;border-radius:9px;font-size:13.5px;font-weight:500}'
        + '.calsoul .cs-g{height:44px;border-radius:10px;font-size:14px;font-weight:600}'
        + '.calsoul .cs-d:hover:not(:disabled),.calsoul .cs-g:hover:not(:disabled){background:rgba(255,255,255,.14)}'
        + '.calsoul .cs-fora{color:#6b7f9e}'
        + '.calsoul .cs-hoje{box-shadow:inset 0 0 0 1.5px #4fc3f7}'
        + '.calsoul .cs-sel,.calsoul .cs-sel:hover:not(:disabled){background:#ffc107!important;color:#10213a!important;font-weight:800}'
        + '.calsoul button:disabled{opacity:.28;cursor:not-allowed}'
        + '.calsoul .cs-rodape{display:flex;justify-content:space-between;margin-top:10px;padding-top:10px;border-top:1px solid rgba(255,255,255,.12)}'
        + '.calsoul .cs-acao{padding:7px 12px;border-radius:9px;font-size:13px;font-weight:700;color:#4fc3f7}'
        + '.calsoul .cs-acao:hover{background:rgba(79,195,247,.14)}'
        + '[data-theme="light"] .calsoul{background:#fff;color:#0f172a;border-color:#cbd5e1;box-shadow:0 14px 36px rgba(15,23,42,.22)}'
        + '[data-theme="light"] .calsoul .cs-nav{color:#475569}'
        + '[data-theme="light"] .calsoul .cs-nav:hover,[data-theme="light"] .calsoul .cs-titulo:hover{background:#eef2f7;color:#0f172a}'
        + '[data-theme="light"] .calsoul .cs-sem span{color:#64748b}'
        + '[data-theme="light"] .calsoul .cs-d:hover:not(:disabled),[data-theme="light"] .calsoul .cs-g:hover:not(:disabled){background:#eef2f7}'
        + '[data-theme="light"] .calsoul .cs-fora{color:#a3b0c2}'
        + '[data-theme="light"] .calsoul .cs-hoje{box-shadow:inset 0 0 0 1.5px #0ea5e9}'
        + '[data-theme="light"] .calsoul .cs-rodape{border-top-color:#e2e8f0}'
        + '[data-theme="light"] .calsoul .cs-acao{color:#0369a1}'
        + '[data-theme="light"] .calsoul .cs-acao:hover{background:#e0f2fe}';
    var st = document.createElement('style');
    st.id = 'calsoul-css';
    st.textContent = css;
    (document.head || document.documentElement).appendChild(st);

    // ---------- utilidades ----------
    function p2(n) { return (n < 10 ? '0' : '') + n; }
    function iso(a, m, d) { return a + '-' + p2(m + 1) + '-' + p2(d); }
    function hojeObj() { var h = new Date(); return { a: h.getFullYear(), m: h.getMonth(), d: h.getDate() }; }
    function lerValor(el) {
        var v = el.value || '', r;
        if (el.type === 'month') { r = /^(\d{4})-(\d{2})$/.exec(v); return r ? { a: +r[1], m: +r[2] - 1, d: 0 } : null; }
        r = /^(\d{4})-(\d{2})-(\d{2})$/.exec(v);
        return r ? { a: +r[1], m: +r[2] - 1, d: +r[3] } : null;
    }
    function lerLimite(txt, mes) {
        var r = mes ? /^(\d{4})-(\d{2})/.exec(txt || '') : /^(\d{4})-(\d{2})-(\d{2})/.exec(txt || '');
        if (!r) return null;
        return mes ? { a: +r[1], m: +r[2] - 1, d: 0 } : { a: +r[1], m: +r[2] - 1, d: +r[3] };
    }
    function chave(o, mes) { return mes ? o.a * 100 + o.m : o.a * 10000 + o.m * 100 + o.d; }

    // ---------- estado ----------
    var pop = null, S = null;
    var ultimoClique = { el: null, t: 0 };

    function fechar() {
        if (pop && pop.parentNode) pop.parentNode.removeChild(pop);
        pop = null; S = null;
    }

    function abrir(el) {
        if (S && S.el === el) return;
        fechar();
        var mes = el.type === 'month';
        var v = lerValor(el), h = hojeObj();
        var base = v || h;
        S = {
            el: el, mes: mes, modo: mes ? 'meses' : 'dias',
            ano: base.a, mesAtual: base.m, baseAnos: Math.floor(base.a / 12) * 12,
            min: lerLimite(el.min, mes), max: lerLimite(el.max, mes)
        };
        pop = document.createElement('div');
        pop.className = 'calsoul';
        pop.setAttribute('role', 'dialog');
        // não deixa o clique dentro do calendário fechar modais/menus que escutam cliques na página
        pop.addEventListener('click', function (e) { e.stopPropagation(); });
        pop.addEventListener('mousedown', function (e) { e.stopPropagation(); if (e.target.tagName !== 'INPUT') e.preventDefault(); });
        document.body.appendChild(pop);
        desenhar();
        posicionar();
    }

    function posicionar() {
        if (!pop || !S) return;
        if (!document.body.contains(S.el)) { fechar(); return; }
        var r = S.el.getBoundingClientRect();
        var w = pop.offsetWidth, h = pop.offsetHeight;
        var vw = window.innerWidth, vh = window.innerHeight;
        var x = Math.min(Math.max(8, r.left), Math.max(8, vw - w - 8));
        var y = r.bottom + 6;
        if (y + h > vh - 8) { var acima = r.top - h - 6; y = acima >= 8 ? acima : Math.max(8, vh - h - 8); }
        pop.style.left = x + 'px';
        pop.style.top = y + 'px';
    }

    function foraDoLimite(o, mes) {
        var k = chave(o, mes);
        if (S.min && k < chave(S.min, mes)) return true;
        if (S.max && k > chave(S.max, mes)) return true;
        return false;
    }

    function escolher(o) {
        var el = S.el;
        var novo = S.mes ? (o.a + '-' + p2(o.m + 1)) : iso(o.a, o.m, o.d);
        fechar();
        if (el.value !== novo) {
            el.value = novo;
            el.dispatchEvent(new Event('input', { bubbles: true }));
            el.dispatchEvent(new Event('change', { bubbles: true }));
        }
    }
    function limpar() {
        var el = S.el;
        fechar();
        if (el.value) {
            el.value = '';
            el.dispatchEvent(new Event('input', { bubbles: true }));
            el.dispatchEvent(new Event('change', { bubbles: true }));
        }
    }

    function btn(cls, txt, fn, extra) {
        var b = document.createElement('button');
        b.type = 'button'; b.className = cls; b.textContent = txt;
        if (extra && extra.dis) b.disabled = true;
        if (extra && extra.aria) b.setAttribute('aria-label', extra.aria);
        b.addEventListener('click', function (e) { e.preventDefault(); fn(); });
        return b;
    }

    function desenhar() {
        if (!pop || !S) return;
        var h = hojeObj(), sel = lerValor(S.el);
        pop.innerHTML = '';
        var topo = document.createElement('div'); topo.className = 'cs-topo';
        var ant, prox, titulo;
        if (S.modo === 'dias') {
            ant = function () { S.mesAtual--; if (S.mesAtual < 0) { S.mesAtual = 11; S.ano--; } desenhar(); };
            prox = function () { S.mesAtual++; if (S.mesAtual > 11) { S.mesAtual = 0; S.ano++; } desenhar(); };
            titulo = btn('cs-titulo', MESES[S.mesAtual] + ' ' + S.ano, function () { S.modo = 'meses'; desenhar(); posicionar(); });
        } else if (S.modo === 'meses') {
            ant = function () { S.ano--; desenhar(); };
            prox = function () { S.ano++; desenhar(); };
            titulo = btn('cs-titulo', String(S.ano), function () { S.baseAnos = Math.floor(S.ano / 12) * 12; S.modo = 'anos'; desenhar(); });
        } else {
            ant = function () { S.baseAnos -= 12; desenhar(); };
            prox = function () { S.baseAnos += 12; desenhar(); };
            titulo = btn('cs-titulo', S.baseAnos + ' \u2013 ' + (S.baseAnos + 11), function () { }, {});
            titulo.style.cursor = 'default';
        }
        topo.appendChild(btn('cs-nav', '\u2039', ant, { aria: 'Anterior' }));
        topo.appendChild(titulo);
        topo.appendChild(btn('cs-nav', '\u203a', prox, { aria: 'Próximo' }));
        pop.appendChild(topo);

        if (S.modo === 'dias') {
            var sem = document.createElement('div'); sem.className = 'cs-sem';
            DIAS_SEM.forEach(function (d) { var s = document.createElement('span'); s.textContent = d; sem.appendChild(s); });
            pop.appendChild(sem);
            var grade = document.createElement('div'); grade.className = 'cs-dias';
            var primeiro = new Date(S.ano, S.mesAtual, 1).getDay();
            var ini = new Date(S.ano, S.mesAtual, 1 - primeiro);
            for (var i = 0; i < 42; i++) {
                (function (dt) {
                    var o = { a: dt.getFullYear(), m: dt.getMonth(), d: dt.getDate() };
                    var cls = 'cs-d';
                    if (o.m !== S.mesAtual) cls += ' cs-fora';
                    if (o.a === h.a && o.m === h.m && o.d === h.d) cls += ' cs-hoje';
                    if (sel && o.a === sel.a && o.m === sel.m && o.d === sel.d) cls += ' cs-sel';
                    grade.appendChild(btn(cls, String(o.d), function () { escolher(o); }, { dis: foraDoLimite(o, false) }));
                })(new Date(ini.getFullYear(), ini.getMonth(), ini.getDate() + i));
            }
            pop.appendChild(grade);
        } else if (S.modo === 'meses') {
            var gm = document.createElement('div'); gm.className = 'cs-grade';
            MESES_CURTO.forEach(function (nome, m) {
                var o = { a: S.ano, m: m, d: 0 };
                var cls = 'cs-g';
                if (S.ano === h.a && m === h.m) cls += ' cs-hoje';
                if (sel && sel.a === S.ano && sel.m === m) cls += ' cs-sel';
                gm.appendChild(btn(cls, nome, function () {
                    if (S.mes) { escolher(o); }
                    else { S.mesAtual = m; S.modo = 'dias'; desenhar(); posicionar(); }
                }, { dis: S.mes ? foraDoLimite(o, true) : false }));
            });
            pop.appendChild(gm);
        } else {
            var ga = document.createElement('div'); ga.className = 'cs-grade';
            for (var k = 0; k < 12; k++) {
                (function (ano) {
                    var cls = 'cs-g';
                    if (ano === h.a) cls += ' cs-hoje';
                    if (sel && sel.a === ano) cls += ' cs-sel';
                    ga.appendChild(btn(cls, String(ano), function () { S.ano = ano; S.modo = 'meses'; desenhar(); }));
                })(S.baseAnos + k);
            }
            pop.appendChild(ga);
        }

        var rod = document.createElement('div'); rod.className = 'cs-rodape';
        rod.appendChild(btn('cs-acao', 'Limpar', limpar));
        rod.appendChild(btn('cs-acao', S.mes ? 'Este m\u00eas' : 'Hoje', function () {
            var o = hojeObj();
            if (S.mes) o.d = 0;
            if (foraDoLimite(o, S.mes)) return;
            escolher(o);
        }));
        pop.appendChild(rod);
    }

    // ---------- gatilhos ----------
    function ehCampo(el) { return el && el.tagName === 'INPUT' && (el.type === 'date' || el.type === 'month'); }

    document.addEventListener('click', function (e) {
        try {
            var el = e.target;
            if (!ehCampo(el) || el.disabled || el.readOnly) return;
            var r = el.getBoundingClientRect();
            var noIcone = e.clientX >= r.right - 40;
            if (el.type === 'month' || noIcone) {
                e.preventDefault();
                ultimoClique = { el: el, t: Date.now() };
                if (S && S.el === el) fechar(); else abrir(el);
            }
        } catch (_e) { }
    }, true);

    // onclick="this.showPicker()" já existe em vários campos do sistema: passa a abrir o calendário novo
    try {
        var nativo = HTMLInputElement.prototype.showPicker;
        HTMLInputElement.prototype.showPicker = function () {
            if (ehCampo(this) && !this.disabled && !this.readOnly) {
                if (ultimoClique.el === this && Date.now() - ultimoClique.t < 600) return; // o clique acima já tratou
                try { abrir(this); return; } catch (_e) { }
            }
            return nativo ? nativo.apply(this, arguments) : undefined;
        };
    } catch (_e) { }

    document.addEventListener('mousedown', function (e) {
        if (!pop) return;
        if (pop.contains(e.target) || (S && e.target === S.el)) return;
        fechar();
    }, true);
    document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && pop) { fechar(); } }, true);
    window.addEventListener('resize', posicionar);
    window.addEventListener('scroll', function (e) { if (pop && !pop.contains(e.target)) posicionar(); }, true);
})();
