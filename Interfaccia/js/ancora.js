// Lega un'evidenziazione al testo in modo che sopravviva a una nuova esportazione da Notion.
// Il testo della pagina si vede come un'unica stringa; formule e figure contano come un carattere solo.
// Le formule che Leggio ha riconosciuto nel testo (`data-testo`) contano invece per quello che c'era scritto.

const ATOMI = '.mate, img, .figura-mancante';
const SALTA = '.innesto, .composta, button, .numero';
const SEGNAPOSTO = '\uFFFC';
const CONTESTO = 40;

export function mappa(radice) {
  const pezzi = [];
  let testo = '';
  (function visita(n) {
    if (n.nodeType === 3) {
      pezzi.push({ nodo: n, ini: testo.length, fine: testo.length + n.data.length });
      testo += n.data;
    } else if (n.nodeType === 1 && !n.matches(SALTA)) {
      if (n.matches('br')) testo += '\n';
      else if (n.matches(ATOMI)) {
        const suo = n.dataset.testo ?? SEGNAPOSTO;
        pezzi.push({ nodo: n, ini: testo.length, fine: testo.length + suo.length, atomo: true });
        testo += suo;
      } else n.childNodes.forEach(visita);
    }
  })(radice);
  return { testo, pezzi };
}

/** Da una selezione alla posizione nel testo. */
export function daIntervallo(radice, r) {
  const { testo, pezzi } = mappa(radice);
  let ini = Infinity, fine = -1;
  for (const p of pezzi) {
    if (!r.intersectsNode(p.nodo)) continue;
    let a = p.ini, b = p.fine;
    if (!p.atomo) {
      if (p.nodo === r.startContainer) a = p.ini + r.startOffset;
      if (p.nodo === r.endContainer) b = p.ini + r.endOffset;
    }
    if (b > a) { ini = Math.min(ini, a); fine = Math.max(fine, b); }
  }
  if (fine < 0) return null;
  while (ini < fine && /\s/.test(testo[ini])) ini++;
  while (fine > ini && /\s/.test(testo[fine - 1])) fine--;
  return fine > ini ? ancora(testo, ini, fine) : null;
}

export function daNodo(radice, nodo) {
  const { testo, pezzi } = mappa(radice);
  const p = pezzi.find(p => p.nodo === nodo);
  return p ? ancora(testo, p.ini, p.fine) : null;
}

/** Da due posizioni nel testo. */
export const daPosti = (radice, ini, fine) => ancora(mappa(radice).testo, ini, fine);

export const ancora = (testo, ini, fine) => ({
  ini, fine, testo: testo.slice(ini, fine),
  prima: testo.slice(Math.max(0, ini - CONTESTO), ini), dopo: testo.slice(fine, fine + CONTESTO),
});

function senzaSpazi(testo) {
  let s = '';
  const posti = [];
  for (let i = 0; i < testo.length; i++) if (!/\s/.test(testo[i])) { s += testo[i]; posti.push(i); }
  return { s, posti };
}

/** Ritrova un'ancora in un testo che può essere cambiato. Dà {ini, fine} oppure null. */
export function ritrova(testo, a) {
  if (testo.slice(a.ini, a.fine) === a.testo && testo.slice(Math.max(0, a.ini - CONTESTO), a.ini) === a.prima) return { ini: a.ini, fine: a.fine };
  const { s, posti } = senzaSpazi(testo);
  const cerca = senzaSpazi(a.testo).s, prima = senzaSpazi(a.prima).s, dopo = senzaSpazi(a.dopo).s;
  if (!cerca) return null;
  let migliore = null, voto = -Infinity;
  for (let i = s.indexOf(cerca); i >= 0; i = s.indexOf(cerca, i + 1)) {
    let v = 0;
    while (v < prima.length && s[i - 1 - v] === prima[prima.length - 1 - v]) v++;
    let d = 0;
    while (d < dopo.length && s[i + cerca.length + d] === dopo[d]) d++;
    const totale = v + d - Math.abs(posti[i] - a.ini) / testo.length;
    if (totale > voto) { voto = totale; migliore = i; }
  }
  // Una parola corta o una figura, da sola, non basta a dire che il punto è quello giusto.
  if (migliore === null || (cerca.length < 12 && voto < 6)) return null;
  return { ini: posti[migliore], fine: posti[migliore + cerca.length - 1] + 1 };
}

/** Avvolge il testo fra due posizioni. `crea()` dà un nuovo <mark>, `segna(nodo)` tratta formule e figure. */
export function avvolgi(radice, ini, fine, crea, segna) {
  const { pezzi } = mappa(radice);
  for (const p of pezzi) {
    if (p.fine <= ini || p.ini >= fine) continue;
    if (p.atomo) { segna(p.nodo); continue; }
    let n = p.nodo;
    const a = Math.max(ini, p.ini) - p.ini, b = Math.min(fine, p.fine) - p.ini;
    if (!n.data.slice(a, b).trim() && !n.parentNode.matches('p, li, em, strong, a, code, td, th, h1, h2, h3, h4, span')) continue;
    if (b < n.data.length) n.splitText(b);
    if (a > 0) n = n.splitText(a);
    const m = crea();
    n.replaceWith(m);
    m.append(n);
  }
}

export function scarta(mark) {
  const p = mark.parentNode;
  mark.replaceWith(...mark.childNodes);
  p.normalize();
}

/** L'intervallo del documento che corrisponde a due posizioni nel testo. */
export function intervallo(radice, ini, fine) {
  const { pezzi } = mappa(radice);
  const r = document.createRange();
  const da = pezzi.find(p => p.fine > ini), a = pezzi.findLast(p => p.ini < fine);
  if (!da || !a) return null;
  da.atomo ? r.setStartBefore(da.nodo) : r.setStart(da.nodo, Math.max(0, ini - da.ini));
  a.atomo ? r.setEndAfter(a.nodo) : r.setEnd(a.nodo, Math.min(a.nodo.data.length, fine - a.ini));
  return r;
}

/** Il punto del testo in quella posizione dello schermo, come [nodo, posto]. */
export function cursore(x, y) {
  const p = document.caretPositionFromPoint?.(x, y);
  if (p) return [p.offsetNode, p.offset];
  const r = document.caretRangeFromPoint?.(x, y);
  return r && [r.startContainer, r.startOffset];
}

// Dopo queste il punto non chiude la frase.
const ABBREVIATA = /(?:^|[\s(])(?:es|cfr|cf|fig|tab|eq|sez|sec|cap|pag|pp|vol|vs|al|e\.g|i\.e|n|nr|art|dott|prof|sig|ing|dr|mr|mrs)\.\s*$/i;
const divisore = new Intl.Segmenter(undefined, { granularity: 'sentence' });
/** Le frasi di un testo, come [ini, fine], senza gli spazi attorno. */
export function frasi(testo) {
  const tagli = [];
  for (const { segment, index } of divisore.segment(testo)) {
    const prima = tagli.at(-1);
    if (prima && ABBREVIATA.test(testo.slice(...prima))) prima[1] = index + segment.length;
    else tagli.push([index, index + segment.length]);
  }
  return tagli.map(([a, b]) => { while (a < b && /\s/.test(testo[a])) a++; while (b > a && /\s/.test(testo[b - 1])) b--; return [a, b]; }).filter(([a, b]) => b > a);
}

/** Il testo come va dato a Claude o al traduttore: formule in LaTeX, un a capo tra i blocchi. */
export function leggibile(radice, ini = 0, fine = Infinity) {
  let fuori = '', blocco = null, ultimo = -1;
  for (const p of mappa(radice).pezzi) {
    if (p.fine <= ini || p.ini >= fine) continue;
    const suo = p.nodo.parentElement.closest('p, li, td, th, h1, h2, h3, h4, pre, figcaption, blockquote, figure');
    if (blocco && suo !== blocco && fuori && !/\s$/.test(fuori)) fuori += suo?.matches('td, th') && suo.parentNode === blocco.parentNode ? ' | ' : '\n';
    else if (ultimo >= 0 && p.ini > ultimo && !/\s$/.test(fuori)) fuori += '\n';
    blocco = suo;
    ultimo = p.fine;
    if (p.atomo) fuori += p.nodo.dataset.testo && !p.nodo.originale ? p.nodo.dataset.testo : p.nodo.dataset?.tex ? `$${p.nodo.dataset.tex}$` : p.nodo.matches('img') ? '[figura]' : '';
    else fuori += p.nodo.data.slice(Math.max(0, ini - p.ini), Math.min(p.nodo.data.length, fine - p.ini));
  }
  return fuori.replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').trim();
}
