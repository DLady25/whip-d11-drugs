'use strict';
// d11_drogas: cartao da planta / do varal (spec §14.1-14.2) e o modo inspecionar (§14.3).
// So mostra e manda o que o mouse fez; quem decide tudo e o servidor (via client/main.lua).
const $ = id => document.getElementById(id);
const esc = t => String(t ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const tempo = s => s <= 0 ? _T('agora') : (s < 60 ? `${s} s` : (s < 3600 ? `${Math.ceil(s / 60)} min` : `${Math.floor(s / 3600)} h ${Math.ceil((s % 3600) / 60)} min`));
const pct = v => Math.max(0, Math.min(100, Math.round(v || 0)));
const SOLO = { bom: [_T('Solo bom'), 'bom'], medio: [_T('Solo médio'), ''], fraco: [_T('Solo fraco'), 'aviso'], nenhum: [_T('Sem terra: use um vaso'), 'ruim'] };
const LUZ = { sol: _T('Sol'), escuro: _T('Sem luz'), lampada: _T('Luz UV') };
const PROBLEMA = { semluz: _T('Murchando'), seca: _T('Sem água'), encharcado: _T('Água demais'), praga: _T('Praga') };
// cores das cepas (as 5 usam natur, maroon, sunny, blue, romance)
const COR = { natur: '#7da23c', maroon: '#8a2b3f', sunny: '#e9a321', blue: '#3c7bd6', romance: '#c0457a', green: '#3fa34d',
  purple: '#7b4bc4', navy: '#24407a', cyan: '#2bb5c9', sea: '#2e9e8a', red: '#cc3b32', yellow: '#e6c72f' };

// ------------------------------------------------------------------ cartao
// linha de medidor: nome, barra com a faixa boa marcada, numero
function medidor(nome, v, lo, hi, desligado) {
  const cls = desligado ? 'desl' : (v < lo * 0.5 || v > hi + 10 ? 'ruim' : (v < lo || v > hi ? 'baixo' : ''));
  return `<div class="med ${cls}"><span>${nome}</span>
    <div class="trk">${desligado ? '' : `<div class="ideal" style="left:${lo}%;width:${hi - lo}%"></div>`}<i class="${cls}" style="width:${pct(v)}%"></i></div>
    <b>${pct(v)}%</b></div>`;
}
const tag = (t, c) => `<span class="tag ${c || ''}">${esc(t)}</span>`;

// icones de agua e luz no topo do cartao da planta (spec §23.3)
const SVG = {
  gota: '<svg viewBox="0 0 24 24"><path stroke-width="0" d="M12 2.5C9 7 5.5 10.6 5.5 14.6a6.5 6.5 0 0 0 13 0C18.5 10.6 15 7 12 2.5z"/></svg>',
  sol: '<svg viewBox="0 0 24 24"><circle stroke-width="0" cx="12" cy="12" r="4.6"/><path d="M12 1.8v3.4M12 18.8v3.4M1.8 12h3.4M18.8 12h3.4M4.8 4.8l2.4 2.4M16.8 16.8l2.4 2.4M4.8 19.2l2.4-2.4M16.8 7.2l2.4-2.4" fill="none" stroke-width="2.2" stroke-linecap="round"/></svg>',
  uv: '<svg viewBox="0 0 24 24"><path d="M9 18h6M10 21h4" fill="none" stroke-width="2" stroke-linecap="round"/><path stroke-width="0" d="M12 2.5a6.5 6.5 0 0 0-3.8 11.8c.6.5 1 1.2 1 2V16h5.6v-.2c0-.8.4-1.5 1-2A6.5 6.5 0 0 0 12 2.5z"/></svg>',
};
function icones(d) {
  const agua = d.agua2 === 'ok' ? ['ok', _T('Irrigada')] : d.agua2 === 'vazio' ? ['ruim', _T('Reservatório vazio')] : ['desl', _T('Sem irrigação')];
  const luz = d.luz === 'sol' ? ['sol', 'sol', _T('Sol')] : d.luz === 'lampada' ? ['uv', 'uv', _T('Luz UV')] : ['desl', 'sol', _T('Sem luz')];
  return `<div class="icos"><span class="ico agua ${agua[0]}">${SVG.gota}${agua[1]}</span>`
    + `<span class="ico ${luz[0]}">${SVG[luz[1]]}${luz[2]}</span></div>`;
}

// genetica (spec §23.6): as 6 letras e o que elas somam
const GENE = [['vel', _T('Crescimento'), '%', 1], ['buds', _T('Buds'), '%', 1], ['agua', _T('Sede'), '%', -1], ['praga', _T('Praga'), '%', -1], ['q', _T('Qualidade'), '', 1]];
function genetica(g) {
  if (!g) return '';
  const soma = GENE.filter(x => g.soma[x[0]]).map(([k, nome, u, bom]) => {
    const v = g.soma[k];
    return `<span class="${v * bom > 0 ? 'mais' : 'menos'}">${nome} <b>${v > 0 ? '+' : '−'}${Math.abs(v)}${u}</b></span>`;
  }).join('');
  return `<div class="gen"><div class="letras">${[...g.letras].map(l => `<i class="g${esc(l)}">${esc(l)}</i>`).join('')}</div><div class="soma">${soma}</div></div>`;
}

function cabecalho(cor, titulo, sub) {
  $('cor').style.background = COR[cor] || COR.natur;
  $('titulo').textContent = titulo;
  $('sub').innerHTML = sub;
}

// Cartao da planta: nome e nota, fase com o tempo, agua e adubo, etiquetas. Sem frases de dica (pedido do D11).
function planta(d) {
  const morta = d.estado === 'morta';
  cabecalho(d.cor, d.cepa, morta ? '' : `<span class="selo ${esc(d.qNome)}">${esc(d.qNome)} ${d.q}</span>`);
  let dir = '';
  if (morta) dir = '';
  else if (d.parada) dir = 'parada';
  else if (d.crescendo) dir = tempo(d.falta);
  else if (d.pronta) dir = d.ponto === 'ponto' ? _T('no ponto · {0}', tempo(d.pontoN)) : _T('passou · −{0}', d.pontoN);
  const nome = morta ? _T('Morta') : (d.pronta ? _T('Pronta') : d.faseNome);
  let h = (morta ? '' : icones(d)) + `<div class="fase ${morta ? 'morta' : (d.pronta ? 'pronta' : '')}"><strong>${esc(nome)}</strong><span>${esc(dir)}</span></div>`;
  h += '<div class="passos">' + [1, 2, 3, 4, 5].map(k => {
    const w = k < d.estagio ? 100 : (k === d.estagio ? (d.crescendo ? pct(d.faseProg) : 100) : 0);
    return `<i><u style="width:${w}%"></u></i>`;
  }).join('') + '</div>';
  if (!morta) {
    h += medidor(_T('Água'), d.agua, 30, d.encharca || 90, false);
    h += medidor(_T('Fertilizante'), d.adubo, 30, 100, !d.aduboServe);
    h += genetica(d.gen);
  }
  const t = [];
  if (!morta && PROBLEMA[d.sinal]) t.push(tag(PROBLEMA[d.sinal], d.estado === 'grave' ? 'ruim' : 'aviso'));
  if (d.sexo === 'M') t.push(tag(_T('♂ Macho'), 'aviso')); else if (d.sexo === 'F') t.push(tag(_T('♀ Fêmea')));
  if (d.terreno === 'vaso') t.push(tag(_T('Vaso'))); else t.push(d.adubada ? tag(_T('Terra adubada'), 'bom') : tag(...SOLO[d.solo]));
  if (morta) t.push(tag(LUZ[d.luz] || d.luz));
  if (d.estufa) t.push(tag(_T('Na estufa')));
  if (d.ar) t.push(d.ar === 'seco' ? tag(_T('Ar seco'), 'bom') : tag(_T('Ar úmido'), 'aviso'));
  if (d.poda === 1) t.push(tag(_T('Podada'), 'bom')); else if (d.poda === 0) t.push(tag(_T('Poda errada'), 'aviso'));
  if (d.topo) t.push(tag(_T('Ponta cortada'), 'bom'));
  if (d.desf !== false && d.desf !== undefined) t.push(tag(_T('Desfolhada'), d.desf > 0 ? 'bom' : 'aviso'));
  if (d.pol) t.push(tag(_T('Polinizada'), 'aviso'));
  if (d.queimou) t.push(tag(_T('Folha queimada'), 'aviso'));
  if (d.galhosFaltam) t.push(tag(_T('{0} galho(s)', d.galhosFaltam), 'bom'));
  $('corpo').innerHTML = h + `<div class="tags">${t.join('')}</div>`;
}

// lampada, aspersor e reservatorio (spec §15)
function equip(d) {
  if (d.eq === 'prensa') {
    cabecalho(null, d.nome, '');
    $('cor').style.background = '#b3372f';
    $('corpo').innerHTML = `<div class="tags">${tag(_T('{0} buds da mesma cepa = 1 tijolo', d.buds))}${d.usando ? tag(_T('Em uso'), 'aviso') : ''}</div>`;
    return;
  }
  if (d.eq === 'separador') {   // spec §23.11
    cabecalho(null, d.nome, '');
    $('cor').style.background = '#48586a';
    $('corpo').innerHTML = `<div class="med"><span>${_T('Bandeja')}</span><div class="trk"><i style="width:${pct(d.tem / d.cabe * 100)}%"></i></div><b>${d.tem}</b></div>` +
      `<div class="tags">${tag(_T('Até {0} galhos secos por vez', d.buds))}${d.tem >= d.cabe ? tag(_T('Bandeja cheia'), 'aviso') : ''}${d.usando ? tag(_T('Em uso'), 'aviso') : ''}</div>`;
    return;
  }
  if (String(d.eq).startsWith('bandeja_')) {   // spec §23.8.0
    cabecalho(null, d.nome, '');
    $('cor').style.background = '#7da23c';
    $('corpo').innerHTML = `<div class="tags">${tag(_T('Baseados e saquinhos'))}${tag(_T('Até {0} buds por vez', d.leva))}${d.usando ? tag(_T('Em uso'), 'aviso') : ''}</div>`;
    return;
  }
  if (d.eq === 'vaso') {   // spec §23.1: vaso vazio, pronto para a semente
    cabecalho(null, d.nome, '');
    $('cor').style.background = '#8a5a3b';
    $('corpo').innerHTML = `<div class="tags">${tag(d.ocupado ? _T('Com planta') : _T('Vazio'), d.ocupado ? 'bom' : '')}${d.naEstufa ? tag(_T('Na estufa')) : ''}</div>`;
    return;
  }
  if (String(d.eq).startsWith('lab_')) {   // lab da Bala Gato (SPEC-DROGAS-NIVEL2-LAB §13)
    const etapa = { lab_balanca: _T('1. Pesar o pó e pingar aditivos'), lab_kit: _T('2. Medir e misturar'), lab_chapa: _T('3. Destilar a mistura'), lab_forma: _T('4. Assentar, quebrar e embalar'), lab_exaustor: _T('Corta o cheiro do fogareiro e da forma') }[d.eq] || '';
    cabecalho(null, d.nome, '');
    $('cor').style.background = '#9b4fd1';
    let t = tag(etapa);
    if (d.eq === 'lab_forma') {
      if (d.forma === 'calda') t += tag(_T('Assentando · {0} min {1} s', Math.floor(d.falta / 60), String(d.falta % 60).padStart(2, '0')), 'aviso');
      else if (d.forma === 'pronta') t += tag(_T('Placa pronta'), 'bom');
      else if (d.forma === 'cristais') t += tag(_T('Cristais na bandeja'), 'bom');
      else t += tag(_T('Vazia'));
      if (d.lote) t += tag(_T('Lote {0}', d.lote));
    }
    if (d.dz) {   // fogareiro (spec §28)
      const z = d.dz;
      t += z.on ? tag(_T('Aceso · {0} °C', z.temp), 'bom') : tag(_T('Apagado'));
      if (z.pr !== false) t += tag(_T('Destilado: {0}%', z.pr), 'bom');
      if (z.m) t += tag(_T('Destilado pronto'), 'bom');
      t += z.gas === false ? tag(_T('Sem botijão'), 'aviso') : tag(_T('Gás: {0}%', z.gas), z.gas < 20 ? 'aviso' : '');
      const f = Array.isArray(z.falta) ? z.falta : [];
      if (f.length) t += tag(_T('Falta: {0}', f.map(esc).join(', ')), 'aviso');
    }
    if (d.eq === 'lab_exaustor') {
      t += d.on ? tag(_T('Ligado'), 'bom') : tag(_T('Desligado'), 'aviso');
      t += d.filtro > 0 ? tag(_T('Filtro: {0} leva(s)', d.filtro), 'bom') : tag(_T('Sem filtro'), 'aviso');
      t += d.janela ? tag(_T('Duto na janela'), 'bom') : d.ponta ? tag(_T('Duto no lugar'), 'bom') : d.levando ? tag(_T('Duto na mão'), 'aviso') : tag(_T('Duto guardado'));
    }
    $('corpo').innerHTML = `<div class="tags">${t}${d.usando ? tag(_T('Em uso'), 'aviso') : ''}</div>`;
    return;
  }
  if (d.cog) {   // cogumelos (SPEC-DROGAS-COGUMELOS §8)
    if (d.cog === 'prat' || d.cog === 'cant' || d.cog === 'sec') return pratCartao(d);
    cabecalho(null, d.nome, d.cog === 'vent' ? `<span class="selo ${d.ligado ? 'Top' : 'Comum'}">${d.ligado ? _T('Ligado') : _T('Desligado')}</span>` : '');
    $('cor').style.background = '#7d8fb3';
    let t = '';
    if (d.cog === 'vent') t += tag(_T('Seca mais rápido a secadora na frente dele'));
    if (d.cog === 'trit') t += tag(_T('Até {0} cogumelos secos por vez', d.buds)) + tag(_T('1 seco = 1 de pó')) + (d.usando ? tag(_T('Em uso'), 'aviso') : '');
    $('corpo').innerHTML = `<div class="tags">${t}</div>`;
    return;
  }
  if (d.eq === 'resina') {
    cabecalho(null, d.nome, '');
    $('cor').style.background = '#d98a1f';
    $('corpo').innerHTML = `<div class="tags">${tag(_T('{0} buds curados, Boa ou Top = até 2 g', d.buds))}${d.usando ? tag(_T('Em uso'), 'aviso') : ''}</div>`;
    return;
  }
  const liga = d.eq === 'tanque' || d.vagas ? '' : `<span class="selo ${d.ativo ? 'Top' : 'Comum'}">${d.ligado ? _T('Ligado') : _T('Desligado')}</span>`;
  cabecalho(null, d.nome, liga);
  $('cor').style.background = d.eq === 'lampada' || d.vagas ? '#a855f7' : '#3c9bd6';
  let h = '';
  if (d.eq === 'tanque' || d.tanque) {
    const v = d.litros / d.cap * 100, c = v < 10 ? 'ruim' : (v < 25 ? 'baixo' : '');
    h += `<div class="med ${c}"><span>${_T('Água')}</span><div class="trk"><i class="${c}" style="width:${pct(v)}%"></i></div><b>${d.litros} L</b></div>`;
  }
  const t = [];
  if (d.vagas) t.push(tag(_T('{0} de {1} vaso(s)', d.plantas, d.vagas), d.plantas ? 'bom' : 'aviso'), tag(d.ligado ? _T('Luz UV ligada') : _T('Luz UV desligada'), d.ligado ? 'bom' : 'ruim'));
  else t.push(tag(_T('{0} planta(s)', d.plantas), d.plantas ? 'bom' : (d.varais ? '' : 'aviso')));
  if (d.eq === 'desum') t.push(tag(_T('{0} varal(is)', d.varais), d.varais ? 'bom' : ''));
  if (d.eq === 'tanque') t.push(tag(d.mangs ? _T('{0} {1} · {2}% em uso', d.mangs, d.mangs > 1 ? _T('mangueiras') : _T('mangueira'), d.uso) : _T('Sem mangueira'), d.uso >= 100 || !d.mangs ? 'aviso' : 'bom'));
  if (d.enche) t.unshift(tag(d.enche === 2 ? _T('Enchendo pela mangueira') : _T('Mangueira de abastecimento puxada'), d.enche === 2 ? 'bom' : 'aviso'));
  if (d.vagas && d.semIrr) t.push(tag(_T('Sem irrigador')));
  if (d.vagas && d.tanque) t.push(tag(_T('Irrigada'), d.litros < 2 ? '' : 'bom'));
  if (d.raio) t.push(tag(_T('alcance {0} m', String(d.raio).replace('.', _T(',')))));
  if (d.eq === 'aspersor' && !d.tanque) t.push(tag(_T('Sem mangueira'), 'ruim'));
  else if ((d.eq === 'tanque' || d.tanque) && d.litros < 2) t.push(tag(_T('Sem água'), 'ruim'));
  $('corpo').innerHTML = h + `<div class="tags">${t.join('')}</div>`;
}

function varal(d) {
  cabecalho(null, _T('Cavalete de secagem'), d.coberto ? (d.desum ? _T('coberto · desumidificador') : _T('coberto')) : _T('ao ar livre'));
  $('cor').style.background = '#a27a4c';
  const g = d.ganchos.filter(Boolean);
  const nVirar = g.filter(x => ['virar', 'sinais', 'grave'].includes(x.estado)).length;
  const nSeco = g.filter(x => ['seco', 'ressecando'].includes(x.estado)).length;
  const prox = g.filter(x => x.falta).map(x => x.falta).sort((a, b) => a - b)[0];
  let h = '<div class="resumo">';
  h += `<div>${_T('<b>{0}/{1}</b>galhos', g.length, d.ganchos.length)}</div>`;
  h += `<div class="${nVirar ? 'atencao' : ''}">${_T('<b>{0}</b>virar', nVirar)}</div>`;
  h += `<div class="${nSeco ? 'atencao' : ''}">${_T('<b>{0}</b>secos', nSeco)}</div>`;
  h += `<div>${_T('<b>{0}</b>próximo', prox ? esc(tempo(prox)) : '—')}</div></div>`;
  cav.dados = d;
  if (cav.on) {   // uma coluna por haste, a do lado do jogador primeiro
    const m = d.ganchos.length / 2, col = (k, t) => `<div class="ganchos"><h4>${t}</h4>${d.ganchos.slice(k * m, k * m + m).map((x, i) => linhaCav(x, k * m + i + 1)).join('')}</div>`;
    h += `<div class="hastes">${col(cav.perto - 1, _T('Haste da frente'))}${col(2 - cav.perto, _T('Haste de trás'))}</div>`;
  } else if (g.length) h += `<div class="minis">${d.ganchos.map((x, i) => x ? linhaMini(x, i + 1) : '').join('')}</div>`;
  h += `<div class="tempo"><span>${_T('Secagem')}</span><span>${_T('<b>{0} min</b> por galho', Math.round(d.tempo / 60))}</span></div>`;
  $('corpo').innerHTML = h;
  marcar();
  if (cav.on && cav.pad && !cav.linha) { cav.linha = cavOrdem()[0] || 0; avisar(); }
  if (cav.on && cav.alvo) desenharLista();
}
function linhaMini(x, n) {   // cartao de longe: so cepa e quanto falta
  return `<div class="mini ${esc(x.estado)}"><i class="cor" style="background:${COR[x.cor] || COR.natur}"></i><span>${esc(x.cepa)}</span><b>${x.falta ? esc(tempo(x.falta)) : esc(x.nome)}</b><u style="width:${pct(x.pct)}%"></u></div>`;
}
function linhaGancho(x, n, botoes) {
  return `<div class="gancho ${esc(x.estado)}" data-n="${n}"><span class="n">${n}</span>
    <div class="meio"><strong><i class="cor" style="background:${COR[x.cor] || COR.natur}"></i>${esc(x.cepa)}${x.sem ? _T(' · sementes') : ''}</strong>
    <div class="trk"><i class="${['sinais', 'grave', 'mofado', 'ressecando'].includes(x.estado) ? 'baixo' : ''}" style="width:${pct(x.pct)}%"></i></div></div>
    <div class="dir">${esc(x.nome)}${x.falta ? ' · ' + esc(tempo(x.falta)) : ''}<br>${x.virado ? `<span class="virado"> ${_T('✓ virado')}</span> ` : ''}<span class="selo ${esc(x.q)}">${esc(x.q)} ${x.qn}</span></div>${botoes || ''}</div>`;
}

// ------------------------------------------------------------------ cavalete com o mouse: cada linha e um gancho
const cav = { on: false, sel: 0, alvo: 0, lista: [], dados: null, certeza: 0, prova: 0, linha: 0, painel: false, perto: 1, pad: false, fi: 0 };
const RES = window.GetParentResourceName ? GetParentResourceName() : 'd11_drogas';
const post = d => fetch(`https://${RES}/cav`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(d) }).catch(() => {});
const VIRAR = ['virar', 'sinais', 'grave'], PRONTO = ['seco', 'ressecando', 'mofado'];

function linhaCav(x, n) {
  if (!x) return `<div class="gancho vazio clica${cav.alvo === n ? ' alvo' : ''}" data-n="${n}"><span class="n">${n}</span><span>${cav.alvo === n ? _T('Escolha na lista') : _T('Pendurar galho')}</span></div>`;
  let b = '';
  if (VIRAR.includes(x.estado)) b += `<button data-a="virar" class="forte">${_T('Virar')}</button>`;
  if (PRONTO.includes(x.estado)) b += `<button data-a="tirar" class="forte">${x.estado === 'mofado' ? _T('Jogar fora') : _T('Tirar seco')}</button>`;
  else b += cav.certeza === n ? `<button data-a="verde" class="perigo">${_T('Perde tudo. Tirar?')}</button>` : `<button data-a="certeza">${_T('Tirar verde')}</button>`;
  return linhaGancho(x, n, `<div class="bts">${b}</div>`);
}
function marcar() {
  document.querySelectorAll('.gancho[data-n]').forEach(x => x.classList.toggle('sel', cav.on && +x.dataset.n === cav.sel));
}
const vazioDepois = n => {   // proximo gancho vazio, dando a volta
  const g = cav.dados ? cav.dados.ganchos : [];
  for (let k = 1; k <= g.length; k++) { const i = (n - 1 + k) % g.length; if (!g[i]) return i + 1; }
  return 0;
};
function escolher(n) {   // abre a lista para o gancho n (0 fecha)
  cav.alvo = n; cav.prova = 0;
  if (cav.pad && n) cav.linha = n;   // no controle o foco acompanha o gancho da vez
  $('lista').hidden = !n;
  if (cav.dados) varal(cav.dados);
  avisar();
}
function desenharLista() {
  const foco = cav.pad && cav.lista.length ? cav.lista[cav.fi = Math.min(cav.fi, cav.lista.length - 1)].qual : 0;
  if (cav.pad) cav.prova = foco;
  $('listaT').textContent = _T('Gancho {0}', cav.alvo);
  $('listaC').innerHTML = cav.lista.length ? cav.lista.map(x => `<div class="galho${x.qual === foco ? ' foco' : ''}" data-q="${x.qual}"><i class="cor" style="background:${COR[x.cor] || COR.natur}"></i>
    <strong>${esc(x.cepa)}${x.sem ? `<small>${_T('com sementes')}</small>` : ''}</strong><span class="selo ${esc(x.qNome)}">${esc(x.qNome)} ${x.q}</span><b>${x.qtd}×</b></div>`).join('')
    : `<div class="nada">${_T('Você não tem galho fresco. Colha uma planta pronta.')}</div>`;
  if (foco) $('listaC').querySelector('.foco')?.scrollIntoView({ block: 'nearest' });
}
// controle no cavalete: o direcional anda nos ganchos ou, com a lista aberta, nos galhos
const cavOrdem = () => [...document.querySelectorAll('#corpo .gancho[data-n]')].map(x => +x.dataset.n);
function cavAparelho(pad) {
  cav.pad = pad; cav.painel = pad; cav.prova = 0;
  cav.linha = pad ? cav.alvo || cav.sel || cavOrdem()[0] || 0 : 0;
  $('ajuda').innerHTML = pad ? `<div class="fraco">${teclas(_T('{dpad} escolhe · {a} pendura, vira ou tira · {x} tira verde'))}</div><div class="fraco">${teclas(_T('{rs} gira · {lt} {rt} aproxima · {b} volta'))}</div>`
    : `<div class="fraco">${_T('<kbd>W</kbd><kbd>S</kbd> sobe e desce · <kbd>A</kbd><kbd>D</kbd> gira · roda aproxima · <kbd>Esc</kbd> sai')}</div>`;
  if (cav.alvo) desenharLista();
  avisar();
}
function cavPad(m) {
  if (!m.down || !cav.dados) return;
  const c = m.cmd, anda = c === 'up' ? -1 : c === 'down' ? 1 : 0;
  if (cav.alvo) {
    if (c === 'b') return escolher(0);
    if (anda) { cav.fi = Math.max(0, Math.min(cav.lista.length - 1, cav.fi + anda)); desenharLista(); return avisar(); }
    if (c === 'a' && cav.prova) pendurar(cav.prova);
    return;
  }
  if (c === 'b') return post({ sair: true });
  if (anda) {
    const o = cavOrdem(), i = o.indexOf(cav.linha);
    cav.linha = o[i < 0 ? 0 : Math.max(0, Math.min(o.length - 1, i + anda))] || 0;
    if (cav.certeza) { cav.certeza = 0; varal(cav.dados); }
    $('corpo').querySelector(`.gancho[data-n="${cav.linha}"]`)?.scrollIntoView({ block: 'nearest' });
    return avisar();
  }
  const x = cav.dados.ganchos[cav.linha - 1];
  if (c === 'a' && cav.linha) usar(cav.linha);
  else if (c === 'x' && x && !PRONTO.includes(x.estado)) usar(cav.linha, cav.certeza === cav.linha ? 'verde' : 'certeza');
}
let ultimo = '';
function avisar() {   // onde o mouse esta: o jogo destaca o galho em 3D
  const d = { painel: cav.painel, linha: cav.linha || null, alvo: cav.alvo || null, prova: cav.prova || null };
  const k = JSON.stringify(d);
  if (k !== ultimo) { ultimo = k; post(d); }
}
function usar(n, a) {
  const x = cav.dados && cav.dados.ganchos[n - 1];
  if (!x) return escolher(cav.alvo === n ? 0 : n);
  if (a === 'certeza') { cav.certeza = n; return varal(cav.dados); }
  cav.certeza = 0;
  if (a === 'verde') a = 'tirar';
  else if (!a) a = VIRAR.includes(x.estado) ? 'virar' : (PRONTO.includes(x.estado) ? 'tirar' : '');
  if (a) post({ n, acao: a }); else varal(cav.dados);
}
function pendurar(qual) {
  const x = cav.lista.find(g => g.qual === qual), n = cav.alvo;
  if (!x || !n || !cav.dados || cav.dados.ganchos[n - 1]) return;
  post({ n, acao: 'pendurar', qual });
  // mostra ja e pula para o proximo vazio: encher o cavalete e so ir clicando nos galhos
  cav.dados.ganchos[n - 1] = { cepa: x.cepa, cor: x.cor, estado: 'secando', nome: _T('Secando'), falta: cav.dados.tempo, q: x.qNome, qn: x.q, pct: 0, sem: x.sem };
  if (--x.qtd <= 0) cav.lista = cav.lista.filter(g => g !== x);
  escolher(vazioDepois(n));
}
function cavMsg(m) {
  if (m.abriu) Object.assign(cav, { sel: 0, alvo: 0, lista: [], certeza: 0, prova: 0, linha: 0, painel: false, perto: m.perto || 1, fi: 0 });
  if (m.on !== cav.on) {
    cav.on = m.on;
    $('insp').hidden = !m.on;
    $('lista').hidden = true;
    $('card').classList.toggle('cav', m.on);
    $('insp').classList.toggle('cav', m.on);   // a legenda vai para o lado livre do painel
    if (!m.on) { ultimo = ''; cav.pad = false; }
    if (cav.dados && !m.abriu) varal(cav.dados);
    if (m.on) cavAparelho(!!m.pad);
  }
  if (m.lista) { cav.lista = m.lista; if (cav.alvo) { desenharLista(); if (cav.pad) avisar(); } }
  if (m.sel !== undefined) { cav.sel = m.sel; marcar(); }
}
document.addEventListener('mousemove', e => {
  if (!cav.on) return;
  const l = e.target.closest('.gancho[data-n]'), g = e.target.closest('.galho[data-q]');
  cav.painel = !!e.target.closest('.card');
  cav.linha = l ? +l.dataset.n : 0;
  cav.prova = g ? +g.dataset.q : 0;
  avisar();
});
// mousedown e nao click: o painel se redesenha no meio do clique
document.addEventListener('mousedown', e => {
  if (!cav.on || e.button !== 0) return;
  const l = e.target.closest('.gancho[data-n]'), g = e.target.closest('.galho[data-q]'), b = e.target.closest('button');
  if (e.target.closest('#listaX')) return escolher(0);
  if (g) return pendurar(+g.dataset.q);
  if (l) { if (b || !(cav.dados.ganchos[+l.dataset.n - 1])) usar(+l.dataset.n, b && b.dataset.a); return; }
  if (!e.target.closest('.card') && cav.sel) usar(cav.sel);   // clicou no galho/gancho em 3D
});
document.addEventListener('keydown', e => {
  if (!cav.on || (e.key !== 'Escape' && e.key !== 'Backspace')) return;
  if (cav.alvo) escolher(0); else post({ sair: true });
});

// ------------------------------------------------------------------ cogumelos (SPEC-DROGAS-COGUMELOS §8 e §23): como o cavalete
// PRATELEIRA DE ACO: um quadro por vaga, so para o saco fecundado descansar. Vaga vazia abre a lista dos sacos; ocupada tem Tirar e Ver de perto.
// PRATELEIRA DE CANTEIROS: um quadro por andar (de cima para baixo) com um botao so, Puxar o andar. Com o andar puxado o cartao fica
// pequeno e so informa: a mao mexe no mundo (client/cog_cena.lua). O numero da umidade nao aparece aqui: so em cima do medidor espetado.
const prat = { on: false, dados: null, lista: [], alvo: 0, det: 0, sel: 0, linha: 0, painel: false, pad: false, fi: 0, cant: false, sec: false, modo: '', certeza: false, acom: null };
const pratPost = d => fetch(`https://${RES}/prat`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(d) }).catch(() => {});
const PRAT_NIVEL = [_T('Nível de baixo'), _T('Nível do meio'), _T('Nível de cima')];
const CANT_ANDAR = [_T('Andar de baixo'), _T('Andar do meio'), _T('Andar de cima')];
const PRAT_DICA = { cedo: _T('Ainda cedo: deixe descansar.'), bom: _T('No ponto: hora de levar para o canteiro.'), tarde: _T('Passando do ponto: use logo.'), passou: _T('Velho: a cada minuto vale menos.'),
  lixo: _T('Perdido: não serve mais.'), ruim: _T('Contaminado: jogue fora.') };
const pratCor = x => !x || x.vazia ? '' : x.t === 'saco' ? ({ bom: 'seco', tarde: 'sinais', passou: 'sinais', lixo: 'grave', ruim: 'grave' }[x.estado] || '')
  : (x.estado === 'grave' || x.estado === 'perdida' ? 'grave' : x.estado === 'sinais' ? 'sinais' : x.est >= 4 ? 'seco' : '');
const pratNaLista = x => prat.modo === 'fresco' ? x.t === 'fresco' : x.t === 'saco';   // o que a lista mostra: frescos na secadora, sacos no resto
const PRAT_COR = { lua: '#b9d4f0', roxo: '#9a6fd0', prata: '#c9ced3', mortis: '#7fa37a', brasa: '#e07a3c', calice: '#4f9bd9' };
const pratBola = x => x && x.var && PRAT_COR[x.var] ? `<i class="cor" style="background:${PRAT_COR[x.var]}"></i>` : '';
// uma vaga da prateleira de aco = um quadro, como o gancho do cavalete. Clicar no quadro (fora dos botoes): vazia abre a lista; saco mostra de perto.
function pratLinha(x, n) {
  if (!x) return `<div class="gancho pv vazio clica${prat.alvo === n ? ' alvo' : ''}" data-v="${n}"><span class="n">${n}</span><b>+</b><span>${prat.alvo === n ? _T('Escolha na lista ao lado') : _T('Vaga vazia<br>clique para pôr um saco')}</span></div>`;
  const cs = { bom: 'ok', tarde: 'av', passou: 'av', lixo: 'ru', ruim: 'ru' }[x.estado] || '';
  return `<div class="gancho pv ${pratCor(x)}" data-v="${n}"><div class="topo"><span class="n">${n}</span>${_T('Saco')}<span class="selo ${cs}">${esc(x.rotulo)}</span></div>
    <strong>${pratBola(x)}${esc(x.nome || '')}</strong><div class="dir">${_T('{0} · descansou {1} min', esc(x.sub), x.min)}</div>
    <div class="trk"><i class="${cs === 'av' || cs === 'ru' ? 'baixo' : ''}" style="width:${pct(x.pct)}%"></i></div><div class="bts"><button data-a="tirar"${x.estado === 'bom' ? ' class="forte"' : ''}>${_T('Tirar')}</button><button data-a="det">${_T('Ver de perto')}</button></div></div>`;
}
// um andar da prateleira de canteiros: o que tem, em que pe esta, e o botao de puxar
function cantLinha(x, n) {
  let selo = '', cs = '', nome = '', linha = '', barra = -1;
  if (!x || x.vazia) { selo = _T('Sem terra'); nome = _T('Bandeja vazia'); linha = _T('Primeiro passo: despejar a terra'); }
  else if (x.passo === 'subst') { selo = _T('Falta o saco'); cs = 'av'; nome = _T('Só com terra'); linha = _T('Despeje um saco fecundado no ponto'); }
  else if (x.passo === 'preparar') { selo = _T('Preparando'); cs = 'av'; nome = x.nome; linha = !x.acom ? _T('Falta acomodar o bloco') : !x.molhou ? _T('Falta molhar a terra') : _T('Pronto: guardar o andar começa a crescer'); }
  else if (x.passo === 'perdida' || x.passo === 'acabou') {
    selo = x.passo === 'perdida' ? _T('Perdido') : _T('Acabou'); cs = x.passo === 'perdida' ? 'ru' : ''; nome = x.nome || '';
    linha = x.passo === 'perdida' ? esc(x.probNome || _T('Mofo')) + _T(': não tem o que salvar') : _T('O substrato acabou: esvazie');
  } else {
    const resta = x.colh ? x.colh.n - x.colh.feitos : 0;
    selo = x.passo === 'colher' ? (x.colh ? _T('Faltam {0}', resta) : x.est >= 4 ? _T('Colher') : _T('Dá para colher')) : x.estNome; cs = x.passo === 'colher' ? 'ok' : '';
    if (x.prob) { selo = x.probNome; cs = x.fase === 'grave' ? 'ru' : 'av'; }
    nome = x.nome; linha = _T('{0}leva {1} de {2} · {3}', selo === x.estNome ? '' : esc(x.estNome) + ' · ', x.leva, x.levas, esc(x.tomNome)); barra = x.pct;
  }
  const b = x && x.outro ? `<button disabled>${_T('Outro jogador mexendo')}</button>` : `<button data-a="det" class="forte">${_T('Puxar o andar')}</button>`;
  return `<div class="gancho pv ca ${pratCor(x)}" data-v="${n}"><div class="topo"><span class="n">${n}</span>${CANT_ANDAR[n - 1]}${x && x.med ? `<span class="medi">${_T('medidor')}</span>` : ''}<span class="selo ${cs}">${esc(selo)}</span></div>
    <strong>${pratBola(x)}${esc(nome)}</strong><div class="dir">${linha}</div>
    ${barra >= 0 ? `<div class="trk"><i class="${cs === 'av' || cs === 'ru' ? 'baixo' : ''}" style="width:${pct(barra)}%"></i></div>` : ''}<div class="bts">${b}</div></div>`;
}
const pratCampo = (t, v) => `<div class="tempo"><span>${t}</span><span><b>${v}</b></span></div>`;
const pratTerra = x => `<b>${esc(x.tomNome)}</b>`;   // o painel so diz o que se ve; o numero fica em cima do medidor espetado na terra (client/cog_cena.lua)
// o canteiro do andar puxado: como esta e o que so o painel faz (limpar e esvaziar). O resto e a mao no mundo.
function cantCorpo(x) {
  let h = '', b = '';
  if (!x || x.vazia) return [`<div class="nada">${_T('Bandeja sem terra. Despeje o saco de terra em cima dela.')}</div>`, ''];
  if (x.nome) h += pratCampo(_T('Variedade'), esc(x.nome));
  if (x.sub) h += pratCampo(_T('Lote'), `${esc(x.lote)} · ${esc(x.sub)}`) + pratCampo(_T('Leva'), _T('{0} de {1}', x.leva, x.levas));
  if (x.passo === 'subst') h += `<div class="nada">${_T('Terra posta. Falta o saco fecundado, de preferência no ponto.')}</div>`;
  else if (x.passo === 'preparar') {
    h += `<div class="tempo"><span>${_T('Terra')}</span><span>${pratTerra(x)}</span></div>` + pratCampo(_T('Acomodado'), x.acom ? _T('Feito') : _T('Falta'));
    if (prat.pad && !x.acom) h += '<div class="trk pd"><i id="pratAcom" class="baixo" style="width:0%"></i></div>';   // no controle: segurar RB enche; soltar perto do fim e o ponto
    h += `<div class="nada">${x.acom && x.molhou ? _T('Guardar o andar começa a crescer.') : _T('Terra escura e fofa é o ponto.')}</div>`;
  } else if (x.passo === 'acabou') h += `<div class="nada">${_T('O substrato acabou. Esvazie para usar o canteiro de novo.')}</div>`;
  else if (x.passo === 'perdida') h += pratCampo(_T('Estado'), _T('Perdido · {0}', esc(x.probNome || _T('mofo')))) + `<div class="nada">${_T('Não tem o que salvar. Esvazie o canteiro.')}</div>`;
  else {
    h += `<div class="tempo"><span>${_T('Crescimento')}</span><span><b>${esc(x.estNome)}</b> · ${x.pct}%</span></div><div class="trk pd"><i style="width:${pct(x.pct)}%"></i></div>`;
    h += `<div class="tempo"><span>${_T('Terra')}</span><span>${pratTerra(x)}</span></div>`;
    h += pratCampo(_T('Saúde'), !x.prob ? _T('Limpa') : `${esc(x.probNome)} · ${x.fase === 'grave' ? _T('grave') : _T('começando')}`);
    if (x.passo === 'colher') {
      const resta = x.colh ? x.colh.n - x.colh.feitos : 0;
      h += `<div class="nada">${x.colh ? _T('Faltam {0} de {1}.', resta, x.colh.n) : x.est < 4 ? _T('Dá para colher, mas ainda não estão maduros: rende menos.') : _T('Maduros: hora de colher.')}</div>`;
    }
    if (x.prob === 'mofo' && !prat.pad) h += `<div class="nada">${_T('Arranque a mancha verde com a mão. O canteiro rende um pouco menos.')}</div>`;
    else if (x.prob) b += `<button data-a="limpar" class="perigo">${x.prob === 'mofo' ? _T('Arrancar o mofo') : _T('Aplicar fungicida')}</button>`;
  }
  b += prat.certeza ? `<button data-a="esvaziar" class="perigo">${_T('Perde tudo. Esvaziar?')}</button>` : `<button data-a="certeza">${_T('Esvaziar')}</button>`;
  return [h, b];
}
let pratCxUlt = '', pratMsUlt = '';
function pratCx(x) {   // o que o canteiro puxado pede agora: o jogo poe as pecas certas na frente dele
  const d = { cx: x ? { passo: x.vazia ? '' : x.passo || '', vazia: !!x.vazia, acom: !!x.acom, molhou: !!x.molhou, med: !!x.med } : { passo: '', vazia: false, acom: false } }, k = JSON.stringify(d) + prat.det;
  if (k !== pratCxUlt) { pratCxUlt = k; pratPost(d); }
}
function pratMs(it) {   // o numero de cada medidor espetado: o jogo escreve em cima dele
  const ms = [0, 1, 2].map(i => { const x = it[i]; return x && x.med && x.u !== undefined ? { u: x.u, nome: x.uNome || '', boa: !!x.uBoa } : false; }), k = JSON.stringify(ms);
  if (k !== pratMsUlt) { pratMsUlt = k; pratPost({ ms }); }
}
function pratDetalhe(x, n) {
  if (prat.cant) {
    const y = x || { t: 'cant', vazia: true }, r = cantCorpo(y);
    pratCx(y);
    return `<div class="gancho pv det" data-v="${n}">${r[0]}${y.vazia ? '' : pratCampo(_T('Medidor|cog'), y.med ? _T('Espetado na terra') : _T('Sem medidor'))}<div class="bts">${r[1]}<button data-a="voltar">${_T('Guardar o andar')}</button></div></div>`;
  }
  let h = `<div class="resumo pd"><div>${_T('<b>{0}</b>vaga', n)}</div><div>${_T('<b>{0}</b>nível', esc(PRAT_NIVEL[Math.floor((n - 1) / 3)].replace(_T('Nível '), '')))}</div></div>`;
  if (!x) h += `<div class="nada">${_T('Vaga vazia.')}</div>`;
  else {
    h += pratCampo(_T('Variedade'), esc(x.nome)) + pratCampo(_T('Substrato'), esc(x.sub)) + pratCampo(_T('Lote'), esc(x.lote));
    h += `<div class="tempo"><span>${_T('Descanso')}</span><span>${_T('<b>{0} min</b> · {1}', x.min, esc(x.rotulo))}</span></div><div class="trk pd"><i class="${pratCor(x) === 'sinais' || pratCor(x) === 'grave' ? 'baixo' : ''}" style="width:${pct(x.pct)}%"></i></div>`;
    h += `<div class="nada">${PRAT_DICA[x.estado] || ''}</div>`;
  }
  return `<div class="gancho pv det" data-v="${n}">${h}<div class="bts">${x ? `<button data-a="tirar">${_T('Tirar da vaga')}</button>` : ''}<button data-a="voltar">${_T('Voltar')}</button></div></div>`;
}
// acomodar: segurar o botao enche a barra em 3 s; soltar entre 85% e 100% e nota 10; antes vale menos, depois (passou do ponto) tambem
function pratAcomFim() {
  const a = prat.acom;
  if (!a) return;
  prat.acom = null;
  const p = (performance.now() - a.t0) / 3000;
  const nota = p < 0.85 ? Math.round(10 * p / 0.85) : p <= 1 ? 10 : Math.max(3, Math.round(10 - (p - 1) * 17));
  pratPost({ n: a.n, acao: 'acomodar', qual: nota });
}
function pratAcomQuadro() {
  const a = prat.acom;
  if (!a) return;
  const p = (performance.now() - a.t0) / 3000, el = $('pratAcom');
  if (el) { el.style.transition = 'none'; el.style.width = `${Math.min(100, p / 1.4 * 100)}%`; el.className = p > 1 ? 'ruim' : p >= 0.85 ? '' : 'baixo'; }
  if (p >= 1.4) return pratAcomFim();
  requestAnimationFrame(pratAcomQuadro);
}
// ---- secadora: um quadro por cogumelo, 3 telas de 8 lugares. Lugar vazio abre a lista dos frescos; seco tem o Pegar.
const SEC_TELA = [_T('Tela de baixo'), _T('Tela do meio'), _T('Tela de cima')];
const SEC_VENTO = { perto: [_T('Vento perto'), _T('seca rápido')], longe: [_T('Vento longe'), _T('seca bem')], fora: [_T('Sem vento'), _T('seca devagar')] };
function secLinha(x, n) {
  if (!x) return `<div class="gancho pv sq vazio clica${prat.alvo === n ? ' alvo' : ''}" data-v="${n}"><span class="n">${n}</span><b>+</b><span>${prat.alvo === n ? _T('Escolha na lista ao lado') : _T('Lugar vazio<br>clique para pôr um fresco')}</span></div>`;
  const cs = x.ressecou ? 'baixo' : x.pronto ? 'ok' : '';
  const linha = x.ressecou ? _T('Perdendo nota: pegue já') : x.pronto ? `${esc(x.qNome)}` + (x.resseca !== false ? ` ${_T('· resseca em {0}', esc(tempo(x.resseca)))}` : '') : x.novo ? _T('Acabou de entrar') : _T('Falta {0}', esc(tempo(x.falta)));
  const b = x.pronto ? `<button data-a="pegar" class="forte">${_T('Pegar')}</button>` : prat.certeza === n ? `<button data-a="jogar" class="perigo">${_T('Perde. Jogar?')}</button>` : `<button data-a="certezaB">${_T('Jogar fora')}</button>`;
  return `<div class="gancho pv sq ${x.ressecou ? 'sinais' : x.pronto ? 'seco' : ''}" data-v="${n}"><div class="topo"><span class="n">${n}</span><strong><i class="cor" style="background:${PRAT_COR[x.var] || '#7d8fb3'}"></i>${esc(x.nome)}</strong></div>
    <div class="pe${prat.certeza === n ? ' certeza' : ''}"><div class="dir">${linha}</div><div class="bts">${b}</div></div><div class="trk"><i class="${cs}" style="width:${pct(x.pct)}%"></i></div></div>`;
}
function secCartao(d) {
  cabecalho(null, d.nome, prat.on ? _T('3 telas · 8 lugares em cada') : '');
  $('cor').style.background = '#7d8fb3';
  prat.dados = d;
  const n = d.conta || {}, it = d.itens || [], v = SEC_VENTO[d.vento] || SEC_VENTO.fora;
  let h = `<div class="resumo"><div>${_T('<b>{0}/{1}</b>lugares', n.total || 0, d.cabe)}</div><div>${_T('<b>{0}</b>secos', n.prontos || 0)}</div><div><b>${v[0]}</b>${v[1]}</div></div>`;
  if (prat.on) {
    if (n.prontos > 1) h += `<div class="bts tds"><button data-t="todos" class="forte">${_T('Pegar os {0} secos', n.prontos)}</button></div>`;
    for (let k = 2; k >= 0; k--) h += `<div class="ganchos"><h4>${SEC_TELA[k]}</h4><div class="trio quad">${[5, 6, 7, 8, 1, 2, 3, 4].map(c => secLinha(it[k * 8 + c - 1], k * 8 + c)).join('')}</div></div>`;
  } else h += `<div class="tags">${n.prontos ? tag(_T('{0} seco(s) para pegar', n.prontos), 'bom') : ''}${it.some(x => x && x.ressecou) ? tag(_T('Ressecando'), 'ruim') : ''}${!n.total ? tag(_T('Vazia')) : ''}${tag(_T('Mexer na secadora para ver cada um'))}</div>`;
  $('corpo').innerHTML = h;
  pratMarcar();
  if (prat.on && prat.alvo) pratLista();
}
function secUsar(n, a) {
  const x = prat.dados && prat.dados.itens && prat.dados.itens[n - 1];
  if (a === 'todos') return pratPost({ n: 1, acao: 'todos' });
  if (a === 'certezaB') { prat.certeza = n; return secCartao(prat.dados); }
  if (prat.certeza) prat.certeza = false;
  if (!x) return pratEscolher(prat.alvo === n ? 0 : n, 'fresco');
  if (a === 'pegar' || (!a && x.pronto)) { prat.dados.itens[n - 1] = false; pratPost({ n, acao: 'pegar' }); return secCartao(prat.dados); }
  if (a === 'jogar') { prat.dados.itens[n - 1] = false; pratPost({ n, acao: 'jogar' }); }
  secCartao(prat.dados);
}
function pratCartao(d) {
  if (d.cog === 'sec') return secCartao(d);
  const cant = d.cog === 'cant';
  cabecalho(null, d.nome, prat.on ? (prat.det ? (cant ? CANT_ANDAR[prat.det - 1].toLowerCase() : _T('vaga {0}', prat.det)) : cant ? _T('3 andares de puxar') : _T('3 níveis · 3 vagas em cada')) : '');
  $('card').classList.toggle('pdet', prat.on && !!prat.det);   // de perto: cartao pequeno, do tamanho dos outros (no canteiro a cena e no mundo)
  $('card').classList.toggle('cant', prat.on && cant);
  $('cor').style.background = '#7d8fb3';
  prat.dados = d;
  const n = d.conta || {}, it = d.itens || [];
  let h = cant ? `<div class="resumo"><div>${_T('<b>{0}/{1}</b>com terra', n.terra || 0, d.cabe)}</div><div>${_T('<b>{0}</b>para colher', n.colher || 0)}</div><div>${_T('<b>{0}</b>medidores', n.med || 0)}</div></div>`
    : `<div class="resumo"><div>${_T('<b>{0}/{1}</b>vagas', n.total || 0, d.cabe)}</div><div>${_T('<b>{0}</b>sacos', n.saco || 0)}</div></div>`;
  if (prat.on && cant) pratMs(it);
  if (prat.on && prat.det) h += pratDetalhe(it[prat.det - 1], prat.det);
  else if (prat.on && cant) for (let k = 2; k >= 0; k--) h += cantLinha(it[k], k + 1);
  else if (prat.on) for (let k = 2; k >= 0; k--) h += `<div class="ganchos"><h4>${PRAT_NIVEL[k]}</h4><div class="trio">${[1, 2, 3].map(c => pratLinha(it[k * 3 + c - 1], k * 3 + c)).join('')}</div></div>`;
  else if (cant) {
    const ruim = it.filter(x => x && pratCor(x) === 'grave').length, sinais = it.filter(x => x && x.estado === 'sinais').length;
    h += `<div class="tags">${n.colher ? tag(_T('{0} canteiro(s) para colher', n.colher), 'bom') : ''}${ruim ? tag(_T('{0} com problema grave', ruim), 'ruim') : ''}${sinais ? tag(_T('{0} com sinais', sinais), 'aviso') : ''}${!n.terra ? tag(_T('Sem terra')) : ''}${tag(_T('Mexer nos canteiros para ver tudo'))}</div>`;
  } else {
    const pronto = it.filter(x => x && x.estado === 'bom').length, ruim = it.filter(x => x && pratCor(x) === 'grave').length;
    h += `<div class="tags">${pronto ? tag(_T('{0} saco(s) no ponto', pronto), 'bom') : ''}${ruim ? tag(_T('{0} perdido(s)', ruim), 'ruim') : ''}${!n.total ? tag(_T('Vazia')) : ''}${tag(_T('Mexer na prateleira para ver tudo'))}</div>`;
  }
  $('corpo').innerHTML = h;
  pratMarcar();
  if (prat.on && prat.alvo) pratLista();
}
function pratMarcar() { document.querySelectorAll('.gancho[data-v]').forEach(x => x.classList.toggle('sel', prat.on && !prat.det && +x.dataset.v === (prat.pad ? prat.linha : prat.sel))); }
function pratEscolher(n, modo) {   // abre a lista para a vaga n (0 fecha); modo 'subst' = o saco que vira o bloco do canteiro (so no controle); 'fresco' = secadora
  prat.alvo = n; prat.fi = 0; prat.modo = n && modo || '';
  $('lista').hidden = !n;
  if (prat.dados) pratCartao(prat.dados);
}
function pratLista() {
  const foco = prat.pad && prat.lista.length ? (prat.fi = Math.min(prat.fi, prat.lista.length - 1)) : -1;
  $('listaT').textContent = prat.modo === 'subst' ? _T('Saco para o canteiro') : prat.modo === 'fresco' ? _T('Fresco para o lugar {0}', prat.alvo) : _T('Vaga {0}', prat.alvo);
  const tem = prat.lista.some(pratNaLista), vazios = prat.sec && prat.dados ? (prat.dados.itens || []).filter(x => !x).length : 0;
  $('listaC').innerHTML = tem ? prat.lista.map((x, i) => !pratNaLista(x) ? '' : `<div class="galho${i === foco ? ' foco' : ''}" data-p="${i}"><i class="cor" style="background:${x.t === 'fresco' ? PRAT_COR[x.var] || '#7d8fb3' : x.t === 'saco' ? '#d9d4c7' : '#7d8fb3'}"></i>
    <strong>${esc(x.nome)}${x.t === 'saco' ? `<small>${esc(x.sub)} · ${esc(x.lote)}</small>` : x.t === 'fresco' ? `<small>${_T('fresco · {0}', esc(x.lote))}</small>` : ''}</strong>${x.t === 'saco' || x.t === 'fresco' ? `<span class="selo ${x.estado === 'lixo' ? 'ru' : x.estado === 'murcho' ? 'av' : ''}">${esc(x.rotulo)}</span>` : '<span></span>'}<b>${x.qtd}×</b></div>${prat.modo === 'fresco' && x.estado !== 'lixo' && x.qtd > 1 && vazios > 1 ? `<button class="encher" data-e="${i}">${_T('Encher {0} lugares vazios com este', Math.min(x.qtd, vazios))}</button>` : ''}`).join('')
    : `<div class="nada">${prat.modo === 'fresco' ? _T('Você não tem cogumelo fresco. Colha um canteiro.') : _T('Você não tem saco fecundado.')}</div>`;
  if (foco >= 0) $('listaC').querySelector('.foco')?.scrollIntoView({ block: 'nearest' });
}
function pratPor(i) {
  const x = prat.lista[i], n = prat.alvo, it = prat.dados && prat.dados.itens;
  if (x && n && prat.modo === 'subst') {   // o saco vira o bloco do canteiro
    if (x.t !== 'saco') return;
    pratPost({ n, acao: 'subst', qual: x.qual });
    prat.lista.splice(i, 1); prat.lista.forEach(y => { if (y.t === 'saco' && y.qual > x.qual) y.qual--; });
    return pratEscolher(0);
  }
  if (x && n && prat.modo === 'fresco') {   // um fresco no lugar n da secadora; mostra ja e pula para o proximo lugar vazio
    if (x.t !== 'fresco' || !it || it[n - 1] || x.estado === 'lixo') return;
    pratPost({ n, acao: 'por', qual: x.qual });
    it[n - 1] = { t: 'sec', var: x.var, nome: x.nome, lote: x.lote, pct: 0, pronto: false, ressecou: false, falta: 0, qNome: false, resseca: false, novo: true };
    if (--x.qtd <= 0) { prat.lista.splice(i, 1); prat.lista.forEach(y => { if (y.t === 'fresco' && y.qual > x.qual) y.qual--; }); }
    let prox = 0;
    for (let k = 1; k <= it.length; k++) { const j = (n - 1 + k) % it.length; if (!it[j]) { prox = j + 1; break; } }
    return pratEscolher(prat.lista.some(y => y.t === 'fresco') ? prox : 0, 'fresco');
  }
  if (!x || !n || !it || it[n - 1] || x.t !== 'saco') return;
  pratPost({ n, acao: x.acao, qual: x.qual });
  // mostra ja e pula para a proxima vaga vazia: encher a prateleira e so ir clicando
  it[n - 1] = Object.assign({}, x);
  prat.lista.splice(i, 1); prat.lista.forEach(y => { if (y.t === 'saco' && y.qual > x.qual) y.qual--; });   // os sacos de depois sobem um numero, como no servidor
  let prox = 0;
  for (let k = 1; k <= it.length; k++) { const j = (n - 1 + k) % it.length; if (!it[j]) { prox = j + 1; break; } }
  pratEscolher(prox);
}
function pratDet(n) { prat.det = n; prat.alvo = 0; prat.certeza = false; prat.modo = ''; $('lista').hidden = true; pratPost({ det: n }); if (prat.dados) pratCartao(prat.dados); pratAjuda(); }
function pratUsar(n, a) {
  if (prat.sec) return secUsar(n, a);
  const x = prat.dados && prat.dados.itens && prat.dados.itens[n - 1];
  if (a === 'voltar') return pratDet(0);
  if (a === 'certeza') { prat.certeza = true; return pratCartao(prat.dados); }
  if (a !== 'esvaziar' && prat.certeza) prat.certeza = false;
  if (prat.cant) {   // canteiros: o painel puxa o andar, limpa e esvazia; o resto e a mao no mundo (no controle, os botoes fazem daqui)
    if (!prat.det) return x && x.outro ? 0 : pratDet(n);
    if (a === 'lista') return pratEscolher(prat.alvo ? 0 : n, 'subst');
    if (a === 'acomodar') { if (!prat.acom) { prat.acom = { n, t0: performance.now() }; requestAnimationFrame(pratAcomQuadro); } return; }
    if (['terra', 'colher', 'esvaziar', 'borrifar', 'limpar', _T('medidor'), 'tirarmed'].includes(a)) pratPost({ n, acao: a });
    return;
  }
  if (!x) return prat.det ? 0 : pratEscolher(prat.alvo === n ? 0 : n);
  if (!a || a === 'det') return pratDet(n);
  if (a === 'tirar') { prat.dados.itens[n - 1] = false; pratPost({ n, acao: 'tirar' }); if (prat.det) return pratDet(0); return pratCartao(prat.dados); }
}
function pratAjuda() {
  const tecla = _T('<kbd>W</kbd><kbd>S</kbd> sobe e desce · <kbd>A</kbd><kbd>D</kbd> gira');
  $('ajuda').innerHTML = prat.pad ? `<div class="fraco">${teclas(prat.sec ? _T('{dpad} escolhe · {a} põe ou pega · {x} joga fora · {y} pega todos os secos · {b} volta')
      : prat.cant ? (prat.det ? _T('{a} próximo passo · {lb} borrifa · {rb} acomoda · {x} medidor · {y} limpa · {b} guarda') : _T('{dpad} escolhe · {a} puxa o andar · {b} sai'))
      : prat.det ? _T('{x} tira · {b} volta') : _T('{dpad} escolhe · {a} põe ou vê de perto · {x} tira · {b} volta'))}</div>`
    : prat.sec ? `<div class="fraco">${_T('Clique num lugar vazio para pôr um fresco · {0} · <kbd>Esc</kbd> sai', tecla)}</div>`
    : prat.cant ? (prat.det ? `<div class="fraco">${_T('<kbd>A</kbd><kbd>D</kbd> gira · <kbd>W</kbd><kbd>S</kbd> inclina · roda aproxima · <kbd>Esc</kbd> guarda o andar')}</div>` : `<div class="fraco">${_T('Clique num andar para puxar · {0} · <kbd>Esc</kbd> sai', tecla)}</div>`)
    : prat.det ? `<div class="fraco">${_T('<kbd>Esc</kbd> volta para a prateleira')}</div>`
    : `<div class="fraco">${_T('{0} · roda aproxima · <kbd>Esc</kbd> sai', tecla)}</div>`;
}
const pratOrdem = () => [...document.querySelectorAll('#corpo .gancho[data-v]')].map(x => +x.dataset.v);
let pratUlt = '';
function pratAvisar() {   // onde o mouse esta: o jogo destaca a vaga em 3D
  const d = { painel: prat.painel, linha: prat.linha || null }, k = JSON.stringify(d);
  if (k !== pratUlt) { pratUlt = k; pratPost(d); }
}
function pratAparelho(pad) {
  prat.pad = pad; prat.painel = pad;
  prat.linha = pad ? prat.alvo || prat.sel || pratOrdem()[0] || 0 : 0;
  pratAjuda(); pratMarcar(); pratAvisar();
  if (prat.alvo) pratLista();
}
function pratPad(m) {
  if (!m.down) { if (m.cmd === 'rb') pratAcomFim(); return; }
  if (!prat.dados) return;
  const c = m.cmd, anda = c === 'up' ? -1 : c === 'down' ? 1 : 0;
  if (prat.alvo) {
    if (c === 'b') return pratEscolher(0);
    if (anda) { prat.fi = Math.max(0, Math.min(prat.lista.length - 1, prat.fi + anda)); return pratLista(); }
    if (c === 'a') pratPor(prat.fi);
    return;
  }
  if (prat.det) {
    const x = prat.dados.itens[prat.det - 1];
    if (c === 'b') return pratDet(0);
    if (prat.cant) {   // sem mouse a mao nao mexe no mundo: A = o proximo passo; RB segurado = acomodar; LB = borrifar; X = por ou tirar o medidor
      const vazia = !x || x.vazia;
      if (c === 'rb' && !vazia && x.passo === 'preparar' && !x.acom) return pratUsar(prat.det, 'acomodar');
      if (c === 'lb' && !vazia && x.passo !== 'subst') return pratUsar(prat.det, 'borrifar');
      if (c === 'x' && !vazia) return pratUsar(prat.det, x.med ? 'tirarmed' : 'medidor');
      if (c === 'y' && !vazia && x.prob) return pratUsar(prat.det, 'limpar');
      if (c === 'a') return pratUsar(prat.det, vazia ? 'terra' : x.passo === 'subst' ? 'lista' : x.passo === 'colher' ? 'colher' : 'borrifar');
      return;
    }
    if (c === 'x' && x) return pratUsar(prat.det, 'tirar');
    return;
  }
  if (c === 'b') return pratPost({ sair: true });
  if (anda) {
    const o = pratOrdem(), i = o.indexOf(prat.linha);
    prat.linha = o[i < 0 ? 0 : Math.max(0, Math.min(o.length - 1, i + anda))] || 0;
    $('corpo').querySelector(`.gancho[data-v="${prat.linha}"]`)?.scrollIntoView({ block: 'nearest' });
    pratMarcar();
    return pratAvisar();
  }
  if (prat.sec && c === 'y') return secUsar(1, 'todos');
  if (c === 'a' && prat.linha) pratUsar(prat.linha);
  else if (c === 'x' && prat.linha && !prat.cant) pratUsar(prat.linha, prat.sec ? (prat.certeza === prat.linha ? 'jogar' : 'certezaB') : 'tirar');
}
function pratMsg(m) {
  if (m.abriu) Object.assign(prat, { sel: 0, alvo: 0, det: 0, lista: [], linha: 0, painel: false, fi: 0, cant: !!m.cant, sec: !!m.sec, modo: '', certeza: false, acom: null, dados: null });
  if (m.on !== prat.on) {
    prat.on = m.on;
    $('insp').hidden = !m.on;
    $('lista').hidden = true;
    $('card').classList.toggle('cav', m.on);
    $('card').classList.toggle('prat', m.on);
    $('card').classList.toggle('sec', m.on && prat.sec);
    $('card').classList.toggle('cant', m.on && prat.cant);
    $('lista').classList.toggle('prat', m.on);
    $('lista').classList.toggle('cant', m.on && prat.cant);
    $('insp').classList.toggle('cav', m.on);
    $('insp').classList.toggle('cant', m.on && prat.cant);
    if (!m.on) { pratUlt = ''; pratCxUlt = ''; pratMsUlt = ''; prat.pad = false; prat.det = 0; prat.alvo = 0; prat.cant = false; prat.sec = false; prat.acom = null; }
    if (prat.dados && !m.abriu) pratCartao(prat.dados);
    if (m.on) pratAparelho(!!m.pad);
  }
  if (m.volta && prat.det) pratDet(0);   // outro jogador esta com esse andar
  if (m.andar && prat.cant && prat.dados && prat.dados.itens) { prat.dados.itens[m.andar.n - 1] = m.andar.x; pratCartao(prat.dados); }   // borrifou: a umidade de agora
  if (m.lista) { prat.lista = m.lista; if (prat.alvo) pratLista(); }
  if (m.sel !== undefined) { prat.sel = m.sel; pratMarcar(); }
}
document.addEventListener('mousemove', e => {
  if (!prat.on) return;
  const l = e.target.closest('.gancho[data-v]');
  prat.painel = !!e.target.closest('.card');
  prat.linha = l && !prat.det ? +l.dataset.v : 0;
  pratAvisar();
});
document.addEventListener('mousedown', e => {
  if (!prat.on || e.button !== 0) return;
  const l = e.target.closest('.gancho[data-v]'), g = e.target.closest('.galho[data-p]'), b = e.target.closest('button');
  if (e.target.closest('#listaX')) return pratEscolher(0);
  if (b && b.dataset.e) { const x = prat.lista[+b.dataset.e]; if (x) pratPost({ n: 1, acao: 'encher', qual: x.qual }); return pratEscolher(0); }
  if (b && b.dataset.t) return secUsar(1, b.dataset.t);
  if (g) return pratPor(+g.dataset.p);
  if (l) { const n = +l.dataset.v; if (b) pratUsar(n, b.dataset.a); else if (!prat.det) pratUsar(n); return; }
  if (e.target.closest('.card')) return;
  if (prat.det) pratPost({ mouse: 1 });   // com o andar puxado: o botao e a mao no mundo (pegar, arrastar, segurar, puxar)
  else if (prat.sel) pratUsar(prat.sel);   // clicou na vaga em 3D
});
document.addEventListener('mouseup', e => { if (!prat.on) return; pratAcomFim(); if (e.button === 0 && prat.det) pratPost({ mouse: 0 }); });
document.addEventListener('keydown', e => {
  if (!prat.on || (e.key !== 'Escape' && e.key !== 'Backspace')) return;
  if (prat.alvo) pratEscolher(0); else if (prat.det) pratDet(0); else pratPost({ sair: true });
});

// ------------------------------------------------------------------ prensa e maquina de resina: escolher os buds
// Clicar num bud da lista poe o que cabe; clicar em outra cepa troca a carga. O jogo mostra a carga em 3D e diz como sai.
const maq = { on: false, tipo: '', nome: '', quer: 0, min: 0, lista: null, carga: new Map(), sai: null, painel: false };
const maqPost = d => fetch(`https://${RES}/maq`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ painel: maq.painel, prod: maq.prod && maq.prod.id, ...d }) }).then(r => r.json()).catch(() => ({}));
const maqTotal = () => [...maq.carga.values()].reduce((a, b) => a + b, 0);
function maqMudou() {
  maqDesenha();
  maqPost({ carga: [...maq.carga] }).then(r => { maq.sai = r && r.qNome ? r : null; if (maq.on) maqDesenha(); });
}
function maqPor(i, n) {   // n = quantos somar (negativo tira)
  const x = maq.lista[i - 1];
  if (!x || x.nao || !maqVe(x)) return;
  const um = maq.carga.keys().next().value;
  const P = maq.prod;
  if (um && !(P && P.varias) && maq.lista[um - 1].cepa !== x.cepa) maq.carga.clear();
  const tem = maq.carga.get(i) || 0; let novo = Math.max(0, tem + Math.min(n, x.qtd - tem, maq.quer - maqTotal()));
  if (P && n > 1) {   // clicou para por tudo: poe so o que fecha saquinho, sem deixar sobra
    const passa = (maqPorCepa().get(x.cepa) || 0) - tem + novo, sobra = passa % P.buds;
    if (passa > P.buds && novo - sobra > tem) novo -= sobra;
  }
  if (novo) maq.carga.set(i, novo); else maq.carga.delete(i);
  maqMudou();
}
const maqPorCepa = () => { const t = new Map(); for (const [i, n] of maq.carga) { const c = maq.lista[i - 1].cepa; t.set(c, (t.get(c) || 0) + n); } return t; };
// bandeja: so aparece o que da para fazer agora: material da mesma cepa ou variedade para pelo menos um, e a embalagem dele
const maqDa = P => {
  const por = {};
  for (const x of maq.lista || []) if (!x.nao && (x.de || 'bud') === (P.de || 'bud')) por[x.cepa] = (por[x.cepa] || 0) + x.qtd;
  return P.tem >= P.rende && Object.values(por).some(n => n >= P.buds);
};
// bandeja de bolar: o produto manda em quantos buds cabem e no material
function maqProduto(id) {
  maq.prod = maq.produtos.find(p => p.id === id) || maq.produtos[0];
  maq.quer = maq.prod.buds * Math.max(1, Math.min(maq.prod.leva, Math.floor(maq.prod.tem / maq.prod.rende)));   // ate onde a embalagem da
  maq.min = maq.prod.buds;
  for (const [i] of maq.carga) if (!maqVe(maq.lista[i - 1])) maq.carga.delete(i);   // trocou para um produto feito de outra coisa
  const um = maq.carga.keys().next().value;
  if (um && !maq.prod.varias) for (const [i] of maq.carga) if (maq.lista[i - 1].cepa !== maq.lista[um - 1].cepa) maq.carga.delete(i);   // baseado: uma cepa so
  let sobra = maq.quer;   // o que passou do limite deste produto sai
  for (const [i, n] of maq.carga) { const k = Math.min(n, sobra); if (k) maq.carga.set(i, k); else maq.carga.delete(i); sobra -= k; }
}
// a lista como aparece: [bud, numero dele]
// bandeja: cada produto e feito de uma coisa (bud; cogumelo seco; po). A lista so mostra o que serve para o produto escolhido.
const maqVe = x => !maq.prod || !!x && (x.de || 'bud') === (maq.prod.de || 'bud');
const maqOrdem = () => (maq.lista || []).map((x, i) => [x, i + 1]).filter(([x]) => maqVe(x)).sort((a, b) => !!a[0].nao - !!b[0].nao || (a[0].cepa !== b[0].cepa ? 0 : b[0].q - a[0].q));
const foto = (item, cor) => `../html/img/items/${item}${cor ? '_' + cor : ''}.webp`;
function maqDesenha() {
  if (maq.todos && !maq.prod) {   // bandeja: ainda olhando o inventario, ou nada para fazer
    $('maqS').textContent = _T('Seu material'); $('maqT').textContent = maq.nome; $('maqCor').style.background = 'transparent';
    $('maqL').innerHTML = `<div class="nada">${maq.lista ? _T('Nada que dê para usar agora.') : _T('Olhando o seu material...')}</div>`;
    $('maqC').innerHTML = maq.lista ? `<div class="nada">${_T('Falta material ou embalagem. A bandeja faz:')}<br><br>${_T('Buds + seda ou saquinho')}<br>${_T('Cogumelo seco + saquinho')}<br>${_T('Pó de cogumelo + cápsula vazia')}<br>${_T('Cápsulas prontas + saquinho')}</div>` : '';
    return;
  }
  const l = maq.lista, tot = maqTotal(), um = maq.carga.keys().next().value, cepa = um && l[um - 1].cepa, sep = maq.tipo === 'separador', trit = maq.tipo === 'cog_trit', P = maq.prod, cg = !!(P && P.de), oque = cg ? P.oque : trit ? _T('cogumelos secos') : sep ? _T('galhos secos') : 'buds', cura = x => trit || x.de ? `${x.de === 'po' ? _T('pó') : x.de === 'capsula' ? _T('cápsula') : _T('seco')} · ${x.lote}` : sep ? _T('galho seco') : x.curado ? _T('curado') : P ? _T('sem curar (-10)') : _T('sem curar');
  const corDe = x => trit || x.de ? PRAT_COR[x.cor] || '#7d8fb3' : COR[x.cor] || COR.natur;
  const ord = maqOrdem(), livres = ord.filter(([x]) => !x.nao), foco = maq.pad && livres.length ? livres[maq.foco = Math.min(maq.foco, livres.length - 1)][1] : 0;
  const linha = (x, i) => { const sobra = x.qtd - (maq.carga.get(i) || 0);
    return `<div class="galho${x.nao ? ' nao' : ''}${sobra ? '' : ' zero'}${i === foco ? ' foco' : ''}" data-i="${i}"><i class="cor" style="background:${corDe(x)}"></i>
    <strong>${esc(x.cepa)}<small>${esc(x.nao || cura(x))}</small></strong><span class="selo ${esc(x.qNome)}">${esc(x.qNome)} ${x.q}</span><b>${sobra}×</b></div>`; };
  $('maqL').innerHTML = !l ? `<div class="nada">${_T('Olhando os seus {0}...', oque)}</div>` : ord.length ? ord.map(([x, i]) => linha(x, i)).join('')
    : `<div class="nada">${cg ? (P.de === 'po' ? _T('Você não tem pó de cogumelo. Passe os secos no triturador.') : P.de === 'capsula' ? _T('Você não tem Bala de Lua pronta. Encha as cápsulas vazias com pó.') : _T('Você não tem cogumelo seco. Seque os frescos na secadora.')) : trit ? _T('Você não tem cogumelo seco. Seque os frescos na secadora.') : sep ? _T('Você não tem galhos secos. Seque os galhos no varal.') : _T('Você não tem buds. Seque um galho e apare os buds.')}</div>`;
  if (foco) $('maqL').querySelector('.foco')?.scrollIntoView({ block: 'nearest' });
  $('maqS').textContent = cg && P.de === 'po' ? _T('Seu pó de cogumelo') : _T('Seus {0}', oque);
  $('maqT').textContent = maq.nome;
  $('maqCor').style.background = um ? corDe(l[um - 1]) : 'transparent';
  const cheia = tot === maq.quer, resina = maq.tipo === 'resina', cepas = P ? [...maqPorCepa()] : [], mix = cepas.length > 1, un = P ? cepas.reduce((s, [, n]) => s + Math.floor(n / P.buds), 0) : 0, sai = P ? un * P.rende : 0, gasta = sai, falta = P && cepas.find(([, n]) => n % P.buds), resto = falta ? falta[1] % P.buds : 0;
  const vai = tot >= maq.min && (!P || (!resto && gasta <= P.tem)), corP = um ? l[um - 1].cor : 'natur', nomeP = n => `${n} ${n === 1 ? P.um : P.varios}`;
  let h = P ? `<div class="prod${maq.produtos.length > 6 ? ' mais' : ''}">${maq.produtos.map(p => `<button data-p="${p.id}" class="${p === P ? 'on' : ''}"><img src="${foto('d11_drogas_' + p.id, p.de ? (cg && um ? l[um - 1].cor : 'lua') : corP)}" onerror="this.style.visibility='hidden'">${esc(p.nome)}</button>`).join('')}</div>` : '';
  h += `<div class="conta"><b>${tot}</b><span>${_T('de {0} {1}{2}', maq.quer, cg && P.de === 'po' ? _T('de pó') : oque, cepa && !mix ? _T(' de ') + esc(cepa) : '')}</span></div><div class="trk alto"><i style="width:${pct(tot / maq.quer * 100)}%"></i></div>`;
  h += [...maq.carga].map(([i, n]) => { const x = l[i - 1];
    return `<div class="carga" data-i="${i}"><span class="selo ${esc(x.qNome)}">${esc(x.qNome)} ${x.q}</span><small>${P && P.varias ? `<strong>${esc(x.cepa)}</strong>` : cura(x)}</small><button data-d="-1">−</button><b>${n}</b><button data-d="1"${cheia || n >= x.qtd ? ' disabled' : ''}>+</button><button data-d="-999">${_T('Tirar')}</button></div>`; }).join('');
  if (!tot) h += `<div class="nada">${_T(P && P.varias ? '{0}{1} Pode misturar: cada {3} leva uma {2} só.' : '{0}{1} Tem que ser tudo da mesma {2}.', maq.pad ? _T('Escolha os ') : _T('Clique nos '), cg ? (P.de === 'po' ? _T('montes de pó que você quer usar.') : P.de === 'capsula' ? _T('cápsulas que você quer embalar.') : _T('cogumelos secos que você quer embalar.')) : trit ? _T('cogumelos secos que você quer triturar.') : sep ? _T('galhos que você quer passar.') : resina ? _T('buds curados, Boa ou Top.') : P ? _T('buds que você quer usar.') : _T('buds que você quer prensar.'), trit || cg ? _T('variedade') : _T('cepa'), P ? P.um : '')}</div>`;
  if (P) h += `<div class="mat${gasta > P.tem || !P.tem ? ' falta' : ''}"><img src="${foto(P.extra)}"><span>${esc(P.extraNome || (P.id === 'baseado' ? _T('Seda') : _T('Saquinho')))}</span>${_T('<b>usa {0} de {1}</b>', gasta, P.tem)}</div>`;
  h += `<div class="sai"><span>${_T('Vai sair')}</span><b>${P ? nomeP(sai) : trit ? _T('{0} de pó', tot || 1) : sep ? _T('3 a 5 buds por galho') : resina ? _T('até 2 g de resina') : _T('1 tijolo')}</b>${maq.sai && tot && !mix ? `<span class="selo ${esc(maq.sai.qNome)}">${esc(maq.sai.qNome)} ${maq.sai.q}</span>` : ''}</div>`;
  const texto = !P ? '' : !tot ? (cg ? _T('Escolha {0}', P.de === 'po' ? _T('o pó') : P.de === 'capsula' ? _T('as cápsulas') : _T('os cogumelos')) : _T('Escolha os buds')) : resto ? (cg ? _T('Falta{0} {1} para fechar {2}', P.buds - resto > 1 ? 'm' : '', P.buds - resto, P.id.startsWith('cog_pacote') ? _T('o pacote') : _T('a cápsula')) : _T('Falta{0} {1} bud{2} para fechar o saco', P.buds - resto > 1 ? 'm' : '', P.buds - resto, P.buds - resto > 1 ? 's' : '')) : gasta > P.tem ? (cg ? _T('Falta: {0} × {1}', gasta - P.tem, esc(P.extraNome)) : _T('Falta{0} {1} {2}{3}', gasta - P.tem > 1 ? 'm' : '', gasta - P.tem, P.id === 'baseado' ? _T('seda') : _T('saquinho'), gasta - P.tem > 1 ? 's' : '')) : (P.id === 'baseado' ? _T('Bolar ') : _T('Encher ')) + nomeP(sai);
  const qual = resto && mix ? esc(falta[0]) + ': ' : '';   // de qual delas falta
  h += `<button class="ir" id="maqIr"${vai ? '' : ' disabled'}>${maq.pad && vai ? tecla('y') + ' ' : ''}${P ? qual + texto : trit ? (vai ? _T('Triturar {0} cogumelo{1}', tot, tot > 1 ? 's' : '') : _T('Escolha os cogumelos')) : sep ? (vai ? _T('Separar {0} galho{1}', tot, tot > 1 ? 's' : '') : _T('Escolha os galhos')) : vai ? (resina ? _T('Extrair resina') : _T('Prensar')) : _T('Faltam {0} buds', maq.quer - tot)}</button>`;
  $('maqC').innerHTML = h;
}
function maqMsg(m) {
  if (m.nome) Object.assign(maq, { tipo: m.tipo, nome: m.nome, quer: m.quer, min: m.min || m.quer, lista: null, carga: new Map(), sai: null, painel: false, foco: 0, pad: !!m.pad, todos: m.produtos || null, produtos: null, prod: null, mao: !!m.mao });
  if (m.lista) {
    maq.lista = m.lista;
    if (maq.todos) { maq.produtos = maq.todos.filter(maqDa); if (maq.produtos.length) maqProduto(maq.produtos[0].id); }
  }
  if (m.pad !== undefined) maq.pad = !!m.pad;
  maq.on = m.on;
  $('maq').hidden = !m.on; $('insp').hidden = !m.on;
  if (!m.on) return;
  $('ajuda').innerHTML = maq.pad ? `<div class="fraco">${teclas(maq.mao ? _T('{dpad} escolhe · {a} põe · {x} tira um · {lb} {rb} troca · {y} começa · {b} sai') : _T('{dpad} escolhe · {a} põe · {x} tira um · {y} começa · {rs} gira · {b} sai'))}</div>` : maq.mao ? `<div class="fraco">${_T('<kbd>Esc</kbd> sai')}</div>` : `<div class="fraco">${_T('<kbd>W</kbd><kbd>S</kbd><kbd>A</kbd><kbd>D</kbd> gira · roda aproxima · <kbd>Esc</kbd> sai')}</div>`;
  if (m.lista && maq.prod) maqMudou(); else maqDesenha();   // bandeja: o jogo precisa saber o que ficou escolhido
}
// controle na tela de escolher (Whip.padScreen manda cada botao)
function maqPad(m) {
  if (!maq.on || !m.down) return;
  const livres = maqOrdem().filter(([x]) => !x.nao), c = m.cmd;
  if (c === 'b') return maqPost({ sair: true });
  if (c === 'up' || c === 'down') { maq.foco = Math.max(0, Math.min(livres.length - 1, maq.foco + (c === 'up' ? -1 : 1))); return maqDesenha(); }
  if (c === 'lb' || c === 'rb') {
    if (!maq.produtos || !maq.produtos.length) return;
    const n = maq.produtos.length, i = maq.produtos.indexOf(maq.prod);
    maqProduto(maq.produtos[(i + (c === 'rb' ? 1 : n - 1)) % n].id);
    return maqMudou();
  }
  if (c === 'y') { if ($('maqIr') && !$('maqIr').disabled) maqPost({ carga: [...maq.carga], ir: true }); return; }
  const f = livres[maq.foco];
  if (f && c === 'a') maqPor(f[1], maq.quer);
  if (f && c === 'x' && maq.carga.has(f[1])) maqPor(f[1], -1);
}
document.addEventListener('mousemove', e => {
  if (!maq.on) return;
  const p = !!e.target.closest('.card');
  if (p !== maq.painel) { maq.painel = p; maqPost({}); }
});
document.addEventListener('mousedown', e => {
  if (!maq.on || e.button !== 0) return;
  const g = e.target.closest('.galho[data-i]'), b = e.target.closest('button'), c = e.target.closest('.carga');
  if (g) return maqPor(+g.dataset.i, maq.quer);
  if (!b || b.disabled) return;
  if (b.dataset.p) { maqProduto(b.dataset.p); return maqMudou(); }
  if (b.id === 'maqX') maqPost({ sair: true });
  else if (b.id === 'maqIr') maqPost({ carga: [...maq.carga], ir: true });
  else if (c) maqPor(+c.dataset.i, +b.dataset.d);
});
document.addEventListener('keydown', e => { if (maq.on && (e.key === 'Escape' || e.key === 'Backspace')) maqPost({ sair: true }); });

// controle: {a}, {ls}... viram o desenho do botao, os mesmos do WHIP
const PADIMG = 'https://cfx-nui-whip_core/html/img/pad/';
const mudar = (e, h) => { if (e.dataset.h !== h) { e.innerHTML = h; e.dataset.h = h; } };   // so redesenha quando muda: os desenhos dos botoes nao piscam
const tecla = n => `<img class="pad" src="${PADIMG}${n}.svg" alt="${n.toUpperCase()}">`;
const comTeclas = s => s.replace(/\{([a-z_]+)\}/g, (_, n) => tecla(n));   // texto nosso, com <b> dentro
const teclas = s => comTeclas(esc(s));
let mesaHtml = '';
function maoMsg(m) {
  const e = $('mesaM');
  e.hidden = !m.on;
  if (!m.on) return;
  e.style.left = m.x * 100 + '%'; e.style.top = m.y * 100 + '%';
  e.className = m.pega ? 'pega' : '';
}
// bandeja de bolar (spec §23.8.0): para que serve a peca embaixo do cursor e a volta da tampa
function bandejaMsg(m) {
  $('mesa').hidden = !m.on;
  if (!m.on) return;
  $('insp').hidden = $('card').hidden = true;
  const w = innerWidth, h = innerHeight, g = m.guia, X = p => p.x * w, Y = p => p.y * h;
  let s = '';
  if (g && g.a) {
    const cx = X(g.a), cy = Y(g.a), r = Math.hypot(X(g.r) - cx, Y(g.r) - cy), k = Math.max(0, Math.min(1, g.k));
    s = `<circle cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="#fff" stroke-opacity=".3" stroke-width="6"/><circle cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="#5dff8f" stroke-width="6" stroke-linecap="round" pathLength="1" stroke-dasharray="${k} 1.1" transform="rotate(-90 ${cx} ${cy})"/>`;
  }
  $('mesaG').innerHTML = s;
  const novo = `<b>${teclas(m.fazer)}</b><span class="conta">${_T('{0} de {1} {2}', m.n, m.de, esc(m.varios))}</span>${m.aviso ? `<div class="aviso">${teclas(m.aviso)}</div>` : ''}<div class="fraco">` +
    (m.pad ? teclas(_T('{a} segura e arrasta · {dpad} pula · {x} muda de lugar · {b} para'))
      : _T('<kbd>Botão direito</kbd> muda de lugar · <kbd>Esc</kbd> para, o que está pronto fica com você')) + '</div>';
  if (novo !== mesaHtml) $('mesaA').innerHTML = mesaHtml = novo;   // so quando muda: os desenhos dos botoes nao piscam
}

// prensa: o anel enche a cada E e esvazia sozinho (mesmo jeito do pe de cabra no caixa eletronico)
// Anel do E, com o desenho do anel do WHIP (whip_core ui.css §6): a faixa enche em volta, a linha de fora e o tempo, a bola leva a tecla.
function faixaAnel(x) {   // faixa de 0 a x da volta, entre os raios 50 e 72, a partir do topo
  const g = Math.min(359.9, x * 360), p = (r, a) => `${(100 + r * Math.sin(a * Math.PI / 180)).toFixed(2)} ${(100 - r * Math.cos(a * Math.PI / 180)).toFixed(2)}`, l = g > 180 ? 1 : 0;
  return g < 1 ? '' : `M${p(72, 0)}A72 72 0 ${l} 1 ${p(72, g)}L${p(50, g)}A50 50 0 ${l} 0 ${p(50, 0)}Z`;
}
function forcaMsg(m) {
  if (!m.on) { $('forca').hidden = true; return; }
  $('forca').hidden = false;
  $('insp').hidden = $('maq').hidden = $('card').hidden = true;   // o anel fica sozinho na tela
  const falta = Math.max(0, Math.min(1, m.falta ?? 1));
  $('forca').className = (m.res === 'ok' || m.volta ? 'ok' : m.res ? 'fim' : falta < .3 ? 'tarde' : '') + (m.pad ? ' pad' : '');
  if (m.pad && !$('forcaK').lastElementChild.getAttribute('href')) $('forcaK').lastElementChild.setAttribute('href', PADIMG + 'a.svg');
  $('forcaA').setAttribute('d', faixaAnel(m.res === 'ok' || m.volta ? 1 : m.x));
  $('forcaT').setAttribute('stroke-dasharray', `${falta} 1`);
  mudar($('forcaL'), teclas(`${_T('Aperte {0} várias vezes', m.pad ? '{a}' : 'E')}`));
  $('forcaR').textContent = m.de > 1 ? _T('{0} de {1}', m.rod, m.de) : '';
  if (m.toque) { $('forcaK').classList.add('bate'); setTimeout(() => $('forcaK').classList.remove('bate'), 70); }
}

// ------------------------------------------------------------------ modo inspecionar
// Tudo em 3D no jogo (cursor do jogo, props com contorno). Aqui so o texto de ajuda e a barra de "segurando".
const insp = { on: false };
// Bala Gato (client/lab_gato.lua): aviso de quem caiu e os sons que so ele ouve, feitos aqui (sem arquivo).
let ruido = null;
function gatoSom(nome, pan, vol) {
  audio = audio || new AudioContext();
  const a = audio, t0 = a.currentTime + 0.02, sai = a.createGain(), lado = a.createStereoPanner();
  sai.gain.value = vol * 2.6; lado.pan.value = Math.max(-1, Math.min(1, pan)); sai.connect(lado).connect(a.destination);
  const env = (g, pts) => { g.gain.setValueAtTime(0, t0); pts.forEach(([t, v]) => g.gain.linearRampToValueAtTime(v, t0 + t)); };
  const chiado = (t, dur, filtro, freq, q, forte) => {
    if (!ruido) { ruido = a.createBuffer(1, a.sampleRate * 2, a.sampleRate); const d = ruido.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1; }
    const n = a.createBufferSource(), f = a.createBiquadFilter(), g = a.createGain();
    n.buffer = ruido; n.loop = true; f.type = filtro; f.frequency.value = freq; f.Q.value = q;
    g.gain.setValueAtTime(0, t0 + t); g.gain.linearRampToValueAtTime(forte, t0 + t + dur * 0.25); g.gain.linearRampToValueAtTime(0, t0 + t + dur);
    n.connect(f).connect(g).connect(sai); n.start(t0 + t, Math.random()); n.stop(t0 + t + dur + 0.05);
  };
  if (nome === 'miado') {   // "mi-au": a nota sobe e cai, com duas ressonancias de garganta abrindo e fechando
    const k = 0.9 + Math.random() * 0.25, o = a.createOscillator(), g = a.createGain(), dur = 0.85;
    o.type = 'sawtooth';
    [[0, 460], [0.18, 760], [0.45, 700], [dur, 390]].forEach(([t, f], i) => i ? o.frequency.linearRampToValueAtTime(f * k, t0 + t) : o.frequency.setValueAtTime(f * k, t0));
    [[[500, 1300, 800], 1.0], [[2300, 1900, 1100], 0.5]].forEach(([fs, v]) => {
      const f = a.createBiquadFilter(), fg = a.createGain();
      f.type = 'bandpass'; f.Q.value = 5; fg.gain.value = v;
      f.frequency.setValueAtTime(fs[0], t0); f.frequency.linearRampToValueAtTime(fs[1], t0 + 0.35); f.frequency.linearRampToValueAtTime(fs[2], t0 + dur);
      o.connect(f).connect(fg).connect(g);
    });
    env(g, [[0.08, 0.22], [0.4, 0.30], [dur, 0]]);
    g.connect(sai); o.start(t0); o.stop(t0 + dur + 0.05);
  } else if (nome === 'passos') {
    for (let i = 0; i < 5; i++) chiado(i * 0.52 + Math.random() * 0.04, 0.13, 'lowpass', 260, 1, 0.18 + i * 0.09);
  } else if (nome === 'sussurro') {
    for (let t = 0; t < 1.9; t += 0.13 + Math.random() * 0.12) chiado(t, 0.12 + Math.random() * 0.1, 'bandpass', 1800 + Math.random() * 2200, 3, 0.10 + Math.random() * 0.10);
  } else if (nome === 'vibra') {
    [0, 0.75].forEach(t => {
      const o = a.createOscillator(), f = a.createBiquadFilter(), g = a.createGain();
      o.type = 'square'; o.frequency.value = 158; f.type = 'lowpass'; f.frequency.value = 420;
      g.gain.setValueAtTime(0, t0 + t); g.gain.linearRampToValueAtTime(0.10, t0 + t + 0.02); g.gain.setValueAtTime(0.10, t0 + t + 0.42); g.gain.linearRampToValueAtTime(0, t0 + t + 0.45);
      o.connect(f).connect(g).connect(sai); o.start(t0 + t); o.stop(t0 + t + 0.5);
    });
  }
  setTimeout(() => lado.disconnect(), 4000);
}
function gatoMsg(m) {
  if (m.som) { gatoSom(m.som, m.pan || 0, m.vol || 0.5); return; }
  const el = $('gato'), txt = m.caido > 0 ? `<span>${_T('Você passou mal e não consegue levantar. Passa em <b>{0}:{1}</b>, ou com ajuda.', Math.floor(m.caido / 60), String(m.caido % 60).padStart(2, '0'))}</span>` : '';
  el.hidden = !txt;
  if (el.dataset.t !== txt) { el.dataset.t = txt; el.innerHTML = txt; }
}

// viagem dos cogumelos (client/cog_viagem.lua): vinheta do mau barato, aviso de quem caiu e o som, feito aqui (sem arquivo):
// zumbido grave de duas notas quase iguais (batem devagar) que respira com a forca; no mau barato, coracao.
let viag = null;
function viagemMsg(m) {
  const el = $('viagem');
  if (!m.on) {
    el.hidden = true; el.className = '';
    if (viag) { const v = viag; viag = null; v.g.gain.setTargetAtTime(0, audio.currentTime, 0.4); setTimeout(() => v.nos.forEach(n => n.stop()), 2500); }
    return;
  }
  el.hidden = false; el.classList.toggle('mau', !!m.mau);
  const txt = m.caido > 0 ? `<span>${_T('Você está em pânico e não consegue levantar. Passa em <b>{0}:{1}</b>, ou com um calmante.', Math.floor(m.caido / 60), String(m.caido % 60).padStart(2, '0'))}</span>` : '';
  if (el.dataset.t !== txt) { el.dataset.t = txt; el.innerHTML = txt; }
  audio = audio || new AudioContext();
  if (!viag) {
    const g = audio.createGain(), o1 = audio.createOscillator(), o2 = audio.createOscillator(), lfo = audio.createOscillator(), lg = audio.createGain(), meio = audio.createGain();
    o1.frequency.value = 55; o2.frequency.value = 55.6; lfo.frequency.value = 0.11; lg.gain.value = 0.35; meio.gain.value = 0.65; g.gain.value = 0;
    lfo.connect(lg).connect(meio.gain); o1.connect(meio); o2.connect(meio); meio.connect(g).connect(audio.destination);
    [o1, o2, lfo].forEach(n => n.start());
    viag = { g, nos: [o1, o2, lfo], bate: 0 };
  }
  viag.g.gain.setTargetAtTime(0.11 * (m.f || 0), audio.currentTime, 0.6);
  if (m.mau && performance.now() >= viag.bate) {   // tum-tum
    viag.bate = performance.now() + 860;
    [0, 0.17].forEach((quando, i) => {
      const o = audio.createOscillator(), g = audio.createGain(), t = audio.currentTime + quando;
      o.frequency.setValueAtTime(70, t); o.frequency.exponentialRampToValueAtTime(38, t + 0.12);
      g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(i ? 0.16 : 0.24, t + 0.015); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.16);
      o.connect(g).connect(audio.destination); o.start(t); o.stop(t + 0.2);
    });
  }
}

// regando: quanto de agua a terra tem agora, com a faixa boa marcada
function nivelAgua(a) {
  const st = a.v > a.hi ? ['ruim', _T('Encharcou')] : a.v >= a.lo ? ['bom', _T('No ponto|medida')] : ['baixo', _T('Seca')];
  return `<div class="rega ${st[0]}"><span>${st[1]}</span><div class="trk"><div class="ideal" style="left:${a.lo}%;width:${a.hi - a.lo}%"></div><i style="width:${pct(a.v)}%"></i></div><b>${pct(a.v)}%</b></div>` + (a.tem == null ? '' : `<div class="regador${a.seco ? ' seco' : ''}">${a.seco ? _T('Regador vazio') : _T('Regador: {0} L', a.tem)}</div>`);
}
let cartaoPlanta = null, aguaViva = null;   // regando: o painel mostra a agua de agora, sem esperar o servidor
function pintarPlanta() { planta(aguaViva === null ? cartaoPlanta : { ...cartaoPlanta, agua: aguaViva }); }
function inspMsg(m) {
  const viva = m.on && m.agua ? Math.floor(m.agua.v) : null;
  if (viva !== aguaViva) { aguaViva = viva; if (cartaoPlanta && viva !== null && !$('card').hidden) pintarPlanta(); }
  insp.on = !!m.on;
  $('insp').hidden = !m.on;
  $('card').classList.toggle('lado', !!m.on);
  if (!m.on) return;
  const fimPad = m.corta ? _T('{ls} mira · {dpad} pula · {rs} gira · {lt} {rt} aproxima · {b} sai') : m.agua ? _T('{rs} gira · {lt} {rt} aproxima · {b} sai') : _T('{ls} move · {rs} gira · {lt} {rt} aproxima · {b} sai');
  if (!$('ajT')) $('ajuda').innerHTML = '<div id="ajT"></div><div id="ajB"></div>';
  mudar($('ajT'), comTeclas((m.ajuda || []).map(t => `<div>${t}${m.total > 1 ? ` <b class="conta">${m.feitos}/${m.total}</b>` : ''}${m.erros ? ` <b class="erros">${_T('{0} bud(s) cortado(s)</b>', m.erros)}` : ''}</div>`).join('') +
    `<div class="fraco">${m.fim || m.pad && fimPad || _T('<kbd>W</kbd><kbd>S</kbd> sobe e desce · <kbd>A</kbd><kbd>D</kbd> gira · roda aproxima · <kbd>Esc</kbd> ou segure <kbd>Espaço</kbd> para sair')}</div>`));
  $('ajB').innerHTML = (m.agua ? nivelAgua(m.agua) : `<div class="segura${m.segura > 0 ? '' : ' zero'}"><i style="width:${Math.round((m.segura || 0) * 100)}%"></i></div>`);
}

// irrigador: estalo do braco batendo + chiado curto da agua (vol 0 a 1, pela distancia)
function somIrriga(vol) {
  audio = audio || new AudioContext();
  const t = audio.currentTime;
  for (const [dur, tipo, freq, ganho, ini] of [[0.02, 'bandpass', 2300, 0.10, 0], [0.24, 'highpass', 3800, 0.022, 0.03]]) {
    const n = Math.floor(audio.sampleRate * dur), buf = audio.createBuffer(1, n, audio.sampleRate), x = buf.getChannelData(0);
    for (let i = 0; i < n; i++) x[i] = (Math.random() * 2 - 1) * Math.sin(Math.PI * Math.min(1, i / n + 0.35)) * (1 - i / n);
    const s = audio.createBufferSource(), f = audio.createBiquadFilter(), g = audio.createGain();
    s.buffer = buf; f.type = tipo; f.frequency.value = freq; g.gain.value = ganho * vol;
    s.connect(f).connect(g).connect(audio.destination); s.start(t + ini);
  }
}

// canteiro de cogumelos: terra caindo, po, bloco assentando e borrifada (client/cog_cena.lua)
const SOM_SOLO = { terra: [[.22, 'bandpass', 900, .050, 0], [.16, 'highpass', 3000, .010, .02]], po: [[.10, 'highpass', 5200, .014, 0]], bloco: [[.20, 'lowpass', 220, .40, 0], [.26, 'bandpass', 1100, .045, .02]], estalo: [[.02, 'bandpass', 1500, .16, 0], [.05, 'lowpass', 500, .16, .01]], raiz: [[.05, 'bandpass', 700, .24, 0], [.20, 'bandpass', 1300, .070, .03], [.24, 'highpass', 3200, .016, .08]], spray: [[.03, 'bandpass', 1700, .10, 0], [.24, 'highpass', 4600, .050, .03]] };
function somSolo(qual) {
  audio = audio || new AudioContext();
  const t = audio.currentTime;
  for (const [dur, tipo, freq, ganho, ini] of SOM_SOLO[qual]) {
    const n = Math.floor(audio.sampleRate * dur), buf = audio.createBuffer(1, n, audio.sampleRate), x = buf.getChannelData(0);
    for (let i = 0; i < n; i++) x[i] = (Math.random() * 2 - 1) * Math.min(1, i / n * 8) * (1 - i / n) * (.7 + .3 * Math.random());
    const s = audio.createBufferSource(), f = audio.createBiquadFilter(), g = audio.createGain();
    s.buffer = buf; f.type = tipo; f.frequency.value = freq * (.88 + .24 * Math.random()); g.gain.value = ganho;
    s.connect(f).connect(g).connect(audio.destination); s.start(t + ini);
  }
}

// som da tesoura feito aqui (sem arquivo): dois estalos curtos de ruido agudo
let audio = null;
function somCorte() {
  audio = audio || new AudioContext();
  const n = Math.floor(audio.sampleRate * 0.03), buf = audio.createBuffer(1, n, audio.sampleRate), x = buf.getChannelData(0);
  for (let i = 0; i < n; i++) x[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / n, 3);
  [[0, 3200, .10], [.05, 5200, .16]].forEach(([t, hz, vol]) => {
    const s = audio.createBufferSource(), f = audio.createBiquadFilter(), g = audio.createGain();
    s.buffer = buf; f.type = 'bandpass'; f.frequency.value = hz; f.Q.value = 1.2; g.gain.value = vol;
    s.connect(f).connect(g).connect(audio.destination); s.start(audio.currentTime + t);
  });
}

window.addEventListener('message', e => {
  const m = e.data || {};
  if (m.tema) document.body.classList.toggle('escuro', m.tema === 'escuro');
  if (m.action === 'rot') {   // rotulos das cenas de mao dos cogumelos (client/cog_cena.lua): nome das pecas e o passo, no ponto da tela onde o objeto esta
    let r = $('rot');
    if (!r) { r = document.createElement('div'); r.id = 'rot'; document.body.appendChild(r); }
    r.innerHTML = (m.l || []).map(x => `<span class="${x.g ? 'g' : ''}" style="left:${+x.x}%;top:${+x.y}%;${x.c ? 'color:' + esc(x.c) : ''}">${esc(x.t)}</span>`).join('');
    return;
  }
  if (m.action === 'postit') { postitMsg(m); return; }
  if (m.action === 'labq') { labqMsg(m); return; }
  if (m.action === 'caderno') { cadMsg(m); return; }
  if (m.action === 'hide') { $('card').hidden = true; return; }
  if (m.action === 'show' && m.data) {
    cartaoPlanta = m.data.tipo === 'planta' ? m.data : null;
    if (cartaoPlanta) pintarPlanta(); else if (m.data.tipo === 'equip') equip(m.data); else varal(m.data);
    $('card').hidden = false;
    return;
  }
  if (m.action === 'solo') {
    const s = SOLO[m.nota];
    $('solo').hidden = !s;
    if (s) { $('solo').className = 'solo ' + s[1]; $('solo').innerHTML = `<i></i>${s[0]}${m.k ? `<b>${Math.round(m.k * 100)}%</b>` : ''}`; }
    return;
  }
  if (m.action === 'aguaAdm') { aguaAdm(m); return; }
  if (m.action === 'cav') { cavMsg(m); return; }
  if (m.action === 'prat') { pratMsg(m); return; }
  if (m.action === 'som') { if (m.som === 'corte') somCorte(); else if (m.som === 'irriga') somIrriga(m.vol); else if (SOM_SOLO[m.som]) somSolo(m.som); return; }
  if (m.action === 'insp') { inspMsg(m); return; }
  if (m.action === 'viagem') { viagemMsg(m); return; }
  if (m.action === 'gato') { gatoMsg(m); return; }
  if (m.action === 'maq') { maqMsg(m); return; }
  if (m.action === 'pad') { if (cad.on) cadPad(m); else if (cav.on) cavPad(m); else if (prat.on) pratPad(m); else maqPad(m); return; }
  if (m.action === 'padDevice') { if (cad.on) cadAparelho(!!m.pad); else if (cav.on) cavAparelho(!!m.pad); else if (prat.on) pratAparelho(!!m.pad); else if (maq.on) maqMsg({ on: true, pad: m.pad }); return; }
  if (m.action === 'bandMao') { maoMsg(m); return; }
  if (m.action === 'bandeja') { bandejaMsg(m); return; }
  if (m.action === 'forca') { forcaMsg(m); return; }
});

// ---------------------------------------------------------------- lab: quimica v2 (client/lab_quimica.lua)
const LABQ_TECLA = { clique: '<i class="rato e"></i>', segura: '<i class="rato e seg"></i>', direito: '<i class="rato d"></i>' };
const LABQ_GOTA = { ok: ['ok', '✓'], cedo: ['quase', '½'], tarde: ['quase', '1½'], errada: ['ruim', '2'] };
let labqT = 0, labqP = 0;
function labqMsg(m) {
  if (m.on === false) { $('labq').hidden = true; $('labqAnel').hidden = true; $('labqC').innerHTML = ''; $('labqN').textContent = ''; $('labqP').hidden = true; return; }
  if (m.papel) {   // tira de papel de teste: a cor da mistura e o que ela diz
    const p = $('labqP');
    p.firstElementChild.style.setProperty('--t', `rgb(${(m.tinta || [200, 200, 200]).join(',')})`);
    p.lastElementChild.textContent = m.papel;
    p.hidden = false;
    p.getAnimations().forEach(x => x.cancel());
    p.animate([{ opacity: 0, transform: 'translate(-50%, 12px)' }, { opacity: 1, transform: 'translate(-50%, 0)' }], { duration: 250 });
    clearTimeout(labqP); labqP = setTimeout(() => { p.hidden = true; }, 9000);
  }
  if (m.on) $('labq').hidden = false;
  if (m.guia) $('labqG').innerHTML = m.guia.map(g => `<span class="g">${LABQ_TECLA[g[0]] || `<kbd>${g[0]}</kbd>`} ${g[1]}</span>`).join('');
  if ('nome' in m) $('labqN').textContent = m.nome || '';
  if (m.anel) {   // o circulo branco fecha no anel rosa em `ms` (k = 1) e passa um pouco
    const a = $('labqAnel'), f = $('labqF');
    clearTimeout(labqT);
    a.className = ''; a.hidden = false;
    a.style.left = `${m.anel.x * 100}%`; a.style.top = `${m.anel.y * 100}%`;
    $('labqT').textContent = m.anel.tecla;
    f.getAnimations().forEach(x => x.cancel());
    f.animate([{ r: '56px' }, { r: '24px', offset: 0.8 }, { r: '16px' }], { duration: m.anel.ms * 1.25, fill: 'forwards' });
  }
  if (m.caiu) {
    const r = LABQ_GOTA[m.caiu] || LABQ_GOTA.ok, a = $('labqAnel');
    a.className = r[0]; $('labqT').textContent = r[1];
    $('labqF').getAnimations().forEach(x => x.pause());
    clearTimeout(labqT); labqT = setTimeout(() => { a.hidden = true; }, 650);
    const n = m.gotas || {};
    $('labqC').innerHTML = [['fixador', _T('Fixador')], ['realce', _T('Realce')], ['calmante', _T('Calmante')]].filter(x => n[x[0]] > 0)
      .map(x => `<span class="gt ${x[0]}">${x[1]} <b>${String(n[x[0]]).replace('.', _T(','))}</b></span>`).join('');
  }
}

// ---------------------------------------------------------------- lab: post-it da receita (e o corpo dela no caderno)
const COR_ING = { rosa: 'rosa', azul: 'azul', ambar: 'ambar', neon: 'neon' };
function receitaHtml(r) {
  const li = (a, b) => `<li><span>${a}</span><b>${esc(b)}</b></li>`;
  return `<small>${_T('no pó')}</small><ul>${(r.gotas || []).map(g => li(esc(g[0]), `${g[1]} ${g[1] === '1' ? _T('gota') : _T('gotas')}`)).join('') || li(_T('sem aditivo'), '')}</ul>`
    + `<small>${_T('no medidor')}</small><ul>${(r.ml || []).map(g => li(`<i class="${COR_ING[g[0]] || ''}"></i>${esc(g[1])}`, `${g[2]} ml`)).join('')}</ul><p>${_T('Destilar: <b>{0}</b>', esc(r.ferve))}</p>`;
}
function postitMsg(m) {
  if (!m.on) { $('postit').hidden = true; return; }
  if (m.r) $('postit').innerHTML = `<h4><i class="${COR_ING[m.r.cor] || ''}"></i>${esc(m.r.titulo)}</h4>${receitaHtml(m.r)}${m.r.obs ? `<p class="obs">${m.r.obs.split('\n').map(l => `<span class="j${l[0]}">${esc(l.slice(1))}</span>`).join('')}</p>` : ''}`;
  $('postit').hidden = false;
}

// ---------------------------------------------------------------- pontos de agua (/drogasagua, so admin; client/agua.lua)
const aguaPost = d => fetch(`https://${RES}/aguaAdm`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(d) }).then(r => r.json()).catch(() => ({}));
let aguaL = [], aguaApaga = null, aguaAviso = '';
function aguaAdm(m) {
  $('aguaAdm').hidden = !m.on;
  if (!m.on) return;
  aguaL = m.lista || []; aguaApaga = null; aguaAviso = m.why || '';
  aguaPinta();
}
function aguaPinta() {
  $('aguaC').innerHTML = `<div class="aguaN"><input id="aguaNome" maxlength="40" placeholder="${_T('Nome do ponto (ex.: pia da casa 12)')}"><button data-a="novo" class="forte">${_T('Novo ponto')}</button></div>`
    + (aguaAviso ? `<p class="aguaAviso">${esc(aguaAviso)}</p>` : '')
    + (aguaL.length ? aguaL.map(p => `<div class="aguaP"><div><strong>${esc(p.nome)}</strong><small>${[p.x, p.y, p.z].map(v => (+v).toFixed(1)).join(' · ')}</small></div>
      <button data-a="ir" data-id="${+p.id}">${_T('Ir')}</button><button data-a="mover" data-id="${+p.id}">${_T('Mover')}</button><button data-a="apagar" data-id="${+p.id}" class="${aguaApaga === p.id ? 'perigo' : ''}">${aguaApaga === p.id ? _T('Confirmar') : _T('Apagar')}</button></div>`).join('') : `<p class="aguaVazio">${_T('Nenhum ponto marcado. Hidrantes, pias soltas, rio e mar já funcionam sem marcar.')}</p>`);
}
$('aguaAdm').addEventListener('click', async e => {
  if (e.target.id === 'aguaX') { aguaPost({ acao: 'fechar' }); return; }
  const b = e.target.closest('[data-a]');
  if (!b) return;
  const id = +b.dataset.id || 0, acao = b.dataset.a;
  if (acao === 'apagar' && aguaApaga !== id) { aguaApaga = id; aguaPinta(); return; }
  const r = await aguaPost({ acao, id, nome: acao === 'novo' ? $('aguaNome').value : '' });
  if (acao === 'apagar') { aguaL = r.lista || aguaL; aguaApaga = null; aguaAviso = r.why || ''; aguaPinta(); }
});
window.addEventListener('keydown', e => { if (e.key === 'Escape' && !$('aguaAdm').hidden) aguaPost({ acao: 'fechar' }); });
