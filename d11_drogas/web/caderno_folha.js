// d11_drogas: folha do caderno do cozinheiro (spec §26). Usado por caderno.html (desenha na textura do caderno 3D) e por caderno.js (sabe onde
// cada letra caiu, para o clique e o cursor). Medidas da folha: 1536 x 2172, linha a cada 90.
const CF = {
  W: 1536, H: 2172, LIN: 90, T0: 285, TAM: 70, X: { E: 105, D: 205 }, LARG: 1216, MAX: 18, LETRAS: 700,
  AZUL: '#161e4e', LAPIS: '#5c5854', VERM: '#9e1624', FONTE: "'Ink Free', 'Segoe Print', cursive",
  PLACA: { choque: '#f02279', claro: '#e98bb4', sujo: '#8a5460', azul: '#2f86d8', azulp: '#93bcd2', roxo: '#8a5cc8', dourado: '#ce8c12', marrom: '#74503a', neon: '#4cbe28' },
  ING: { rosa: '#d6286c', azul: '#1e5cc4', ambar: '#c07a14', neon: '#4cbe28', solvente: '#8a9ca0', k7: '#b0a88c' },
};
const cfMed = document.createElement('canvas').getContext('2d'), cfLarg = {};
function cfLetra(ch, tam) {   // largura de uma letra (sem kerning: a mesma conta para desenhar, quebrar linha e clicar)
  const k = tam + ch;
  if (cfLarg[k] === undefined) { cfMed.font = `${tam}px ${CF.FONTE}`; cfLarg[k] = cfMed.measureText(ch).width * 1.02; }
  return cfLarg[k];
}
const cfMedir = (t, tam) => { let s = 0; for (const c of t) s += cfLetra(c, tam); return s; };
// texto livre -> linhas escritas: [{ p: paragrafo, ini, fim, t }] (posicoes no texto inteiro)
function cfQuebra(txt, larg = CF.LARG) {
  const r = []; let base = 0;
  txt.split('\n').forEach((par, p) => {
    let ini = 0;
    for (;;) {
      let x = 0, i = ini, corte = -1;
      while (i < par.length) {
        const w = cfLetra(par[i], CF.TAM);
        if (x + w > larg && par[i] !== ' ') break;
        x += w; i++;
        if (par[i - 1] === ' ') corte = i;
      }
      if (i < par.length && corte > ini) i = corte;
      if (i <= ini && i < par.length) i = ini + 1;
      r.push({ p, ini: base + ini, fim: base + i, t: par.slice(ini, i) });
      ini = i;
      if (ini >= par.length) break;
    }
    base += par.length + 1;
  });
  return r;
}
function cfCaret(ls, pos) {   // posicao no texto -> { l, x }
  let l = 0; ls.forEach((q, i) => { if (q.ini <= pos) l = i; });
  return { l, x: cfMedir(ls[l].t.slice(0, pos - ls[l].ini), CF.TAM) };
}
function cfPos(ls, l, x) {   // linha e x -> posicao no texto
  const q = ls[Math.max(0, Math.min(ls.length - 1, l))]; let s = 0, i = 0;
  for (; i < q.t.length; i++) { const w = cfLetra(q.t[i], CF.TAM); if (s + w / 2 > x) break; s += w; }
  if (i === q.t.length && i && ls[ls.indexOf(q) + 1]?.p === q.p) i--;   // fim de linha quebrada: antes do espaco
  return q.ini + i;
}
// ---------------------------------------------------------------- desenho
const cfSorte = (a, b) => { const x = Math.sin(a * 127.1 + b * 311.7 + 7.3) * 43758.5453; return x - Math.floor(x); };
function cfEscreve(g, x, l, t, o = {}) {   // letra a letra: cada uma sai um pouco torta e com a tinta falhando
  const tam = o.tam || CF.TAM, s = o.s || 1; if (o.dir) x = o.dir - cfMedir(t, tam);
  const x0 = x, base = CF.T0 + l * CF.LIN - 7, inc = (cfSorte(s, 99) - .5) * .005;
  g.save(); g.globalCompositeOperation = 'multiply'; g.fillStyle = g.strokeStyle = o.cor || CF.AZUL; g.font = `${tam}px ${CF.FONTE}`; g.lineJoin = 'round'; g.lineWidth = (o.forte ?? 1) * 1.7;
  let i = 0;
  for (const ch of t) {
    if (ch !== ' ') {
      const a = cfSorte(s, i), b = cfSorte(i, s + 5), c = cfSorte(s + i, i * 3);
      g.save(); g.translate(x, base + (a - .5) * 5.5 + (x - x0) * inc); g.rotate((b - .5) * .085); g.globalAlpha = .80 + c * .16;
      g.fillText(ch, 0, 0); if (o.forte !== 0) g.strokeText(ch, 0, 0); g.restore();
    }
    x += cfLetra(ch, tam); i++;
  }
  const traco = (y, w, k) => { g.lineWidth = w; g.globalAlpha = .85; g.beginPath(); for (let j = 0; j <= 14; j++) g.lineTo(x0 - 8 + (x - x0 + 18) * j / 14, y + (cfSorte(s + k, j) - .5) * 5 - j * .4); g.stroke(); };
  if (o.risco) { traco(base - tam * .28, 4, 1); traco(base - tam * .28 + 9, 4, 2); }
  g.restore(); return x;
}
const cfTinta = document.createElement('canvas');
function cfMancha(g, im, x, y, w, h, cor) {   // im = quanto de tinta; a cor entra aqui
  if (!im) return;
  cfTinta.width = im.width; cfTinta.height = im.height; const q = cfTinta.getContext('2d'); q.drawImage(im, 0, 0); q.globalCompositeOperation = 'source-in'; q.fillStyle = cor; q.fillRect(0, 0, im.width, im.height);
  g.save(); g.globalCompositeOperation = 'multiply'; g.drawImage(cfTinta, x, y, w, h); g.restore();
}
function cfPingo(g, im, x, l, cor) { cfMancha(g, im, x - 53, CF.T0 + l * CF.LIN - 30 - 53, 106, 106, cor); }
// p = { t, s (semente), ... }: indice { linhas }, receita { r }, notas / livre { linhas, sel }, branca
function cfPagina(g, q, p, im) {
  const esq = q === 'E' || q === 'V', x0 = esq ? CF.X.E : CF.X.D, fim = CF.W - (esq ? 215 : 90), s = p.s || 1;
  g.setTransform(1, 0, 0, 1, 0, 0); g.globalCompositeOperation = 'source-over'; g.globalAlpha = 1;
  const pap = im[`papel_${esq ? 'e' : 'd'}${1 + s % 2}`]; if (pap) g.drawImage(pap, 0, 0, 768, 1086); else { g.fillStyle = '#f0e8d2'; g.fillRect(0, 0, 768, 1086); }
  g.setTransform(.5, 0, 0, .5, 0, 0);
  if (p.t === 'indice') {
    p.linhas.forEach((k, i) => {
      if (k.h) cfEscreve(g, x0, i, k.h, { tam: i ? 82 : 108, forte: 2, s: i + 3 });
      else if (k.v) cfEscreve(g, x0, i, k.v, { cor: CF.LAPIS, s: i + 3 });
      else if (k.nome !== undefined) {
        if (k.cor !== undefined) { cfPingo(g, im.mancha2, x0 + 32, i, CF.PLACA[k.cor] || '#b9b2a0'); }
        const x = cfEscreve(g, x0 + (k.cor !== undefined ? 90 : 0), i, k.nome, { tam: 72, s: k.id });
        g.fillStyle = CF.LAPIS; g.globalAlpha = .7; for (let u = x + 26, j = 0; u < fim - 100; u += 26, j++) { g.beginPath(); g.arc(u, CF.T0 + i * CF.LIN - 12 + (cfSorte(j, i) - .5) * 4, 2.8, 0, 7); g.fill(); } g.globalAlpha = 1;
        cfEscreve(g, 0, i, String(k.pag), { tam: 66, cor: CF.LAPIS, dir: fim, s: i + 40 });
      }
    });
  } else if (p.t === 'receita') {
    const r = p.r; let l = 2;
    cfEscreve(g, x0, 0, r.nome || (p.edita ? '' : _T('Sem nome')), { tam: 112, forte: r.nome ? 2 : 0, cor: r.nome ? CF.AZUL : CF.LAPIS, s }); cfEscreve(g, x0, 1, _T('lote {0}, {1}', r.lote, r.dia), { tam: 46, cor: CF.LAPIS, forte: 0, s: s + 1 });
    for (const a of r.gotas || []) { cfEscreve(g, x0, l, a[0], { s: s + l }); cfEscreve(g, 0, l, `${a[1]} ${a[1] === '1' ? _T('gota') : _T('gotas')}`, { dir: fim, forte: 2, s: s + l + 30 }); l++; }
    if (!(r.gotas || []).length) cfEscreve(g, x0, l++, _T('sem aditivo'), { cor: CF.LAPIS, s });
    l++;
    for (const a of r.ml || []) { cfPingo(g, im.mancha2, x0 + 27, l, CF.ING[a[0]] || '#8a9ca0'); cfEscreve(g, x0 + 75, l, a[1], { s: s + l }); cfEscreve(g, 0, l, `${a[2]} ml`, { dir: fim, forte: 2, s: s + l + 30 }); l++; }
    l++; cfEscreve(g, x0, l, _T('Destilar'), { s: s + l }); cfEscreve(g, 0, l, r.ferve, { dir: fim, forte: 2, s: s + l + 30 });
    const y = Math.max(l + 3.6, 13.6);
    if (r.res) { cfMancha(g, im[`mancha${1 + s % 3}`], 20, CF.T0 + y * CF.LIN - 300, 600, 600, CF.PLACA[r.placa] || '#999'); cfEscreve(g, 560, y - .6, 'saiu', { tam: 52, cor: CF.LAPIS, forte: 0, s }); cfEscreve(g, 560, y + .4, r.res, { tam: 90, forte: 2, s: s + 9 }); }
    else cfEscreve(g, x0, y, _T('ainda não sei que cor sai'), { cor: CF.LAPIS, s });
    if (r.papel) {
      const ty = CF.T0 + (y + 2.2) * CF.LIN - 40, w = r.papel.split(' '), ls = ['']; if (im.tira) g.drawImage(im.tira, 60, ty, 1160, 280); cfMancha(g, im.tira_m, 60, ty, 1160, 280, CF.ING[r.cor] || '#999');
      for (const k of w) { if (cfMedir(`${ls[ls.length - 1]}${k}`, 50) > 1150) ls.push(''); ls[ls.length - 1] += k + ' '; }
      ls.slice(0, 2).forEach((t, i) => cfEscreve(g, x0, y + 4.75 + i * .72, t, { tam: 50, cor: CF.LAPIS, forte: 0, s: s + i }));
    }
  } else if (p.t === 'notas' || p.t === 'livre') {
    const l0 = p.t === 'notas' ? 2 : 1;
    if (p.t === 'notas') cfEscreve(g, x0, 0, _T('Anotações'), { tam: 100, forte: 2, s: 12 });
    if (p.sel) { g.fillStyle = 'rgba(255,214,70,.5)'; g.globalCompositeOperation = 'multiply'; for (const k of p.sel) g.fillRect(x0 + k[1], CF.T0 + (l0 + k[0]) * CF.LIN - 74, Math.max(14, k[2] - k[1]), 86); g.globalCompositeOperation = 'source-over'; }
    if (!p.linhas.length && !p.edita) cfEscreve(g, x0, l0, _T('clique aqui para escrever'), { cor: '#a39b88', forte: 0, s });
    p.linhas.forEach((k, i) => { if (k.t.trim()) cfEscreve(g, x0, l0 + i, k.t.trimEnd(), { cor: k.j & 1 ? CF.VERM : CF.AZUL, forte: k.j & 1 ? 1.6 : 1, risco: k.j & 2, s: s + i * 7 }); });
  }
  if (p.n) cfEscreve(g, esq ? x0 : 0, 19.75, String(p.n), { tam: 44, cor: CF.LAPIS, forte: 0, dir: esq ? 0 : fim, s: p.n });
}
