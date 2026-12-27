// d11_drogas: caderno do cozinheiro (spec §26). Quem mostra e o caderno 3D (client/lab_caderno.lua); aqui ficam o mouse, o teclado, o que vai em
// cada folha e o texto livre. As anotacoes sao do servidor (server/lab_caderno.lua).
const CADQ = ['E', 'D'], CADNADA = { t: 'branca', s: 8 };
const cad = { on: false, pronto: false, pad: false, id: '', notas: [], livres: [], folhas: 0, ab: 0, pags: [], ocup: false, repinta: false, edita: null, telas: null, certeza: 0, leva: null, ger: 0, limite: { linhas: CF.MAX, texto: CF.LETRAS, livres: 10, nome: 24 } };
const cadManda = d => fetch(`https://${RES}/caderno`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ cad: cad.id, ...d }) }).catch(() => {});
let cadLivre = 0;
function cadAcao(d) {   // uma acao a cada 400 ms: escrever e copiar em seguida nao se atropelam. Continua mesmo depois de fechar.
  const t = Date.now(), espera = Math.max(0, cadLivre - t); d = { cad: cad.id, ...d };
  cadLivre = t + espera + 400; setTimeout(() => cadManda(d), espera);
}
// ---------------------------------------------------------------- texto livre: texto corrido + o jeito de cada paragrafo (1 vermelho, 2 riscado)
const cadAbre = s => { const p = s ? s.split('\n') : ['0']; return { txt: p.map(x => x.slice(1)).join('\n'), jeitos: p.map(x => +x[0] || 0) }; };
const cadFecha = e => e.txt.split('\n').map((x, i) => (e.jeitos[i] || 0) + x).join('\n');
function cadJeitos(antes, novo, js) {   // o texto mudou: cada paragrafo leva o jeito dele; linha nova herda a de cima
  const a = antes.split('\n'), b = novo.split('\n'); let i = 0, f = 0;
  while (i < a.length && i < b.length && a[i] === b[i]) i++;
  while (f < a.length - i && f < b.length - i && a[a.length - 1 - f] === b[b.length - 1 - f]) f++;
  const r = js.slice(0, i); for (let k = i; k < b.length - f; k++) r.push(k === i && i < js.length - f ? js[i] : r[k - 1] ?? js[i] ?? 0);
  return r.concat(f ? js.slice(js.length - f) : []);
}
// ---------------------------------------------------------------- folhas
function cadMontar() {
  const n = cad.notas, l = cad.livres, linhas = [{ h: _T('Minhas receitas') }, {}];
  if (!n.length) linhas.push({ v: _T('Nada anotado ainda.') }, { v: _T('Leve o caderno no bolso') }, { v: _T('e faça uma mistura.') });
  n.forEach(x => linhas.push({ nome: x.titulo, cor: x.placa || '', id: x.id, ch: `r${x.id}` }));
  linhas.push({}, { h: _T('Folhas livres') }); l.forEach(x => { const t = cadAbre(x.txt).txt.split('\n').find(y => y.trim()) || _T('em branco'); linhas.push({ nome: t.length > 24 ? t.slice(0, 23) + '…' : t, id: x.id, ch: `l${x.id}` }); });
  if (l.length < cad.limite.livres) linhas.push({ v: _T('+ folha nova'), nova: true });
  const ind = []; for (let i = 0; i < linhas.length; i += 19) ind.push({ t: 'indice', ch: `i${ind.length}`, s: 4, linhas: linhas.slice(i, i + 19) });
  if (ind.length % 2) ind.push({ ...CADNADA, ch: 'ib', s: 3 });
  const p = ind; n.forEach(x => p.push({ t: 'receita', ch: `r${x.id}`, s: x.id * 2, r: x }, { t: 'notas', ch: `n${x.id}`, s: x.id * 2 + 1, r: x }));
  l.forEach(x => p.push({ t: 'livre', ch: `l${x.id}`, s: x.id + 5, r: x })); if (p.length % 2) p.push({ ...CADNADA, ch: 'fb', s: 9 });
  p.forEach((x, i) => { x.n = i + 1; }); linhas.forEach(x => { if (x.ch) x.pag = p.findIndex(y => y.ch === x.ch) + 1; }); cad.pags = p;
}
const cadPag = (ab, q) => cad.pags[ab * 2 + (q === 'D' ? 1 : 0)] || CADNADA;
const cadUlt = () => Math.ceil(cad.pags.length / 2) - 1;
const cadNota = () => { const p = cadPag(cad.ab, 'E'); return p.t === 'receita' ? p.r : null; };
function cadFolha(p, q) {   // o que a textura precisa para desenhar a folha
  const e = cad.edita && cad.edita.ch === p.ch ? cad.edita : null;
  if (p.t === 'receita') return { t: p.t, s: p.s, n: p.n, edita: !!e, r: { ...p.r, obs: undefined, nome: e ? e.txt : p.r.nome } };
  if (p.t !== 'notas' && p.t !== 'livre') return p;
  const d = e || cadAbre(p.t === 'notas' ? p.r.obs : p.r.txt), ls = cfQuebra(d.txt), o = { t: p.t, s: p.s, n: p.n, edita: !!e, linhas: d.txt ? ls.map(k => ({ t: k.t, j: d.jeitos[k.p] || 0 })) : [] };
  if (e && e.b > e.a) o.sel = ls.map((k, i) => [i, cfMedir(k.t.slice(0, Math.max(0, e.a - k.ini)), CF.TAM), cfMedir(k.t.slice(0, Math.max(0, Math.min(k.t.length, e.b - k.ini))), CF.TAM)]).filter((x, i) => e.a <= ls[i].fim && e.b >= ls[i].ini && x[2] >= x[1]);
  return o;
}
let cadPid = 0; const cadEsp = {};
function cadPintar(o, cur) {   // o = { E: folha, ... }; a promessa volta quando a textura mudou (ou em 400 ms)
  const id = ++cadPid, m = { pinta: o, id }; if (cur !== undefined) m.cur = cur;
  return new Promise(r => { const t = setTimeout(() => { delete cadEsp[id]; r(); }, 400); cadEsp[id] = () => { clearTimeout(t); delete cadEsp[id]; r(); }; cadManda({ folha: JSON.stringify(m) }); });
}
const cadAqui = () => ({ E: cadFolha(cadPag(cad.ab, 'E'), 'E'), D: cadFolha(cadPag(cad.ab, 'D'), 'D') });
function cadCur() {
  const e = cad.edita; if (!e) return null;
  const x0 = CF.X[e.q]; if (e.tipo === 'nome') return { q: e.q, l: 0, x: x0 + cfMedir(e.txt.slice(0, e.b), 112), alto: 100 };
  const c = cfCaret(cfQuebra(e.txt), e.dir === 'a' ? e.a : e.b); return { q: e.q, l: c.l + e.l0, x: x0 + c.x };
}
function cadAtual() { if (cad.ocup) { cad.repinta = true; return Promise.resolve(); } return cadPintar(cadAqui(), cadCur()); }
// ---------------------------------------------------------------- virar a folha
let cadChega = null; const cadEspera = () => new Promise(r => { cadChega = r; });
async function cadVirar(alvo, mouse) {
  alvo = Math.max(0, Math.min(cadUlt(), alvo)); if (cad.ocup || !cad.pronto || alvo === cad.ab) return;
  cadSair(); cad.ocup = true; cad.solto = !mouse; cad.certeza = 0; cadGuia(); const g = cad.ger, vivo = () => cad.on && g === cad.ger, de = cad.ab, ir = alvo > de, F = (ab, q) => cadFolha(cadPag(ab, q), q);
  await cadPintar(ir ? { F: F(de, 'D'), V: F(alvo, 'E') } : { F: F(alvo, 'D'), V: F(de, 'E') }, null); if (!vivo()) return;
  cadManda({ vira: 'poe', ir }); await cadPintar(ir ? { D: F(alvo, 'D') } : { E: F(alvo, 'E') }); if (!vivo()) return;
  const p = cadEspera(); cadManda({ vira: cad.solto ? 'vai' : 'mouse', ir, rapido: !mouse || cad.solto }); cad.arrasta = !cad.solto;
  const k = await p; if (!vivo()) return;
  cad.arrasta = false; if (k === (ir ? 1 : 0)) cad.ab = alvo;
  await cadPintar(cadAqui()); if (!vivo()) return;
  cadManda({ vira: 'tira' }); cad.ocup = false; if (cad.repinta) { cad.repinta = false; cadAtual(); } cadGuia();
}
const cadIr = ch => { const i = cad.pags.findIndex(p => p.ch === ch); if (i >= 0) cadVirar(Math.floor(i / 2)); };
// ---------------------------------------------------------------- escrever
const cadT = () => $('cadT');
function cadEscrever(tipo, p, q, pos) {
  if (cad.edita && cad.edita.ch === p.ch) { cadT().setSelectionRange(pos, pos); cadSel(); return; }
  cadSair(); const d = tipo === 'nome' ? { txt: p.r.nome || '', jeitos: [0] } : cadAbre(tipo === 'notas' ? p.r.obs : p.r.txt);
  cad.edita = { tipo, ch: p.ch, r: p.r, q, l0: tipo === 'notas' ? 2 : 1, a: 0, b: 0, sujo: false, ...d }; cad.certeza = 0;
  const t = cadT(); t.value = d.txt; t.focus(); pos = Math.min(pos, d.txt.length); t.setSelectionRange(pos, pos); cadManda({ digita: true }); cadSel(); cadGuia();
}
let cadQuadro = 0;
function cadSel() {   // cursor ou texto mudou: redesenha no proximo quadro
  const e = cad.edita, t = cadT(); if (!e) return;
  e.a = t.selectionStart; e.b = t.selectionEnd; e.dir = t.selectionDirection === 'backward' ? 'a' : 'b';
  if (!cadQuadro) cadQuadro = requestAnimationFrame(() => { cadQuadro = 0; if (cad.edita && !cad.ocup) cadManda({ folha: JSON.stringify({ pinta: { [cad.edita.q]: cadFolha(cadPag(cad.ab, cad.edita.q), cad.edita.q) }, cur: cadCur() }) }); });
}
function cadMudou() {
  const e = cad.edita, t = cadT(); if (!e) return; let v = t.value.replace(/\r/g, '');
  if (e.tipo === 'nome') v = v.replace(/\n/g, ' ');
  const cheio = e.tipo === 'nome' ? [...v].length > cad.limite.nome : v.length > e.txt.length && (v.length - v.split('\n').length + 1 > cad.limite.texto || cfQuebra(v).length > cad.limite.linhas);
  if (cheio) { t.value = e.txt; t.setSelectionRange(e.a, e.b); return; }   // acabou a folha
  if (v !== t.value) { const p = t.selectionStart; t.value = v; t.setSelectionRange(p, p); }
  if (e.tipo !== 'nome') e.jeitos = cadJeitos(e.txt, v, e.jeitos);
  e.txt = v; e.sujo = true; clearTimeout(cad.tempo); cad.tempo = setTimeout(cadGuardar, 1500); cadSel();
}
function cadGuardar() {
  clearTimeout(cad.tempo); const e = cad.edita; if (!e || !e.sujo) return; e.sujo = false;
  if (e.tipo === 'nome') { e.r.nome = e.txt.trim(); return cadAcao({ acao: 'nome', id: e.r.id, txt: e.r.nome || '-' }); }
  const s = cadFecha(e); if (e.tipo === 'notas') { e.r.obs = s; cadAcao({ acao: 'texto', id: e.r.id, txt: s }); } else { e.r.txt = s; cadAcao({ acao: 'livre', id: e.r.id, txt: s }); }
}
function cadSair() {   // para de escrever
  if (!cad.edita) return; cadGuardar(); const e = cad.edita; cad.edita = null; cadT().blur(); cadManda({ digita: false }); if (e.tipo !== 'notas') cadMontar(); cadAtual(); cadGuia();
}
function cadJeito(bit) {   // F2 vermelho, F3 riscar: as linhas marcadas
  const e = cad.edita; if (!e || e.tipo === 'nome') return;
  const a = e.txt.slice(0, e.a).split('\n').length - 1, b = e.txt.slice(0, e.b).split('\n').length - 1, tem = e.jeitos.slice(a, b + 1).every(x => x & bit);
  for (let i = a; i <= b; i++) e.jeitos[i] = tem ? e.jeitos[i] & ~bit : (e.jeitos[i] || 0) | bit;
  e.sujo = true; clearTimeout(cad.tempo); cad.tempo = setTimeout(cadGuardar, 1500); cadSel();
}
function cadSobe(d, shift) {   // seta para cima e para baixo pelas linhas da folha
  const e = cad.edita, ls = cfQuebra(e.txt), p = e.dir === 'a' ? e.a : e.b, c = cfCaret(ls, p), l = c.l + d, n = l < 0 ? 0 : l >= ls.length ? e.txt.length : cfPos(ls, l, c.x), fixo = e.dir === 'a' ? e.b : e.a;
  if (shift) cadT().setSelectionRange(Math.min(fixo, n), Math.max(fixo, n), n < fixo ? 'backward' : 'forward'); else cadT().setSelectionRange(n, n); cadSel();
}
// ---------------------------------------------------------------- o que cada coisa faz
function cadFazer(a, txt) {
  const p = cadPag(cad.ab, 'E'), n = cadNota(), livre = a === 'riscar' && !n ? (cad.mira === 'D' && cadPag(cad.ab, 'D').t === 'livre' ? cadPag(cad.ab, 'D') : p.t === 'livre' ? p : null) : null;
  if (cad.ocup || !(n || livre)) return; cadSair();
  if (a === 'copiar' && cad.folhas < 1) return;
  if (a === 'riscar') {
    if (!cad.certeza) { cad.certeza = 1; clearTimeout(cad.tc); cad.tc = setTimeout(() => { cad.certeza = 0; cadGuia(); }, 4000); return cadGuia(); }
    return cadArrancar(livre ? { acao: 'tirar', id: livre.r.id } : { acao: 'riscar', id: n.id });
  }
  cadAcao({ acao: a, id: n.id, txt: txt || '-' }); if (a === 'seguir') cadFim();
}
async function cadArrancar(d) {
  cad.ocup = true; cad.certeza = 0; const g = cad.ger; await cadPintar({ F: cadFolha(cadPag(cad.ab, 'D'), 'D'), V: CADNADA }, null); if (g !== cad.ger) return;
  const p = cadEspera(); cadManda({ vira: 'poe', ir: true }); cadManda({ vira: 'arranca' }); cadAcao(d); await p; if (g !== cad.ger) return; cadManda({ vira: 'tira' }); cad.ocup = false; cad.repinta = false; cadAtual(); cadGuia();
}
function cadFim() { if (!cad.on) return; cadSair(); const d = Math.max(0, cadLivre - Date.now()); cadManda({ sair: true, falta: d }); }
function cadGuia() {
  if (!cad.on || !cad.pronto) return; const n = cadNota(), k = cad.pad, e = cad.edita, g = [];
  if (e) { if (e.tipo !== 'nome') g.push(['F2', _T('Tinta vermelha')], ['F3', _T('Riscar a linha')]); g.push(['Esc', _T('Parar de escrever')]); }
  else {
    if (!k) g.push(['clique', cad.ab ? _T('Escrever') : _T('Abrir')]); if (cadUlt() > 0) g.push([k ? '▲▼' : 'A D', _T('Folhear')]);
    if (n) { g.push([k ? 'A' : 'Q', _T('Seguir')]); g.push([k ? 'X' : 'C', _T('Copiar ({0})', cad.folhas)]); if (!k && n.obs && cad.folhas > 0) g.push(['V', _T('Copiar com anotações')]); }
    if (!k && (n || cadPag(cad.ab, 'E').t === 'livre')) g.push(['Del', cad.certeza ? _T('De novo: arranca') : _T('Arrancar|folha')]); g.push([k ? 'B' : 'Esc', _T('Guardar')]);
  }
  labqMsg({ on: true, guia: g });
}
// ---------------------------------------------------------------- mensagens do client/lab_caderno.lua
function cadMsg(m) {
  if (m.ev) {
    if (m.ev === 'pintou') cadEsp[m.id]?.(); else if (m.ev === 'chegou') { const f = cadChega; cadChega = null; f?.(m.k); } else if (m.ev === 'telas') cad.telas = m;
    else if (m.ev === 'pronto' && cad.on) { const g = cad.ger; cadPintar(cadAqui(), null).then(() => { if (g !== cad.ger) return; cad.pronto = true; cadManda({ mostra: true }); cadGuia(); }); }
    return;
  }
  if (!m.on) { if (cad.on) { cadGuardar(); cad.edita = null; cadT().blur(); cad.on = cad.pronto = cad.ocup = false; cad.ger++; cadChega = null; $('caderno').hidden = true; labqMsg({ on: false }); } return; }
  const ch = cadPag(cad.ab, 'E').ch, e = cad.edita; cad.id = m.cad; cad.notas = Array.isArray(m.notas) ? m.notas : []; cad.livres = Array.isArray(m.livres) ? m.livres : []; cad.folhas = m.folhas || 0;
  if (m.abriu) { cad.on = true; cad.pronto = cad.ocup = false; cad.edita = null; cad.ab = 0; cad.pad = !!m.pad; cad.telas = null; cad.certeza = 0; cad.ger++; if (m.limite) cad.limite = m.limite; $('caderno').hidden = false; cadMontar(); return; }
  if (e) { const r = (e.tipo === 'livre' ? cad.livres : cad.notas).find(x => x.id === e.r.id); if (r) { if (e.tipo === 'notas') r.obs = cadFecha(e); else if (e.tipo === 'livre') r.txt = cadFecha(e); e.r = r; } else { cad.edita = null; cadT().blur(); cadManda({ digita: false }); } }   // o que esta sendo escrito agora vale mais
  cadMontar(); const i = cad.pags.findIndex(p => p.ch === ch); cad.ab = Math.max(0, Math.min(cadUlt(), i >= 0 ? Math.floor(i / 2) : cad.ab));
  cadAtual().then(() => { if (m.ir) cadIr(`l${m.ir}`); }); cadGuia();
}
function cadPad(m) {
  if (!m.down) return; const c = m.cmd;
  if (c === 'b') return cadFim(); if (c === 'a') return cadFazer('seguir'); if (c === 'x') return m.rep ? null : cadFazer('copiar');
  cadVirar(cad.ab + (c === 'down' ? 1 : -1));
}
function cadAparelho(pad) { cad.pad = pad; cadGuia(); }
// ---------------------------------------------------------------- mouse: telas = onde cada folha caiu na tela (grade de pontos)
function cadTri(p, a, b, c) { const d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1]); const s = ((p[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (p[1] - a[1])) / d, t = ((b[0] - a[0]) * (p[1] - a[1]) - (p[0] - a[0]) * (b[1] - a[1])) / d; return s >= -.001 && t >= -.001 && s + t <= 1.001 ? [s, t] : null; }
function cadOnde(ev) {
  const T = cad.telas; if (!T) return null; const p = [ev.clientX / innerWidth, ev.clientY / innerHeight];
  const peca = n => { const q = T[n]; return q && (cadTri(p, q[0], q[1], q[2]) || cadTri(p, q[0], q[2], q[3])) ? { peca: n } : null; };
  const em = peca('postit') || peca('fita'); if (em) return em;
  for (const q of CADQ) for (let i = 0; i < T.nu - 1; i++) for (let j = 0; j < T.nv - 1; j++) {
    const k = (a, b) => T[q][a * T.nv + b], a = k(i, j), b = k(i + 1, j), c = k(i, j + 1), d = k(i + 1, j + 1); let r = cadTri(p, a, b, c), u, v;
    if (r) { u = i + r[0]; v = j + r[1]; } else if ((r = cadTri(p, d, c, b))) { u = i + 1 - r[0]; v = j + 1 - r[1]; } else continue;
    return { q, u: u / (T.nu - 1), v: v / (T.nv - 1) };   // u da esquerda para a direita, v de cima para baixo
  }
  return peca('folha');   // as folhas soltas ficam embaixo: so a beirada aparece
}
function cadAlvo(o) {   // o que ha debaixo do cursor
  if (!o || o.peca) return o; const p = cadPag(cad.ab, o.q), x = o.u * CF.W, y = o.v * CF.H, l = Math.ceil((y - CF.T0 - 14) / CF.LIN);
  if (o.q === 'D' && cad.ab < cadUlt() && (o.u > .955 || (o.u > .84 && o.v > .925))) return { vira: 1 };
  if (o.q === 'E' && cad.ab > 0 && o.u < .052) return { vira: -1 };
  if (p.t === 'indice') { const k = p.linhas[l]; return k && (k.ch || k.nova) ? { linha: k } : null; }
  if (p.t === 'receita') return l <= 0 ? { nome: p, q: o.q, x: x - CF.X[o.q] } : null;
  if (p.t === 'notas' || p.t === 'livre') return { texto: p, q: o.q, x: x - CF.X[o.q], l: l - (p.t === 'notas' ? 2 : 1) };
  return null;
}
function cadTexto(a) { const e = cad.edita, d = e && e.ch === a.texto.ch ? e.txt : cadAbre(a.texto.t === 'notas' ? a.texto.r.obs : a.texto.r.txt).txt, ls = cfQuebra(d); return a.l >= ls.length ? d.length : cfPos(ls, Math.max(0, a.l), a.x); }
$('caderno').addEventListener('mousedown', ev => {
  ev.preventDefault(); if (ev.button !== 0 || !cad.pronto || cad.ocup) return; const o = cadOnde(ev), a = cadAlvo(o); if (o && o.q) cad.mira = o.q;
  if (!a) return cadSair();
  if (a.peca === 'fita') return cadVirar(0);
  if (a.peca) { cadSair(); cad.leva = { n: a.peca, x: ev.clientX, y: ev.clientY }; cadManda({ pega: a.peca }); $('caderno').style.cursor = 'grabbing'; return; }
  if (a.vira) { cad.solto = false; return cadVirar(cad.ab + a.vira, true); }
  if (a.linha) return a.linha.nova ? cadAcao({ acao: 'nova', id: 1, txt: '-' }) : cadIr(a.linha.ch);
  if (a.nome) { const t = a.nome.r.nome || ''; let s = 0, i = 0; for (; i < t.length; i++) { const w = cfLetra(t[i], 112); if (s + w / 2 > a.x) break; s += w; } return cadEscrever('nome', a.nome, a.q, i); }
  const i = cadTexto(a); cadEscrever(a.texto.t, a.texto, a.q, i); cad.marca = i;
});
window.addEventListener('mousemove', ev => {
  if (!cad.on || !cad.pronto || cad.leva || cad.arrasta) return; const o = cadOnde(ev), a = cadAlvo(o); if (o && o.q) cad.mira = o.q;
  if (cad.marca != null && ev.buttons & 1) { if (a && a.texto && cad.edita && cad.edita.ch === a.texto.ch) { const i = cadTexto(a); cadT().setSelectionRange(Math.min(i, cad.marca), Math.max(i, cad.marca), i < cad.marca ? 'backward' : 'forward'); cadSel(); } return; }
  $('caderno').style.cursor = !a || cad.ocup ? 'default' : a.texto || a.nome ? 'text' : a.vira || a.peca === 'postit' || a.peca === 'folha' ? 'grab' : 'pointer';
});
window.addEventListener('mouseup', ev => {
  cad.marca = null; if (!cad.on) return;
  if (cad.leva) { const l = cad.leva, foi = Math.hypot(ev.clientX - l.x, ev.clientY - l.y) > innerHeight * .05 && !!cadNota(); cad.leva = null; $('caderno').style.cursor = 'default'; cadManda({ larga: foi }); if (foi) cadFazer(l.n === 'postit' ? 'seguir' : 'copiar', ev.shiftKey ? 'notas' : '-'); return; }
  if (cad.arrasta) { cad.arrasta = false; cadManda({ vira: 'solta' }); } else cad.solto = true;
});
window.addEventListener('wheel', ev => { if (cad.on && cad.pronto && !cad.edita) cadVirar(cad.ab + (ev.deltaY > 0 ? 1 : -1)); });
window.addEventListener('resize', () => { if (cad.on) cadManda({ telas: true }); });
cadT().addEventListener('input', cadMudou);
document.addEventListener('selectionchange', () => { const t = cadT(), e = cad.edita; if (e && (t.selectionStart !== e.a || t.selectionEnd !== e.b)) cadSel(); });
document.addEventListener('keydown', ev => {
  if (!cad.on) return; const e = cad.edita, k = ev.key;
  if (e) {
    if (k === 'Escape' || (k === 'Enter' && e.tipo === 'nome')) { ev.preventDefault(); cadSair(); } else if (k === 'F2' || k === 'F3') { ev.preventDefault(); cadJeito(k === 'F2' ? 1 : 2); }
    else if ((k === 'ArrowUp' || k === 'ArrowDown') && e.tipo !== 'nome') { ev.preventDefault(); cadSobe(k === 'ArrowUp' ? -1 : 1, ev.shiftKey); } else if (k === 'Tab') ev.preventDefault();
    return;
  }
  const t = k.toLowerCase(); if (k === 'Escape') return cadFim(); if (!cad.pronto || ev.repeat) return;
  if (t === 'd' || k === 'ArrowRight') cadVirar(cad.ab + 1); else if (t === 'a' || k === 'ArrowLeft') cadVirar(cad.ab - 1);
  else if (t === 'q') cadFazer('seguir'); else if (t === 'c') cadFazer('copiar'); else if (t === 'v') cadFazer('copiar', 'notas'); else if (k === 'Delete') cadFazer('riscar');
});
