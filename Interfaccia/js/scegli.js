// Scegliere che cosa non deve mancare nel ripasso. Finché è acceso, un clic su un titolo o su una frase lo mette o lo toglie.
import { $, el, icona, sulTablet } from './ponte.js';
import { t } from './lingua.js';
import { app, inPagine } from './stato.js';
import { mappa, frasi, cursore, intervallo } from './ancora.js';
import { scegli, quantiScelti, scordaScelte, quandoCambiano } from './segni.js';
import * as bolla from './bolla.js';
import * as ripasso from './ripasso.js';
import './penna.js';   // il suo ascolto dei clic deve venire prima: dopo un tratto ne arriva uno che non conta

const T = $('#testo'), S = $('#scegli');
const FOGLIA = 'p, li, td, th, h1, h2, h3, h4, pre, figcaption, blockquote', TITOLO = 'h1, h2, h3, h4';

export const acceso = () => !S.hidden;
export function accendi() {
  if (!app.pagina) return;
  bolla.chiudi();
  getSelection().removeAllRanges();
  S.hidden = false;
  document.body.classList.add('scegli');
  disegna();
}
export function spegni() {
  if (!acceso()) return;
  S.hidden = true;
  document.body.classList.remove('scegli');
  illumina(null);
}

/** La barra in alto cambia finché si sceglie: quanti sono, e che cosa farne. */
function disegna() {
  if (!acceso()) return;
  const n = quantiScelti(), fare = n && ripasso.daFare();
  S.replaceChildren(...[
    el('span.che', {}, icona('ripasso'), el('span', {}, sulTablet ? t('Tocca i titoli e le frasi che non devono mancare') : t('Clicca i titoli e le frasi che non devono mancare'))),
    el('span.quanti', { role: 'status' }, n ? n === 1 ? t('1 scelto') : t('{0} scelti', n) : ''),
    n > 0 && el('button.leva', { onclick: scordaScelte }, t('Togli tutti')),
    !!fare && el('button.pieno', { onclick: () => { spegni(); ripasso.conScelti(); } }, fare === 'prepara' ? t('Prepara il ripasso') : t('Aggiungili al ripasso')),
    el('button', { onclick: spegni }, t('Fine'))].filter(Boolean));
}
quandoCambiano(disegna);

// ── Che cosa c'è sotto il puntatore ─────────────────────────

/** Il punto del testo in quella posizione, come [pezzo, posto]. Una formula conta come un carattere solo. */
function pezzoSotto(pezzi, x, y, nodo) {
  // Una formula aggiustata sta davanti a quella vera, che è nascosta.
  const mate = nodo.closest('.composta')?.nextElementSibling ?? nodo.closest('.mate');
  if (mate) { const p = pezzi.find(p => mate.contains(p.nodo)); return p && [p, p.ini]; }
  const c = cursore(x, y), p = c && pezzi.find(p => p.nodo === c[0]);
  return p && [p, p.ini + Math.min(c[1], p.nodo.data?.length ?? 0)];
}
const quella = (tutte, i) => tutte.find(f => i >= f.ini && i <= f.fine) ?? tutte.findLast(f => f.ini <= i) ?? tutte[0];

/** {radice, ini, fine, tipo}: il titolo intero, la riga di una tabella, il codice, oppure una frase sola. */
function negliAppunti(x, y, nodo) {
  const blocco = nodo.closest('#testo > *');
  if (!(blocco?.dataset.b >= 0)) return null;
  const intero = nodo.closest(TITOLO) ?? nodo.closest('tr') ?? nodo.closest('pre');
  if (intero) return { radice: intero, ini: 0, fine: mappa(intero).testo.length, tipo: intero.matches(TITOLO) ? 'titolo' : 'frase' };
  const radice = nodo.closest(FOGLIA) ?? nodo.closest('.mate')?.parentElement;
  if (!radice || radice === T) return nodo.closest('.mate') ? { radice: T, nodo: nodo.closest('.mate'), tipo: 'frase' } : null;
  const { testo, pezzi } = mappa(radice), qui = pezzoSotto(pezzi, x, y, nodo);
  if (!qui) return null;
  // Un punto di elenco può averne altri dentro: conta solo il testo suo.
  const mia = radice.closest(FOGLIA), suo = p => p.nodo.parentElement.closest(FOGLIA) === mia;
  const i = pezzi.indexOf(qui[0]);
  let a = i, b = i;
  while (a > 0 && suo(pezzi[a - 1])) a--;
  while (b < pezzi.length - 1 && suo(pezzi[b + 1])) b++;
  const da = pezzi[a].ini, tutte = frasi(testo.slice(da, pezzi[b].fine)).map(([ini, fine]) => ({ ini: da + ini, fine: da + fine }));
  return tutte.length ? { radice, ...quella(tutte, qui[1]), tipo: 'frase' } : null;
}

/** Nei PDF non ci sono paragrafi, solo righe sul foglio: si ricostruiscono da grandezza, distanza e punti elenco. */
const letti = new WeakMap();
const ELENCO = /^\s*(?:[•●○▪■◦‣∙*–-]|\d{1,2}[.)])\s/, NUMERATO = /^\s*\d{1,2}(?:\.\d{1,2})*\.?\s+\p{Lu}/u, MAIUSCOLA = /^\s*["«“(]?\p{Lu}/u;
function nelFoglio(strato) {
  if (letti.has(strato)) return letti.get(strato);
  const { testo, pezzi } = mappa(strato), righe = [], slide = !inPagine(app.pagina);
  let da = 0;
  for (const scritta of testo.split('\n')) {
    const suoi = pezzi.filter(p => !p.atomo && p.ini < da + scritta.length && p.fine > da && p.nodo.data.trim()).map(p => p.nodo.parentElement.closest('span').getBoundingClientRect());
    if (suoi.length) righe.push({ ini: da, fine: da + scritta.length, scritta, alto: Math.max(...suoi.map(r => r.height)), su: Math.min(...suoi.map(r => r.top)), giu: Math.max(...suoi.map(r => r.bottom)) });
    da += scritta.length + 1;
  }
  const altezze = righe.flatMap(r => Array(r.scritta.length).fill(r.alto)).sort((a, b) => a - b), solita = altezze[altezze.length >> 1];
  const gruppi = [];
  for (const r of righe) {
    const g = gruppi.at(-1), prima = g?.at(-1);
    const stacca = !prima || Math.abs(r.alto - prima.alto) > .14 * prima.alto || r.su - prima.giu > .9 * r.alto || ELENCO.test(r.scritta) || slide && MAIUSCOLA.test(r.scritta);
    stacca ? gruppi.push([r]) : g.push(r);
  }
  const unita = gruppi.flatMap(g => {
    const ini = g[0].ini, fine = g.at(-1).fine, suo = testo.slice(ini, fine), corto = suo.trim().length;
    if (corto <= 160 && g[0].alto > 1.15 * solita || corto <= 90 && !slide && g.length === 1 && NUMERATO.test(suo) && !/[.;,]\s*$/.test(suo)) return [{ ini, fine, tipo: 'titolo' }];
    return frasi(suo.replaceAll('\n', ' ')).map(([a, b]) => ({ ini: ini + a, fine: ini + b, tipo: 'frase' }));
  });
  letti.set(strato, unita);
  return unita;
}
function nelPdf(x, y, nodo) {
  const radice = nodo.closest('.strato');
  if (!radice || nodo === radice) return null;
  const qui = pezzoSotto(mappa(radice).pezzi, x, y, nodo), tutte = nelFoglio(radice);
  return qui && tutte.length ? { radice, ...quella(tutte, qui[1]), pagina: +radice.closest('.foglio').dataset.n } : null;
}

function sotto(e) {
  if (!T.contains(e.target) || e.target.closest('button, textarea, .innesto')) return null;
  const u = (app.pagina.tipo === 'pdf' ? nelPdf : negliAppunti)(e.clientX, e.clientY, e.target);
  if (u?.nodo) Object.assign(u, (p => p && { ini: p.ini, fine: p.fine })(mappa(T).pezzi.find(p => p.nodo === u.nodo)));
  return u && u.fine > u.ini ? u : null;
}

// ── Passarci sopra e cliccare ───────────────────────────────

/** Fa vedere che cosa si sta per scegliere, senza toccare il testo. */
function illumina(u) {
  T.querySelector('.sotto-scelta')?.classList.remove('sotto-scelta');
  if (u?.nodo) u.nodo.classList.add('sotto-scelta');
  if (!globalThis.CSS?.highlights) return;
  const r = u && !u.nodo && intervallo(u.radice, u.ini, u.fine);
  r ? CSS.highlights.set('sotto-scelta', new Highlight(r)) : CSS.highlights.delete('sotto-scelta');
}
let giro = 0;
document.addEventListener('pointermove', e => {
  if (!acceso() || e.pointerType === 'touch' || giro) return;
  giro = requestAnimationFrame(() => { giro = 0; if (acceso()) illumina(e.buttons ? null : sotto(e)); });
}, { passive: true });

document.addEventListener('click', e => {
  if (!acceso() || e.defaultPrevented || !T.contains(e.target) || e.target.closest('button, textarea, .innesto') || !getSelection().isCollapsed) return;
  e.preventDefault();
  e.stopPropagation();
  const u = sotto(e);
  if (!u) return;
  // Dalla posizione nel paragrafo a quella nella pagina.
  let { ini, fine } = u;
  if (u.radice !== T && u.pagina === undefined) {
    const suo = mappa(u.radice).pezzi[0], salto = mappa(T).pezzi.find(p => p.nodo === suo.nodo).ini - suo.ini;
    ini += salto; fine += salto;
  }
  illumina(null);
  scegli({ ini, fine, pagina: u.pagina }, u.tipo);
}, true);
// Due clic veloci sono due scelte, non una parola selezionata.
document.addEventListener('mousedown', e => { if (acceso() && e.detail > 1 && T.contains(e.target)) e.preventDefault(); });
