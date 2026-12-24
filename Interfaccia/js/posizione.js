// Dove si è arrivati a leggere e il segnalibro, pagina per pagina. Valgono per tutti gli schermi: si comincia sul Mac e si
// continua sul tablet. Una posizione è il primo pezzo di testo che si vede (vedi `punto` in lettore.js): resta giusta anche se
// cambiano le colonne, la grandezza del testo o gli appunti intorno.
import { $, el, avvisa, chiama, quando, sulTablet } from './ponte.js';
import { t } from './lingua.js';
import { app, trova, fraPoco } from './stato.js';
import * as lettore from './lettore.js';

const B = $('[data-comando=segnalibro]'), N = $('#nastro'), M = $('#nastro-mappa');
const diQuesta = () => app.letture[app.pagina?.id];
let altrove = null;   // dove si è arrivati su un altro schermo, mentre qui era aperta la stessa pagina

const inViaggio = new Set();   // le cose cambiate qui che il Mac non ha ancora salvato

function salva(id, cosa) {
  const chiave = `${cosa}-${id}`;
  inViaggio.add(chiave);
  fraPoco(chiave, async () => {
    const valore = app.letture[id]?.[cosa] ?? null;
    try { await chiama('salvaLettura', { id, lettura: { [cosa]: valore } }); } catch (e) { if (!e.lontano) throw e; } finally {
      if ((app.letture[id]?.[cosa] ?? null) === valore) inViaggio.delete(chiave);
    }
  }, cosa === 'qui' ? 700 : 100);
}

/** Quello che arriva dal Mac, tranne le cose appena cambiate qui: quelle stanno per arrivare a lui. */
function accogli(id, sue) {
  const mie = app.letture[id] ?? {}, l = { ...sue };
  for (const cosa of ['qui', 'segnalibro', 'aperta']) if (inViaggio.has(`${cosa}-${id}`)) { if (mie[cosa]) l[cosa] = mie[cosa]; else delete l[cosa]; }
  app.letture[id] = l;
}
export function accogliTutte(tutte) { for (const id of new Set([...Object.keys(tutte), ...Object.keys(app.letture)])) accogli(id, tutte[id]); }

function metti(id, cosa, p) {
  const l = app.letture[id] ??= {};
  if (p) l[cosa] = p; else delete l[cosa];
  salva(id, cosa);
}

lettore.quandoSiFerma(p => {
  metti(app.pagina.id, 'qui', { ...p, quando: Date.now() });
  altrove = null;
  segnaBarra(app.pagina.id);
  premi();
});

/** Da dove riaprire una pagina. `avvio`: l'app si è appena aperta, e vale quello che si è scelto nelle Impostazioni. */
export function daDove(id, avvio) {
  const l = app.letture[id], come = avvio ? app.impostazioni.riapri : 'qui', vecchio = app.preferenze.posti?.[id];
  altrove = null;
  if (come === 'inizio') return null;
  return (come === 'segnalibro' && l?.segnalibro) || l?.qui || (vecchio > 0 ? { blocco: vecchio } : null);
}

/** Aprendo una pagina si ricorda che è l'ultima. Il punto cambia solo quando ci si muove. */
export function aperta() { if (app.pagina) metti(app.pagina.id, 'aperta', Date.now()); }

/** Le pagine lette, su qualunque schermo, dalla più recente. */
export function ultime() {
  const quando = l => Math.max(l.aperta ?? 0, l.qui?.quando ?? 0);
  return Object.entries(app.letture).filter(([id, l]) => quando(l) && trova(id)).sort((a, b) => quando(b[1]) - quando(a[1])).map(([id]) => id);
}
export const ultima = () => ultime()[0];
export const aMeta = id => { const q = app.letture[id]?.qui?.quanto ?? 0; return q >= .01 && q < .985; };

export function saluta() {
  const p = daDove(app.pagina?.id, true);
  if (!p || !(p.quanto > .01)) return;
  const nome = p.sezione && p.sezione !== app.pagina.titolo ? `«${p.sezione}»` : app.pagina.titolo.trim();
  avvisa(p === diQuesta()?.segnalibro ? t('Riparto dal segnalibro: {0}', nome) : t('Eri rimasto qui: {0}', nome), { nome: t('Dall’inizio'), fai: () => lettore.estremo(false) });
}

// ── Segnalibro ──────────────────────────────────────────────

const stesso = (a, b) => !!a && !!b && (a.slide ? a.slide === b.slide : a.testo === b.testo && Math.abs(a.ini - b.ini) < 400);

/** Lo mette dove si sta leggendo. Se è già qui lo toglie; se era altrove lo sposta. */
export function segnalibro() {
  const p = lettore.punto();
  if (!p) return;
  const { id } = app.pagina, prima = diQuesta()?.segnalibro, via = !!prima && lettore.siVede(prima);
  const fai = nuovo => { metti(id, 'segnalibro', nuovo); if (app.pagina?.id === id) disegna(); };
  fai(via ? null : { ...p, quando: Date.now() });
  avvisa(via ? t('Segnalibro tolto') : prima ? t('Segnalibro spostato qui') : sulTablet ? t('Segnalibro messo. Per tornarci tocca il nastro in basso.') : t('Segnalibro messo. Per tornarci: ⇧⌘D, o un clic sul nastro in basso.'), prima && { nome: t('Annulla'), fai: () => fai(prima) });
}

export function vaiAlSegnalibro() {
  const s = diQuesta()?.segnalibro;
  if (!s) return avvisa(t('In questa pagina non c’è un segnalibro. Si mette con ⌘D.'));
  lettore.vaiAlPunto(s);
}

const premi = () => { const s = diQuesta()?.segnalibro; B.setAttribute('aria-pressed', String(!!s && lettore.siVede(s))); };

/** Il nastro accanto alla riga, e il suo segno sulla mappa. */
export function disegna() {
  const s = diQuesta()?.segnalibro, r = s && lettore.rettangolo(s);
  N.hidden = M.hidden = !r;
  premi();
  if (!r) return;
  const L = $('#lettore'), q = L.getBoundingClientRect();
  const colonna = app.pagina.tipo === 'pdf' ? r.left + 26 : lettore.inizioColonna(r);
  N.style.left = `${colonna - q.left + L.scrollLeft - 21}px`;
  N.style.top = `${r.top - q.top + L.scrollTop}px`;
  M.style.left = `${lettore.dove(r) * 100}%`;
}
lettore.quandoDisegna(disegna);
N.addEventListener('click', segnalibro);
M.addEventListener('click', e => { e.stopPropagation(); vaiAlSegnalibro(); });
N.title = t('Togli il segnalibro');
M.title = t('Vai al segnalibro');

// ── Nella barra laterale ────────────────────────────────────

/** Quanto si è letto di una pagina: niente, una percentuale, o fatto. */
export function letto(id) {
  const q = app.letture[id]?.qui?.quanto ?? 0;
  return el('span.letto', { title: q >= .985 ? t('Letta fino in fondo') : q >= .01 ? t('Sei arrivato al {0}%', Math.round(q * 100)) : '' }, q >= .985 ? '✓' : q >= .01 ? `${Math.round(q * 100)}%` : '');
}
const segnaBarra = id => $(`#scaffale [data-pagina="${id}"] .letto`)?.replaceWith(letto(id));

// ── Gli altri schermi ───────────────────────────────────────

quando('lettura', ({ id, lettura }) => {
  const prima = app.letture[id]?.qui;
  accogli(id, lettura);
  segnaBarra(id);
  if (id !== app.pagina?.id) return;
  const { qui } = app.letture[id];
  if (qui && qui.quando !== prima?.quando) altrove = qui;
  disegna();
});
/** Tornando su questo schermo dopo aver letto altrove si può riprendere da lì. */
function ripreso() {
  const p = altrove;
  if (!p || document.hidden || lettore.siVede(p)) return;
  altrove = null;
  avvisa(t('Su un altro schermo sei arrivato a {0}', `«${p.sezione ?? ''}»`), { nome: t('Vai lì'), fai: () => lettore.vaiAlPunto(p) });
}
addEventListener('focus', ripreso);
document.addEventListener('visibilitychange', ripreso);
