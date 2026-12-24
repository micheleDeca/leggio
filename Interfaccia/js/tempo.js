// Quanto manca alla fine della pagina. Si parte da una stima sul contenuto, poi ci si regola sul ritmo di chi legge.
import { $, el, icona, avvisa } from './ponte.js';
import { t } from './lingua.js';
import { app, salvaPreferenze, cambiaImpostazioni, inPagine } from './stato.js';

// Secondi, a leggere per studiare: 150 parole al minuto, più il tempo di guardare formule e figure.
const PAROLA = .4, FORMULA = 1.5, FORMULA_GRANDE = 8, FIGURA = 12, SLIDE = 35, PAGINA = 180;

let tappe = [];     // [{a, s}]: dove comincia ogni blocco sulla mappa (da 0 a 1) e quanti secondi di lettura ci sono prima
let fatto = 0;       // quanto se n'è letto, da 0 a 1
let tratto = null;  // da dove si sta misurando il ritmo: {pagina, s, t, ultimo, vista}

const tipo = () => app.pagina.tipo !== 'pdf' ? 'testo' : inPagine(app.pagina) ? 'paper' : 'slide';
const ritmo = () => app.preferenze.ritmo?.[tipo()] ?? 1;

function peso(b) {
  if (b.matches('.foglio')) return inPagine(app.pagina) ? PAGINA : SLIDE;
  let parole = 0;
  const testi = document.createTreeWalker(b, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT,
    n => n.nodeType === 3 ? NodeFilter.FILTER_ACCEPT : n.matches('.mate, .nascosta') ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_SKIP);
  while (testi.nextNode()) parole += testi.currentNode.data.match(/[\p{L}\p{N}]+/gu)?.length ?? 0;
  const formule = [...(b.matches('.mate') ? [b] : b.querySelectorAll('.mate:not(.nascosta)'))], grandi = formule.filter(m => m.matches('.blocco')).length;
  return parole * PAROLA + (formule.length - grandi) * FORMULA + grandi * FORMULA_GRANDE + b.querySelectorAll('img').length * FIGURA;
}

/** Dopo ogni impaginazione: `blocchi` è [{nodo, a}] nell'ordine di lettura, `fine` il punto della mappa dove finisce il testo. */
export function prepara(blocchi, fine) {
  let s = 0;
  tappe = [];
  for (const { nodo, a } of blocchi) {
    if (!tappe.length || a - tappe.at(-1).a > 1e-6) tappe.push({ a, s });
    s += peso(nodo);
  }
  tappe.push({ a: Math.max(fine, (tappe.at(-1)?.a ?? 0) + 1e-6), s });
}

function secondi(x) {
  const i = tappe.findLastIndex(t => t.a <= x), t = tappe[i], n = tappe[i + 1];
  return !t ? 0 : !n ? t.s : t.s + (n.s - t.s) * (x - t.a) / (n.a - t.a);
}

/** Il tempo di lettura fra due punti della mappa, per esempio di una sezione. */
export const fra = (a, b) => inMinuti((secondi(b) - secondi(a)) * ritmo());

function inMinuti(s) {
  const m = Math.round(s / 60);
  if (m < 1) return t('meno di 1 min');
  if (m < 60) return `~${m} min`;
  const cinque = Math.round(m / 5) * 5;
  return `~${Math.floor(cinque / 60)} h${cinque % 60 ? ` ${cinque % 60} min` : ''}`;
}

/** Quello che si vede adesso va da `a` a `b`. */
export function segna(a, b) {
  if (!tappe.length) return;
  const qui = secondi(a), fine = tappe.at(-1);
  impara(qui, secondi(b) - qui);
  const ultima = b >= fine.a - .0005 && a > .0005, manca = inMinuti((fine.s - qui) * ritmo());
  fatto = ultima ? 1 : fine.s ? Math.min(.98, qui / fine.s) : 0;
  scrivi(ultima, manca, inMinuti(fine.s * ritmo()));
}
export const letto = () => fatto;

// Sapere quanto manca a volte mette ansia: con un clic sparisce, e il conto va avanti lo stesso.
const R = $('#resta');
let ultime = [false, '', ''];
function scrivi(...cosa) {
  ultime = cosa;
  const [ultima, manca, tutto] = cosa, scritta = !app.impostazioni.tempo ? '-' : ultima ? t('ultima schermata') : manca;
  if (R.dataset.scritta === scritta) return;
  R.dataset.scritta = scritta;
  R.classList.toggle('spento', scritta === '-');
  // «ancora» sul telefono non ci sta e si nasconde: per questo è un pezzo a parte.
  const [prima, dopo] = (manca.startsWith('~') ? t('ancora {0}', '\0') : t('manca {0}', '\0')).split('\0');
  R.replaceChildren(...(scritta === '-' ? [icona('orologio')] : ultima ? [scritta] : [el('span', {}, prima), manca, el('span', {}, dopo)]));
  R.title = scritta === '-' ? t('Mostra quanto manca') : t('Quanto manca alla fine della pagina. In tutto: {0}. La stima si regola sul tuo ritmo. Un clic la nasconde.', tutto);
  R.setAttribute('aria-label', scritta === '-' ? t('Mostra quanto manca') : R.textContent);
}
export const ridisegna = () => scrivi(...ultime);
R.addEventListener('click', () => {
  const mostra = !app.impostazioni.tempo;
  cambiaImpostazioni({ tempo: mostra }).catch(e => avvisa(e.message));
  ridisegna();
});
export function azzeraRitmo() { app.preferenze.ritmo = {}; tratto = null; salvaPreferenze(); }

/** Il tempo passato davvero su un pezzo corregge la stima, poco alla volta. Salti, pause e scorse veloci non contano. */
function impara(s, vista) {
  const ora = performance.now(), T = tratto;
  if (!T || T.pagina !== app.pagina || s < T.s || s - T.ultimo > Math.max(vista, T.vista) * 1.5) { tratto = { pagina: app.pagina, s, t: ora, ultimo: s, vista }; return; }
  Object.assign(T, { ultimo: s, vista });
  if (s - T.s < 20) return;
  const quanto = (ora - T.t) / 1000 / (s - T.s);
  tratto = { pagina: app.pagina, s, t: ora, ultimo: s, vista };
  if (quanto < .3 || quanto > 3.5) return;
  app.preferenze.ritmo = { ...app.preferenze.ritmo, [tipo()]: +Math.max(.4, Math.min(2.5, ritmo() * .85 + quanto * .15)).toFixed(3) };
  salvaPreferenze();
}
document.addEventListener('visibilitychange', () => { tratto = null; });
