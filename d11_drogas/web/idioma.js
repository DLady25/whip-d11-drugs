'use strict';
// d11_drogas: idioma das paginas. _T('texto em portugues', a, b) traduz e troca {0}, {1}... O dicionario e o de locales/<idioma>.lua.
// 'texto|contexto' separa duas traducoes da mesma palavra; sem traducao, some o contexto.
let IDIOMA = null;
const _T = (s, ...a) => ((IDIOMA && IDIOMA[s]) || s.replace(/\|[a-z]+$/, '')).replace(/\{(\d)\}/g, (_, n) => a[n] ?? '');
// pede ao client/idioma.lua ate ele responder (a pagina pode abrir antes do script); fora do jogo fica em portugues
const idiomaPronto = (async () => {
  if (!location.hostname.startsWith('cfx-nui-')) return;
  for (let i = 0; i < 60; i++) {
    try {
      const r = await fetch(`https://${location.hostname.slice(8)}/idioma`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
      if (r.ok) { IDIOMA = (await r.json()).lang || null; return; }
    } catch { /* ainda nao */ }
    await new Promise(ok => setTimeout(ok, 500));
  }
})();
// abre os scripts da pagina so depois do idioma; o que o jogo mandar antes disso espera e chega na ordem
async function idiomaAbre(lista) {
  const fila = [], guarda = e => fila.push(e.data);
  window.addEventListener('message', guarda);
  await idiomaPronto;
  const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  while (w.nextNode()) { const x = w.currentNode, k = x.data.trim(); if (k && IDIOMA && IDIOMA[k]) x.data = IDIOMA[k]; }
  for (const src of lista) await new Promise(ok => { const s = document.createElement('script'); s.src = src; s.onload = s.onerror = ok; document.body.append(s); });
  window.removeEventListener('message', guarda);
  fila.forEach(data => window.dispatchEvent(new MessageEvent('message', { data })));
}
