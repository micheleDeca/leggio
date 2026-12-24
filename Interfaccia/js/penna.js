// La penna (S Pen, Apple Pencil): il dito scorre, la penna scrive sul testo.
// Dall'astuccio in alto si sceglie se trascinando seleziona, evidenzia o cancella. Con il tasto della penna premuto seleziona sempre.
import { $, el, icona, avvisa } from './ponte.js';
import { t } from './lingua.js';
import { app } from './stato.js';
import { mappa, daIntervallo, intervallo } from './ancora.js';
import * as lettore from './lettore.js';
import * as bolla from './bolla.js';
import { COLORI, segno, evidenzia, colora, soloFormula } from './segni.js';

const L = $('#lettore'), T = $('#testo'), A = $('#astuccio');
const CASSETTO = 'leggio-penna';   // per dispositivo: il telefono senza penna non deve mostrare l'astuccio
let strumento = null;              // null finché su questo schermo non si è mai vista una penna
let tratto = null;                 // quello che la penna sta facendo adesso
let zitto = 0;                     // dopo un tratto il browser può mandare un clic: non deve aprire niente

export const alLavoro = () => !!tratto;

// ── Astuccio ────────────────────────────────────────────────

function prendi(nome) {
  strumento = nome;
  try { localStorage.setItem(CASSETTO, nome); } catch { /* navigazione privata */ }
  document.body.classList.add('con-penna');
  A.hidden = false;
  for (const b of A.children) b.setAttribute('aria-pressed', String(b.dataset.strumento === nome));
}
const strumenti = [['testo', t('La penna seleziona'), 'selezione'], ...COLORI.map(c => [c, t('La penna evidenzia in {0}', t(c))]), ['gomma', t('La penna cancella le evidenziazioni'), 'gomma']];
A.replaceChildren(...strumenti.map(([nome, titolo, ic]) =>
  el('button', { class: ic ? 'icona' : `colore c-${nome}`, 'data-strumento': nome, title: titolo, 'aria-label': titolo, onclick: () => { prendi(nome); bolla.chiudi(); getSelection().removeAllRanges(); } }, ic && icona(ic))));
{
  let salvato = null;
  try { salvato = localStorage.getItem(CASSETTO); } catch { /* niente */ }
  if (strumenti.some(([nome]) => nome === salvato)) prendi(salvato);
}

/** La prima volta che una penna si avvicina allo schermo compare l'astuccio. */
document.addEventListener('pointerover', e => {
  if (e.pointerType !== 'pen' || strumento) return;
  prendi('testo');
  avvisa(t('Penna pronta: trascinala sul testo per selezionare. Accanto trovi gli evidenziatori e la gomma.'));
});

// ── Il punto del testo sotto la penna ───────────────────────

/** {prima, dopo, riga}: dove mettere l'inizio o la fine della selezione. Una formula si prende sempre tutta. */
function punto(x, y) {
  const q = T.getBoundingClientRect(), k = getComputedStyle(T), v = L.getBoundingClientRect();
  x = Math.max(q.left + parseFloat(k.paddingLeft) + 1, Math.min(q.right - parseFloat(k.paddingRight) - 1, x));
  y = Math.max(v.top + 2, Math.min(v.bottom - 2, y));
  let nodo, posto;
  const p = document.caretPositionFromPoint?.(x, y);
  if (p) [nodo, posto] = [p.offsetNode, p.offset];
  else { const r = document.caretRangeFromPoint?.(x, y); if (r) [nodo, posto] = [r.startContainer, r.startOffset]; }
  if (!nodo || !T.contains(nodo)) return null;
  let atomo = (nodo.nodeType === 1 ? nodo : nodo.parentElement).closest('.composta, .mate');
  atomo = atomo?.closest('.composta') ?? atomo;
  if (atomo) {
    const i = [...atomo.parentNode.childNodes].indexOf(atomo);
    return { prima: [atomo.parentNode, i], dopo: [atomo.parentNode, i + 1], riga: atomo.getClientRects()[0] };
  }
  const r = document.createRange();
  if (nodo.nodeType === 3 && nodo.data.length) { const i = Math.min(posto, nodo.data.length - 1); r.setStart(nodo, i); r.setEnd(nodo, i + 1); }
  return { prima: [nodo, posto], dopo: [nodo, posto], riga: r.getClientRects()[0] };
}

const viene = (a, b) => {   // a prima di b?
  const r = document.createRange(), s = document.createRange();
  r.setStart(...a); s.setStart(...b);
  return r.compareBoundaryPoints(Range.START_TO_START, s) <= 0;
};

function estendi() {
  const t = tratto;
  // Una mano non va dritta: finché si resta vicino alla riga di partenza vale quella.
  const { riga } = t.da, dritto = riga && L.scrollTop === t.scorso && Math.abs(t.y - t.y0) < riga.height * .8;
  const a = punto(t.x, dritto ? riga.top + riga.height / 2 : t.y);
  if (!a) return;
  const avanti = viene(t.da.prima, a.prima);
  getSelection().setBaseAndExtent(...(avanti ? t.da.prima : t.da.dopo), ...(avanti ? a.dopo : a.prima));
}

/** Vicino al bordo il testo scorre da solo, e il tratto continua. */
function trascinaBordo() {
  if (!tratto?.mosso || tratto.strumento === 'gomma') return;
  const q = L.getBoundingClientRect(), su = q.top + 44 - tratto.y, giu = tratto.y - (q.bottom - 44);
  const quanto = su > 0 ? -su : giu > 0 ? giu : 0;
  if (quanto) { L.scrollTop += Math.sign(quanto) * Math.min(14, 2 + Math.abs(quanto) / 5); estendi(); }
  tratto.giro = requestAnimationFrame(trascinaBordo);
}

/** Dal tratto alle parole intere: una parola presa per meno di un terzo, in cima o in fondo, era solo sfiorata. */
function parole(radice) {
  const s = getSelection();
  const a = s.rangeCount && !s.isCollapsed && daIntervallo(radice, s.getRangeAt(0));
  if (!a) return null;
  const { testo, pezzi } = mappa(radice), lettera = i => /[\p{L}\p{M}\p{N}_’']/u.test(testo[i] ?? '');
  let { ini, fine } = a;
  const parola = i => { let da = i, fino = i; while (da > 0 && lettera(da - 1)) da--; while (lettera(fino)) fino++; return [da, fino]; };
  const [a0, a1] = parola(ini), [b0, b1] = parola(fine - 1);
  if (a0 < ini) ini = a1 < fine && (a1 - ini) / (a1 - a0) < .34 ? a1 : a0;
  if (b1 > fine) fine = b0 > ini && (fine - b0) / (b1 - b0) < .34 ? b0 : b1;
  for (const p of pezzi) if (p.atomo && p.ini < fine && p.fine > ini) { ini = Math.min(ini, p.ini); fine = Math.max(fine, p.fine); }
  while (ini < fine && /\s/.test(testo[ini])) ini++;
  while (fine > ini && /\s/.test(testo[fine - 1])) fine--;
  return fine > ini ? { ini, fine } : null;
}

/** Nei PDF ogni slide è un testo a sé. */
function foglioDi(nodo) {
  if (app.pagina?.tipo !== 'pdf') return { radice: T };
  const f = (nodo.nodeType === 1 ? nodo : nodo.parentElement)?.closest('.foglio');
  return f?.querySelector('.strato') ? { radice: f.querySelector('.strato'), pagina: +f.dataset.n } : null;
}

function cancella(x, y) {
  const m = document.elementFromPoint(x, y)?.closest('#testo [data-segno]'), s = m && segno(m.dataset.segno);
  if (s?.colore && !soloFormula(s)) colora(s, s.colore);   // le note e le spiegazioni restano
}

// ── Il gesto ────────────────────────────────────────────────

document.addEventListener('pointerdown', e => {
  zitto = 0;
  if (tratto && e.pointerId !== tratto.id) return;         // il palmo appoggiato mentre si scrive
  tratto = null;
  if (e.pointerType !== 'pen' || !e.isPrimary || !app.pagina || !T.contains(e.target) || e.target.closest('button, a, img, textarea, .innesto')) return;
  if (!strumento) prendi('testo');
  const con = e.buttons & 32 ? 'gomma' : e.button === 2 || e.buttons & 2 ? 'testo' : strumento;
  const da = con === 'gomma' ? null : punto(e.clientX, e.clientY);
  if (con !== 'gomma' && !da) return;
  tratto = { id: e.pointerId, strumento: con, da, x0: e.clientX, y0: e.clientY, x: e.clientX, y: e.clientY, scorso: L.scrollTop, mosso: false };
});

document.addEventListener('pointermove', e => {
  const t = tratto;
  if (!t || e.pointerId !== t.id) return;
  if (!t.mosso) {
    if (Math.hypot(e.clientX - t.x0, e.clientY - t.y0) < 4) return;
    t.mosso = true;
    bolla.chiudi();
    getSelection().removeAllRanges();
    if (COLORI.includes(t.strumento)) T.dataset.penna = t.strumento;
    t.giro = requestAnimationFrame(trascinaBordo);
  }
  if (t.strumento === 'gomma') {
    // La penna corre più dei suoi avvisi: si guarda anche in mezzo.
    const passi = Math.ceil(Math.hypot(e.clientX - t.x, e.clientY - t.y) / 6);
    for (let i = 1; i <= passi; i++) cancella(t.x + (e.clientX - t.x) * i / passi, t.y + (e.clientY - t.y) * i / passi);
  }
  t.x = e.clientX;
  t.y = e.clientY;
  if (t.strumento !== 'gomma') estendi();
});

function finisci(t) {
  tratto = null;
  cancelAnimationFrame(t.giro);
  delete T.dataset.penna;
}

document.addEventListener('pointerup', e => {
  const t = tratto;
  if (!t || e.pointerId !== t.id) return;
  finisci(t);
  if (!t.mosso) {
    if (t.strumento === 'gomma') { cancella(t.x, t.y); zitto = e.timeStamp; }
    return;
  }
  zitto = e.timeStamp;
  if (t.strumento === 'gomma') return;
  const s = getSelection(), dove = s.rangeCount && foglioDi(t.da.prima[0]), preso = dove && parole(dove.radice);
  s.removeAllRanges();
  if (!preso) return;
  if (t.strumento !== 'testo') return evidenzia({ ...preso, pagina: dove.pagina }, t.strumento);
  const r = intervallo(dove.radice, preso.ini, preso.fine);
  if (!r) return;
  s.addRange(r);
  bolla.apriSelezione();
});
document.addEventListener('pointercancel', e => { if (tratto?.id === e.pointerId) finisci(tratto); });
document.addEventListener('click', e => { if (zitto && e.timeStamp - zitto < 400 && T.contains(e.target)) { e.stopPropagation(); e.preventDefault(); } zitto = 0; }, true);

// Per Android la penna è un dito come gli altri, e trascinarla farebbe scorrere la pagina.
L.addEventListener('touchmove', e => { if (tratto && e.cancelable) e.preventDefault(); }, { passive: false });
