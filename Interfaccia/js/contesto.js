// Quanta parte degli appunti Claude legge insieme a una domanda, e il riquadro per deciderlo.
import { $, el, icona } from './ponte.js';
import { t, lingua } from './lingua.js';
import { app, salvaPreferenze, inPagine } from './stato.js';
import { leggibile } from './ancora.js';

const T = $('#testo'), Q = $('#contesto'), tasto = $('[data-comando=contesto]');
/** Una sezione di solito è molto più corta. Una pagina senza titoli no: allora si manda la parte intorno al punto. */
const SEZIONE = 16000, MASSIMO = 320000;
const VICINE = { sezione: 0, una: 1, due: 2, tutto: Infinity };

// ── Il Markdown di un blocco ────────────────────────────────

export const righe = md => md.replace(/\r\n?/g, '\n').split('\n');
export const conRighe = b => b?.dataset?.da !== undefined;
/** Il pezzo di Markdown di uno o più blocchi vicini: {da, a}, senza le righe vuote intorno. */
export function tratto(primo, ultimo = primo, r = righe(app.pagina.md)) {
  let da = +primo.dataset.da, a = +ultimo.dataset.a;
  while (a > da + 1 && !r[a - 1].trim()) a--;
  while (da < a - 1 && !r[da].trim()) da++;
  return { da, a };
}
export function grezzo(b, r = righe(app.pagina.md)) { const { da, a } = tratto(b, b, r); return r.slice(da, a).join('\n'); }

export const blocchi = () => [...T.querySelectorAll(':scope > [data-b]')].filter(b => +b.dataset.b >= 0);
const eTitolo = b => b.matches('h1, h2, h3, h4');
/** Un titolo senza la sua emoji. */
const nome = h => { const c = h.cloneNode(true); c.querySelector('.emo')?.remove(); return leggibile(c).replace(/\s+/g, ' ').trim(); };
/** Il titolo sotto cui sta un blocco. */
export function titoloDi(b) {
  while (b && !eTitolo(b)) b = b.previousElementSibling;
  return b && +b.dataset.b >= 0 ? nome(b) : app.pagina.titolo.trim();
}

/** Le sezioni della pagina: {n, titolo, blocchi, lunga}. */
function sezioni() {
  const tutte = new Map(), r = app.pagina.md === undefined ? [] : righe(app.pagina.md);
  for (const b of blocchi()) {
    const n = +b.dataset.sez;
    if (!tutte.has(n)) tutte.set(n, { n, titolo: b.matches('h2') ? nome(b) : t('L’inizio della pagina'), blocchi: [], lunga: 0 });
    const s = tutte.get(n);
    s.blocchi.push(b);
    s.lunga += conRighe(b) ? r.slice(+b.dataset.da, +b.dataset.a).join('\n').length : b.textContent.length;
  }
  return [...tutte.values()];
}

// ── Quanto prendere ─────────────────────────────────────────

const scelte = new Map();   // id della nota → una misura, o le sezioni scelte una per una. Vale finché l'app è aperta
const chiave = s => s?.id ?? `nuova-${app.pagina.id}`;
const suPdf = () => app.pagina.tipo === 'pdf';
const preferita = () => !suPdf() ? 'contesto' : inPagine(app.pagina) ? 'contestoPaper' : 'contestoSlide';
/** Una frase di un paper si capisce da quelle vicine; una slide basta da sola; una domanda senza frase riguarda tutto. */
const solita = s => !s?.ancora && (!suPdf() || inPagine(app.pagina)) ? 'tutto' : !s?.ancora ? 'sezione' : app.preferenze[preferita()] ?? (inPagine(app.pagina) ? 'una' : 'sezione');
export const misura = s => scelte.get(chiave(s)) ?? solita(s);
/** Per questa nota, da adesso, Claude legge tutta la pagina. */
export const leggiTutto = s => scelte.set(s.id, 'tutto');
/** La domanda che si stava scrivendo è diventata una nota: tiene quello che si era scelto. */
export function passa(s) { const k = chiave(null); if (scelte.has(k)) { scelte.set(s.id, scelte.get(k)); scelte.delete(k); } }

/** Le pagine di un PDF da mandare: [prima, ultima]. */
export function pagine(n, quante, m) {
  const d = VICINE[m] ?? 0;
  return [Math.max(1, n - d), Math.min(quante, n + d)];
}

const incluse = (tutte, qui, m) => {
  if (m instanceof Set) return m;
  const i = Math.max(0, tutte.findIndex(s => s.n === qui)), d = VICINE[m] ?? 0;
  return new Set(tutte.filter((_, j) => Math.abs(j - i) <= d).map(s => s.n));
};

/** Una frase da cui riconoscere un blocco anche dopo che la pagina è cambiata. */
export function segnale(testo) {
  let h = 5381;
  for (let i = 0; i < testo.length; i++) h = (h * 33 ^ testo.charCodeAt(i)) >>> 0;
  return `${h.toString(36)}-${testo.length} ${testo.slice(0, 60)}`;
}

/**
 * Gli appunti intorno a un blocco, in Markdown e con ogni blocco numerato: {testo, intero, altre, segnali}.
 * Oltre `massimo` ci si allarga dal punto finché ce ne sta.
 */
export function raccogli(blocco, m = 'sezione', { massimo = m === 'sezione' ? SEZIONE : MASSIMO, numeri = true } = {}) {
  const r = righe(app.pagina.md), tutte = sezioni(), qui = +(blocco?.dataset.sez ?? 0), dentro = incluse(tutte, qui, m);
  const miei = tutte.filter(s => dentro.has(s.n)).flatMap(s => s.blocchi), testi = new Map(), segnali = {};
  const scritto = b => {
    if (!conRighe(b)) return leggibile(b);
    let testo = grezzo(b, r);
    // Una formula aggiustata in Leggio nel documento è ancora quella rotta.
    for (const f of [b, ...b.querySelectorAll('.mate')]) if (f.originale?.tex) testo = testo.replace(f.originale.tex, () => f.dataset.tex);
    return numeri ? `[§${b.dataset.b}]${testo.includes('\n') ? '\n' : ' '}${testo}` : testo;
  };
  // Due blocchi possono venire dalle stesse righe: si mandano una volta sola.
  const doppio = (b, i) => conRighe(b) && i > 0 && miei[i - 1].dataset.da === b.dataset.da && miei[i - 1].dataset.a === b.dataset.a;
  let quanto = 0;
  const aggiungi = i => {
    if (i < 0 || i >= miei.length) return false;
    const testo = doppio(miei[i], i) ? '' : scritto(miei[i]);
    if (quanto + testo.length > massimo && testi.size) return false;
    quanto += testo.length;
    testi.set(i, testo.slice(0, massimo));
    return true;
  };
  const mio = miei.indexOf(blocco), n = +(blocco?.dataset.b ?? 0);
  let su = mio >= 0 ? mio : Math.max(0, miei.findIndex(b => +b.dataset.b >= n)), giu = su;
  aggiungi(su);
  for (let s = true, g = true; s || g;) {
    if (s) (s = aggiungi(su - 1)) && su--;
    if (g) (g = aggiungi(giu + 1)) && giu++;
  }
  if (numeri) for (const b of blocchi()) if (conRighe(b)) segnali[b.dataset.b] = segnale(grezzo(b, r));
  return {
    testo: [...testi.keys()].sort((a, b) => a - b).map(i => testi.get(i)).filter(Boolean).join('\n\n'), segnali,
    intero: testi.size === blocchi().length,
    altre: tutte.filter(s => !dentro.has(s.n)).map(s => s.blocchi.filter(conRighe)).filter(b => b.length).map(b => `da §${b[0].dataset.b} a §${b.at(-1).dataset.b}: ${eTitolo(b[0]) ? nome(b[0]) : t('L’inizio della pagina')}`).join('\n'),
  };
}

/** Il contesto per tradurre, scrivere e disegnare: poche righe. Con `scelto` vale quello che si è scelto per le spiegazioni, se è di più. */
export const contestoDi = (blocco, scelto) => {
  const m = scelto && app.preferenze.contesto || 'sezione';
  return raccogli(blocco, m, { numeri: false, ...(m === 'sezione' ? { massimo: 3000 } : {}) }).testo;
};

// ── Il riquadro ─────────────────────────────────────────────

let nota = null, qui = () => null;   // la nota aperta nel margine, e il blocco di cui parla
const nomi = () => !suPdf() ? [['sezione', t('Solo questa sezione')], ['una', t('Anche una sezione prima e una dopo')], ['due', t('Due sezioni prima e due dopo')], ['tutto', t('Tutta la pagina')]]
  : inPagine(app.pagina) ? [['sezione', t('Solo questa pagina')], ['una', t('Anche una pagina prima e una dopo')], ['due', t('Due pagine prima e due dopo')], ['tutto', t('Tutto il PDF')]]
    : [['sezione', t('Solo questa slide')], ['una', t('Anche una slide prima e una dopo')], ['due', t('Due slide prima e due dopo')], ['tutto', t('Tutte le slide')]];
export const MISURE = () => [['sezione', t('Solo la sua sezione')], ['una', t('Anche una sezione prima e una dopo')], ['due', t('Due sezioni prima e due dopo')], ['tutto', t('Tutta la pagina')]];
const breve = m => m instanceof Set ? m.size === 1 ? t('1 sezione scelta') : t('{0} sezioni scelte', m.size)
  : !suPdf() ? { sezione: t('questa sezione'), una: t('1 sezione prima e dopo'), due: t('2 sezioni prima e dopo'), tutto: t('tutta la pagina') }[m]
    : inPagine(app.pagina) ? { sezione: t('questa pagina'), una: t('1 pagina prima e dopo'), due: t('2 pagine prima e dopo'), tutto: t('tutto il PDF') }[m]
      : { sezione: t('questa slide'), una: t('1 slide prima e dopo'), due: t('2 slide prima e dopo'), tutto: t('tutte le slide') }[m];

/** Sotto le note si vede sempre che cosa leggerà. */
export function segnala(s, bloccoDi) {
  nota = s ?? null;
  qui = bloccoDi;
  tasto.hidden = !app.pagina;
  if (!app.pagina) return chiudi();
  const testo = breve(misura(nota));
  tasto.lastElementChild.textContent = t('Legge: {0}', testo);
  tasto.setAttribute('aria-label', t('Claude legge {0}. Cambia', testo));
  if (aperto()) disegna();
}

export const aperto = () => !Q.hidden;
export function chiudi() { Q.hidden = true; tasto.setAttribute('aria-expanded', 'false'); }
export function apri() {
  if (aperto()) return chiudi();
  if (!app.pagina) return;
  tasto.setAttribute('aria-expanded', 'true');
  Q.hidden = false;
  disegna();
  const q = tasto.getBoundingClientRect(), m = $('#margine').getBoundingClientRect();
  Q.style.bottom = `${innerHeight - q.top + 8}px`;
  Q.style.left = `${Math.max(10, Math.min(q.left, m.right - Q.offsetWidth - 12, innerWidth - Q.offsetWidth - 10))}px`;
}

function metti(m) {
  // Per una frase la scelta vale anche per le prossime; le sezioni scelte a mano solo per questa nota.
  if (typeof m === 'string' && nota?.ancora) { app.preferenze[preferita()] = m; scelte.delete(chiave(nota)); salvaPreferenze(); }
  else scelte.set(chiave(nota), m);
  segnala(nota, qui);
}

const parole = n => { const p = n / 6.2, k = p < 100 ? 10 : p < 1000 ? 50 : 100; return t('circa {0} parole', Math.max(k, Math.round(p / k) * k).toLocaleString(lingua)); };

function disegna() {
  const m = misura(nota), voce = (valore, scritta, quanto) => el('button.voce-contesto', { role: 'radio', 'aria-checked': String(m === valore), onclick: () => metti(valore) }, el('i.pallino'), el('span', {}, scritta), quanto && el('small', {}, quanto));
  const vecchio = Q.querySelector('.elenco-sezioni')?.scrollTop ?? 0;
  const capo = el('strong', {}, t('Che cosa legge Claude'));
  if (suPdf()) return Q.replaceChildren(capo, el('div', { role: 'radiogroup', 'aria-label': t('Che cosa legge Claude') }, nomi().map(([v, n]) => voce(v, n))));
  const tutte = sezioni(), mia = +(qui()?.dataset.sez ?? 0), dentro = incluse(tutte, mia, m);
  const lungo = quale => tutte.filter(s => quale.has(s.n)).reduce((x, s) => x + s.lunga, 0);
  const misure = nomi().filter(([v]) => tutte.length > 1 || v === 'sezione' || v === 'tutto');
  Q.replaceChildren(...[capo,
    el('div', { role: 'radiogroup', 'aria-label': t('Che cosa legge Claude') }, misure.map(([v, n]) => voce(v, n, parole(Math.min(v === 'sezione' ? SEZIONE : MASSIMO, lungo(incluse(tutte, mia, v))))))),
    tutte.length > 1 && el('p.o-scegli', {}, t('Oppure scegli tu le sezioni:')),
    tutte.length > 1 && el('div.elenco-sezioni', {}, tutte.map(s => el('label', { class: s.n === mia ? 'qui' : '' }, el('input', { type: 'checkbox', checked: dentro.has(s.n), onchange: e => {
      const nuove = new Set(dentro);
      e.target.checked ? nuove.add(s.n) : nuove.delete(s.n);
      nuove.size ? metti(nuove) : disegna();
    } }), el('span', {}, s.titolo), s.n === mia && el('small', {}, t('sei qui'))))),
    m instanceof Set && el('p', {}, parole(lungo(m))),
    el('p', {}, t('Con più testo Claude ci mette un po’ di più e consuma di più il tuo piano.'))].filter(Boolean));
  const E = Q.querySelector('.elenco-sezioni');
  if (E) vecchio ? E.scrollTop = vecchio : E.querySelector('.qui')?.scrollIntoView({ block: 'center' });
}
