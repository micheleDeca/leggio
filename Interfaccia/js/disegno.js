// I disegni che Claude fa per gli appunti. Arrivano come SVG dentro la risposta: qui si ripuliscono, si misurano le scritte
// e si preparano per la pagina. Negli appunti restano come una figura qualsiasi, con il file accanto agli altri della pagina.
import { el, idNuovo } from './ponte.js';

/** Le istruzioni per Claude. I colori sono quelli di Leggio. */
export const COME_DISEGNARE = `Un disegno è un solo elemento <svg> dentro un blocco che comincia con \`\`\`svg e finisce con \`\`\`.
Prima di scriverlo decidi l'unica idea che deve far capire in pochi secondi, e la forma che la mostra meglio: riquadri e frecce per processi e architetture, assi e curve per funzioni e andamenti, oggetti semplici per le cose concrete, passi numerati per le procedure, due metà affiancate per i confronti. Mostra il meccanismo, non riscrivere il testo dentro dei riquadri.
- viewBox="0 0 640 H", con H tra 240 e 560: solo lo spazio che serve. Niente width e height. Lascia 20 di margine da ogni lato e non disegnare il fondo, che è bianco.
- Subito dentro metti <title>: la didascalia, al massimo 12 parole, che dice che cosa si deve notare.
- Stile piatto: forme geometriche semplici, angoli arrotondati (rx="10"), linee da 2 a 3. Niente ombre, sfumature, 3D, contorni neri o decorazioni. Le persone, se servono, sono una testa e due spalle.
- Colori: scritte #1D2321, scritte secondarie #5F6A66, forme piene #1C5F50 (con scritte bianche), forme medie #7FB09F, forme chiare #E3EFEA, linee e frecce #5F6A66, linee leggere #C6CFCA, superfici neutre #F1F4F2. L'accento #B4532F, con il suo fondo #FAEEE8, va solo sulla cosa che conta di più. Se servono altre categorie: #3A6EA5 con #E4EDF7, e #C9971C con #FBF3D9.
- Scritte: font-size="17" (18-20 per i titoletti, mai meno di 15), poche parole ciascuna, text-anchor="middle" se stanno al centro di una forma. Non indicare il carattere. SVG non va a capo: una riga è un <text>, due righe sono due <text> distanti 22.
- Una lettera è larga circa 0,56 volte il font-size: 20 lettere a 17 occupano 190. Calcola ogni scritta prima di metterla: il riquadro che la contiene dev'essere largo almeno 28 in più, e tra due scritte vicine devono restare almeno 12.
- Le frecce hanno la punta fatta con <marker>, partono e arrivano sul bordo delle forme e non passano sopra scritte o altre forme. L'etichetta di una freccia sta accanto alla linea, non sopra.
- Per le formule usa i simboli Unicode (σ, ≤, x², →) e per i pedici <tspan dy="5" font-size="13">, poi torna su con dy="-5". Niente LaTeX.
- Usa i numeri degli appunti, se ci sono. Se li inventi scrivi «valori di esempio» in un angolo.
- Solo attributi: niente <style>, class, script, immagini, foreignObject, animazioni o collegamenti.
Controlla che posizioni, frecce e numeri siano giusti: chi guarda ci studia un esame.`;

const AMMESSI = new Set('svg g defs title desc path rect circle ellipse line polyline polygon text tspan textPath marker linearGradient radialGradient stop clipPath mask pattern symbol use'.split(' '));
const NOME = /^disegno-[0-9a-f]{16}\.svg$/;
export const nomeNuovo = () => `disegno-${idNuovo().slice(0, 16)}.svg`;
/** Un disegno fatto in Leggio si riconosce dal nome del file. */
export const eDisegno = file => NOME.test(decodeURIComponent(file ?? '').split('/').pop());

/**
 * Da quello che ha scritto Claude, anche a metà, a un <svg> che si può mettere nella pagina: restano solo forme e scritte.
 * Null se non c'è ancora niente da vedere.
 */
export function pulisci(codice) {
  // Il lettore di HTML chiude da solo quello che manca, e in un documento a parte non parte e non si carica niente.
  const svg = new DOMParser().parseFromString(codice, 'text/html').querySelector('svg');
  if (!svg) return null;
  for (const n of [svg, ...svg.querySelectorAll('*')]) {
    if (!AMMESSI.has(n.localName)) { n.remove(); continue; }
    for (const a of [...n.attributes]) {
      const suo = a.localName === 'href' ? !a.value.trim().startsWith('#') : /^(on|class$|xml|src)/i.test(a.name) || /url\(\s*['"]?(?!['"]?#)|javascript:|expression\(|@import/i.test(a.value);
      if (suo) n.removeAttributeNode(a);
    }
    const carattere = n.getAttribute('font-family');
    if (carattere) { if (/mono|courier|menlo/i.test(carattere)) n.setAttribute('font-family', 'ui-monospace, Menlo, monospace'); else n.removeAttribute('font-family'); }
  }
  let v = (svg.getAttribute('viewBox') ?? '').trim().split(/[\s,]+/).map(Number);
  if (v.length !== 4 || !v.every(Number.isFinite)) v = [0, 0, parseFloat(svg.getAttribute('width')), parseFloat(svg.getAttribute('height'))];
  if (!(v[2] > 20 && v[3] > 20 && v[2] <= 6000 && v[3] <= 6000)) return null;
  if (![...svg.children].some(n => !n.matches('title, desc, defs'))) return null;
  misura(svg, v);
  svg.removeAttribute('style');
  svg.setAttribute('font-family', '-apple-system, BlinkMacSystemFont, system-ui, Roboto, "Segoe UI", sans-serif');
  return svg;
}
function misura(svg, v) {
  svg.setAttribute('viewBox', v.map(n => +n.toFixed(1)).join(' '));
  svg.setAttribute('width', Math.round(v[2]));
  svg.setAttribute('height', Math.round(v[3]));
}

/** Il disegno dentro un elemento suo: gli stili di Leggio non lo toccano, e i suoi nomi non si confondono con quelli della pagina. */
export function vivo(svg) {
  const d = el('div.vivo');
  d.attachShadow({ mode: 'open' }).append(svg);
  svg.style.cssText = 'display: block; width: 100%; height: 100%';
  return d;
}

const didascalia = svg => (svg.querySelector('title')?.textContent ?? '').replace(/\s+/g, ' ').replace(/[[\]\\]/g, '').trim().slice(0, 160);
export const scritto = svg => { const c = svg.cloneNode(true); c.removeAttribute('style'); return new XMLSerializer().serializeToString(c); };
export const inDati = codice => `data:image/svg+xml;charset=utf-8,${encodeURIComponent(codice)}`;

/**
 * Le scritte sono quello che a Claude viene peggio, perché non le vede. Qui si misurano davvero: quelle un po' più larghe della loro
 * forma si stringono, il foglio si allarga se una scritta esce. Restituisce quello che non si può sistemare da soli.
 */
export function rifinisci(svg) {
  const casa = el('div', { style: 'position: fixed; left: 0; top: 0; visibility: hidden; pointer-events: none' }), v = svg.getAttribute('viewBox').split(' ').map(Number);
  casa.attachShadow({ mode: 'open' }).append(svg);
  svg.style.cssText = `display: block; width: ${v[2]}px; height: ${v[3]}px`;
  document.body.append(casa);
  const guai = [];
  try {
    const dove = n => { const r = n.getBoundingClientRect(); return { x: r.left + v[0], y: r.top + v[1], l: r.width, h: r.height }; };
    const righe = [...svg.querySelectorAll('text')].filter(n => !n.closest('defs') && n.textContent.trim())
      .flatMap(n => { const s = [...n.querySelectorAll('tspan[x]')]; return s.length > 1 ? s.map(q => ({ n: q, tutta: n })) : [{ n, tutta: n }]; });
    const forme = [...svg.querySelectorAll('rect, circle, ellipse')].filter(n => !n.closest('defs, marker')).map(n => ({ ...dove(n), tonda: !n.matches('rect') })).filter(f => f.l > 24 && f.h > 12);
    for (const { n } of righe) {
      const q = dove(n), cx = q.x + q.l / 2, cy = q.y + q.h / 2;
      const forma = forme.filter(f => cx > f.x && cx < f.x + f.l && cy > f.y && cy < f.y + f.h && f.h > q.h * .8).sort((a, b) => a.l * a.h - b.l * b.h)[0];
      if (!forma) continue;
      const posto = forma.l * (forma.tonda ? .9 : 1) - 8;
      if (q.l <= posto) continue;
      const corpo = parseFloat(getComputedStyle(n).fontSize), nuovo = Math.floor(corpo * posto / q.l * 10) / 10;
      if (nuovo >= 12 && nuovo >= corpo * .72) n.setAttribute('font-size', nuovo);
      else guai.push(`la scritta «${n.textContent.trim()}» è larga ${Math.round(q.l)} ma la forma che la contiene è larga ${Math.round(forma.l)}`);
    }
    const posti = righe.map(r => ({ ...dove(r.n), testo: r.n.textContent.trim() }));
    posti.forEach((a, i) => posti.slice(i + 1).forEach(b => {
      const l = Math.min(a.x + a.l, b.x + b.l) - Math.max(a.x, b.x), h = Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y);
      if (l > 3 && h > Math.min(a.h, b.h) * .35 && a.testo !== b.testo) guai.push(`le scritte «${a.testo}» e «${b.testo}» si sovrappongono`);
    }));
    const lato = (da, a) => [Math.min(da, ...posti.map(p => p[a] - 10)), Math.max(da + v[a === 'x' ? 2 : 3], ...posti.map(p => p[a] + p[a === 'x' ? 'l' : 'h'] + 10))];
    const [x0, x1] = lato(v[0], 'x'), [y0, y1] = lato(v[1], 'y');
    if (x1 - x0 < v[2] * 1.5 && y1 - y0 < v[3] * 1.5) misura(svg, [x0, y0, x1 - x0, y1 - y0]);
  } finally { casa.remove(); svg.removeAttribute('style'); }
  return guai;
}

const DENTRO = /(?:```[\w-]*[ \t]*\n\s*)?(?:<\?xml[^>]*>\s*)?<svg\b[^]*?(?:<\/svg>|$)(?:\s*```(?!\w))?/g;
export const haDisegni = testo => testo.includes('<svg');
/** Mette al posto di ogni disegno in `testo` quello che dà `f(codice, numero, finito)`. */
export function sostituisci(testo, f) {
  let n = 0;
  return testo.replace(DENTRO, tutto => f(tutto.slice(tutto.indexOf('<svg'), tutto.includes('</svg>') ? tutto.lastIndexOf('</svg>') + 6 : undefined), n++, tutto.includes('</svg>')));
}

/** Un disegno finito, pronto da mostrare e da salvare: {codice, didascalia, guai}. */
export function finito(codice) {
  const svg = pulisci(codice);
  if (!svg) return null;
  const guai = rifinisci(svg);
  return { codice: scritto(svg), didascalia: didascalia(svg), guai };
}
export { didascalia };

/** Un'immagine come PNG in base64: serve a Word, che non legge gli SVG, e a Claude per vedere com'è venuto un disegno. */
export async function inPNG(src, lato = 1600) {
  const i = new Image();
  i.src = src;
  await i.decode();
  const k = Math.min(lato / Math.max(i.naturalWidth, i.naturalHeight), /svg/i.test(src.slice(-40)) || src.startsWith('data:image/svg') ? 4 : 1), c = document.createElement('canvas');
  c.width = Math.round(i.naturalWidth * k);
  c.height = Math.round(i.naturalHeight * k);
  const g = c.getContext('2d');
  g.fillStyle = '#fff';
  g.fillRect(0, 0, c.width, c.height);
  g.drawImage(i, 0, 0, c.width, c.height);
  return { dati: c.toDataURL('image/png').split(',')[1], misura: [i.naturalWidth, i.naturalHeight] };
}
