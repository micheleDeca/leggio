// I testi dell'app nella lingua scelta. Nel codice sono in italiano; le traduzioni stanno in lingue/<codice>.json.
let voci = {};
try { voci = await (await fetch('/lingua.json')).json(); } catch { /* resta l'italiano */ }

export const lingua = voci['@codice'] ?? 'it';
/** Il testo tradotto. {0}, {1}… sono i valori da mettere dentro. Dopo una | si dice di che significato si parla: 'Annulla|chiudi'. */
export const t = (testo, ...valori) => (voci[testo] ?? testo.replace(/\|[a-z]+$/, '')).replace(/\{(\d)\}/g, (_, i) => valori[i] ?? '');

/** Il nome di una lingua, scritto nella lingua dell'app oppure in un'altra. */
export function nomeLingua(codice, in_ = lingua) {
  try {
    const nome = new Intl.DisplayNames([in_], { type: 'language' }).of(codice) ?? codice;
    return ['en', 'de'].includes(in_) ? nome : nome.toLocaleLowerCase(in_);
  } catch { return codice; }
}

// I testi scritti in index.html e in stile.css.
document.documentElement.lang = lingua;
const w = document.createTreeWalker(document.body, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT);
while (w.nextNode()) {
  const n = w.currentNode;
  if (n.nodeType === 3) { if (n.data.trim()) n.data = n.data.replace(n.data.trim(), t(n.data.trim())); continue; }
  for (const a of ['title', 'aria-label', 'placeholder']) if (n.hasAttribute(a)) n.setAttribute(a, t(n.getAttribute(a)));
}
document.documentElement.style.setProperty('--t-aggiusta', JSON.stringify(t('Aggiusta')));
document.documentElement.style.setProperty('--t-aggiusta-claude', JSON.stringify(t('Aggiusta con Claude')));
