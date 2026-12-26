// Dal margine agli appunti: le proposte di Claude da accettare con un tasto, e una risposta o un disegno da mettere dove si vuole,
// con un clic nel punto giusto o trascinandoli nel testo.
import { $, el, icona, avvisa, sulTablet } from './ponte.js';
import { t } from './lingua.js';
import { app } from './stato.js';
import { rendi } from './testo.js';
import { vaiA, modo, sfoglia } from './lettore.js';
import { righe, tratto, grezzo, segnale, titoloDi, leggiTutto } from './contesto.js';
import { appunti, fineTitolo, cambia, anteprima } from './scrivi.js';
import { spezza, contenutoDi, soloDisegni, senzaDisegni, testoDi, vuoleAltro } from './proposte.js';
import { segno, margine, dopoModifica, chiediSu, ultimoPezzo, schede } from './segni.js';

const T = $('#testo'), L = $('#lettore'), S = $('#metti'), Q = $('#qui-va');

// ── Dove va una proposta ────────────────────────────────────

/** I blocchi della pagina di adesso, ognuno con il segno da cui si riconosce. */
function diAdesso() {
  const r = righe(app.pagina.md);
  return appunti().map(b => ({ b, n: +b.dataset.b, suo: segnale(grezzo(b, r)) }));
}

/** {da, a, primo, ultimo}: le righe di cui parla la proposta e i loro blocchi. Null se quel pezzo nel frattempo è cambiato. */
function posto(p, posti = {}, tutti = diAdesso()) {
  /** Il blocco che allora aveva il numero n. Se ce ne sono due uguali vale quello con i vicini giusti. */
  const cerca = n => {
    const uguali = posti[n] ? tutti.map((x, i) => ({ ...x, i })).filter(x => x.suo === posti[n]) : [];
    const voto = x => (tutti[x.i - 1]?.suo === posti[n - 1]) + (tutti[x.i + 1]?.suo === posti[n + 1]);
    return uguali.sort((x, y) => voto(y) - voto(x) || Math.abs(x.n - n) - Math.abs(y.n - n))[0];
  };
  if (p.tipo === 'cambia' || p.tipo === 'togli') {
    const numeri = Array.from({ length: p.a - p.da + 1 }, (_, i) => p.da + i).filter(n => posti[n]), miei = numeri.map(cerca);
    if (!miei.length || miei.some((x, i) => !x || i && x.i !== miei[i - 1].i + 1)) return null;
    return { ...tratto(miei[0].b, miei.at(-1).b), primo: miei[0].b, ultimo: miei.at(-1).b };
  }
  // Per aggiungere basta sapere dove: se quel blocco è stato ritoccato si riconosce da come comincia, oppure dai vicini.
  const n = p.tipo === 'dopo' ? p.a : p.da, inizio = posti[n]?.split(' ').slice(1).join(' ') ?? '';
  const simile = inizio.length > 14 && tutti.find(x => x.suo.endsWith(` ${inizio}`));
  const suo = cerca(n) ?? simile, prima = !suo && cerca(n - 1), dopo = !suo && cerca(n + 1);
  const accanto = suo || prima || dopo;
  if (!accanto) return null;
  const { da, a } = tratto(accanto.b), riga = (suo ? p.tipo === 'dopo' : accanto === prima) ? a : da;
  return { da: riga, a: riga, primo: accanto.b, ultimo: accanto.b, sotto: riga === a };
}

/** Le proposte di una risposta ancora da accettare che oggi hanno un posto, pronte per `cambia`. */
function pronte(s, j, quali) {
  const d = s.dialogo[j], tutti = diAdesso();
  return spezza(d.testo).filter(p => p.tipo && !d.fatte?.includes(p.i) && (!quali || quali.includes(p.i)))
    .map(p => ({ p, q: posto(p, d.posti, tutti), testo: p.tipo === 'togli' ? '' : contenutoDi(p, s.dialogo, j) }));
}
const siToccano = tutte => tutte.some((x, i) => tutte.some((y, k) => k > i && x.q.a > x.q.da && y.q.a > y.q.da && x.q.da < y.q.a && y.q.da < x.q.a));

const FATTO = { dopo: t('Aggiunto agli appunti'), prima: t('Aggiunto agli appunti'), cambia: t('Appunti cambiati'), togli: t('Tolto dagli appunti') };
async function accetta(s, j, quali) {
  const mie = pronte(s, j, quali);
  if (!mie.length) return;
  if (mie.some(x => !x.q || !x.testo && x.p.tipo !== 'togli')) { avvisa(t('Questo pezzo degli appunti nel frattempo è cambiato.')); return schede(); }
  await cambia(mie.map(({ q, testo }) => ({ da: q.da, a: q.a, testo })), mie.length > 1 ? FATTO.cambia : FATTO[mie[0].p.tipo],
    (si, primo) => dopoModifica(s.id, { si, primo, j, quali: mie.map(x => x.p.i), ancora: s.ancora }));
}

// ── Una proposta nella risposta ─────────────────────────────

const NOMI = { dopo: x => t('Da aggiungere in «{0}»', x), prima: x => t('Da aggiungere in «{0}»', x), cambia: x => t('Da cambiare in «{0}»', x), togli: x => t('Da togliere da «{0}»', x) };
const SENZA = { dopo: t('Da aggiungere agli appunti'), prima: t('Da aggiungere agli appunti'), cambia: t('Da cambiare negli appunti'), togli: t('Da togliere dagli appunti') };
const TASTO = { dopo: t('Metti negli appunti'), prima: t('Metti negli appunti'), cambia: t('Cambia così'), togli: t('Togli dagli appunti') };

/** Il testo di adesso, chiuso finché non lo si vuole confrontare. */
function confronto(vecchio) {
  const sotto = el('div.testo-nuovo.di-prima', { hidden: true }, anteprima(vecchio));
  const tasto = el('button.com-era', { 'aria-expanded': 'false', onclick: () => { sotto.hidden = !sotto.hidden; tasto.setAttribute('aria-expanded', String(!sotto.hidden)); } }, icona('avanti'), t('Com’è adesso'));
  return [tasto, sotto];
}

function carta(s, j, p, tutti) {
  const d = s.dialogo[j], fatta = d.fatte?.includes(p.i), pdf = app.pagina.tipo === 'pdf';
  const testo = p.tipo === 'togli' ? '' : contenutoDi(p, s.dialogo, j), aggiunge = p.tipo === 'dopo' || p.tipo === 'prima';
  if (fatta) return el('div.proposta.fatta', {}, el('div.capo', {}, icona('fatto'), el('span', {}, FATTO[p.tipo])));
  const q = pdf ? null : posto(p, d.posti, tutti);
  const vecchio = q && !aggiunge ? righe(app.pagina.md).slice(q.da, q.a).join('\n') : '';
  const fammi = () => { if (innerWidth <= 900) margine(false); mostraDove(q); };
  return el('div', { class: `proposta ${p.tipo}` },
    el('div.capo', {}, icona(aggiunge ? 'piu' : p.tipo === 'cambia' ? 'modifica' : 'cestino'), el('span', {}, q ? NOMI[p.tipo](titoloDi(q.primo)) : SENZA[p.tipo]),
      q && el('button.icona', { title: t('Fammi vedere dove'), 'aria-label': t('Fammi vedere dove'), onclick: fammi }, icona('vai'))),
    el('div', { class: `testo-nuovo${p.tipo === 'togli' ? ' di-prima' : ''}` }, anteprima(p.tipo === 'togli' ? vecchio : testo)),
    p.tipo === 'cambia' && vecchio && confronto(vecchio),
    !pdf && !q && el('p.divisore', {}, t('Questo pezzo degli appunti nel frattempo è cambiato.')),
    !pdf && el('div.azioni', {},
      q ? (testo || p.tipo === 'togli') && el('button.primario', { onclick: () => accetta(s, j, [p.i]) }, TASTO[p.tipo])
        : app.haClaude && el('button.pillola', { onclick: () => chiediSu(s, t('Gli appunti sono cambiati: rifai la proposta.')) }, icona('claude'), t('Rifai la proposta')),
      aggiunge && testo && el('button.pillola', { onclick: () => accendi({ testo, s, j, quale: p.i }) }, t('Scelgo io dove'))));
}

/** Una risposta di Claude nel margine: il testo, le sue proposte, e il tasto per metterla negli appunti. */
export function risposta(s, j) {
  const d = s.dialogo[j], pezzi = spezza(d.testo), proposte = pezzi.filter(p => p.tipo), pdf = app.pagina.tipo === 'pdf';
  const tutti = proposte.length && !pdf ? diAdesso() : [], corpo = el('div.risposta', {}, pezzi.flatMap(p => p.tipo ? [carta(s, j, p, tutti)] : [...rendi(p.testo)]));
  if (pdf) return [corpo];
  // Gli mancava un pezzo di pagina: con un tasto lo legge, e la risposta nuova prende il posto di questa.
  if (vuoleAltro(d.testo) && j === s.dialogo.length - 1 && s.dialogo[j - 1]?.ruolo === 'tu' && app.haClaude)
    return [corpo, el('div.azioni', {}, el('button.primario.leggi-tutto', { onclick: () => { leggiTutto(s); const [prima] = s.dialogo.splice(j - 1); chiediSu(s, prima.testo); } }, icona('libreria'), t('Fagli leggere tutta la pagina')))];
  if (!proposte.length) return [corpo, el('div.sotto-risposta', {}, el('button', { 'data-porta': j, title: sulTablet ? '' : t('Clicca, poi scegli il punto. Oppure trascinalo nel testo.'), onclick: () => accendi({ testo: testoDi(d), s }) }, icona('inserisci'), t('Metti negli appunti')))];
  const aperte = proposte.length > 1 ? pronte(s, j) : [];
  if (aperte.length > 1 && aperte.every(x => x.q && (x.testo || x.p.tipo === 'togli')) && !siToccano(aperte))
    corpo.append(el('div.azioni', {}, el('button.primario', { onclick: () => accetta(s, j) }, t('Accetta tutte e {0}', aperte.length))));
  return [corpo];
}
/** La stessa cosa mentre arriva: le proposte si leggono già, ma i tasti compaiono alla fine. */
export const viva = testo => spezza(testo, true).flatMap(p => p.tipo
  ? [el('div', { class: `proposta ${p.tipo}` }, el('div.capo', {}, icona(p.tipo === 'togli' ? 'cestino' : p.tipo === 'cambia' ? 'modifica' : 'piu'), el('span', {}, SENZA[p.tipo])), el('div.testo-nuovo', {}, ...rendi(p.contenuto)))]
  : [...rendi(p.testo)]);

/** Porta al punto e fa vedere la riga, o i blocchi, per un momento. */
function mostraDove(q) {
  vaiA(q.primo);
  const suoi = [];
  if (q.da === q.a) {
    // Lo scorrimento deve finire, prima di sapere dove sta il bordo.
    const segna = () => { const r = [...q.primo.getClientRects()].at(q.sotto ? -1 : 0); if (r) riga({ r, y: q.sotto ? r.bottom : r.top, sotto: q.sotto }); };
    setTimeout(segna, 420);
    setTimeout(() => { if (!acceso()) riga(null); }, 2600);
  } else for (let b = q.primo; b; b = b.nextElementSibling) { suoi.push(b); if (b === q.ultimo) break; }
  suoi.forEach(b => { b.classList.remove('lampo'); void b.offsetWidth; b.classList.add('lampo'); });
}

// ── Scegliere il punto ──────────────────────────────────────

let prima = () => {};
/** `spegniAltri()` chiude quello che usa i clic nel testo. L'ascolto della penna deve già esserci: dopo un tratto arriva un clic che non conta. */
export function collega(spegniAltri) { prima = spegniAltri; document.addEventListener('click', clic, true); }

let ora = null;   // {testo, disegno, resto, solo, s, j, quale}: che cosa si sta mettendo

export const acceso = () => !!ora;
/** Da adesso un clic nel testo mette lì `testo`. Con `quale` è una proposta della risposta `j`, che così risulta accettata. */
export function accendi({ testo, s, j, quale }) {
  if (!app.pagina || app.pagina.tipo === 'pdf') return;
  prima();
  getSelection().removeAllRanges();
  const disegno = soloDisegni(testo), resto = senzaDisegni(testo);
  // Di una risposta con un disegno di solito serve il disegno: il resto è il commento.
  ora = { testo, disegno, resto, solo: quale === undefined && !!disegno, s, j, quale };
  if (innerWidth <= 900 && app.preferenze.margine) margine(false);
  S.hidden = false;
  document.body.classList.add('metti');
  barra();
}
export function spegni() {
  if (!ora) return;
  ora = null;
  S.hidden = true;
  document.body.classList.remove('metti');
  riga(null);
}

function barra() {
  const { disegno, resto, solo, s, quale } = ora, suo = ultimoPezzo(s), scelta = (v, nome) => el('button', { 'aria-pressed': String(solo === v), onclick: () => { ora.solo = v; barra(); } }, nome);
  S.replaceChildren(...[
    el('span.che', {}, icona('inserisci'), el('span', {}, sulTablet ? t('Tocca il punto dove metterlo') : t('Clicca il punto dove metterlo'))),
    disegno && resto && quale === undefined && el('span.due-scelte', { role: 'group', 'aria-label': t('Che cosa mettere') }, scelta(true, t('Solo il disegno')), scelta(false, t('Tutta la risposta'))),
    suo && el('button.pieno', { onclick: () => scrivi(tratto(suo).a) }, t('Sotto questo punto')),
    el('button', { onclick: spegni }, t('Annulla|chiudi'))].filter(Boolean));
}

async function scrivi(n) {
  const { testo, disegno, solo, s, j, quale } = ora;
  spegni();
  await cambia([{ da: n, a: n, testo: solo ? disegno : testo }], FATTO.dopo, (si, primo) => dopoModifica(s.id, { si, primo, j, quali: quale === undefined ? [] : [quale], ancora: s.ancora }));
}

/** Il posto fra due blocchi più vicino al puntatore: {n, r, y, sotto}, con `n` la riga del Markdown. */
function dove(x, y) {
  const q = L.getBoundingClientRect(), tutti = appunti();
  if (x < q.left || x > q.right || y < q.top || y > q.bottom) return null;
  if (!tutti.length) { const n = fineTitolo(), r = T.getBoundingClientRect(); return { n, r, y: r.top + 60 }; }
  let suo = null, lontano = Infinity;
  for (const b of tutti) for (const r of b.getClientRects()) {
    if (r.bottom < q.top || r.top > q.bottom || r.right < q.left || r.left > q.right) continue;
    // Di lato si va in un'altra colonna: pesa di più che in alto e in basso.
    const d = 3 * Math.max(r.left - x, 0, x - r.right) + Math.max(r.top - y, 0, y - r.bottom);
    if (d < lontano) { lontano = d; suo = { b, r }; }
  }
  if (!suo) return null;
  const pezzi = [...suo.b.getClientRects()].filter(r => r.height), qui = pezzi.findIndex(r => r.top === suo.r.top && r.left === suo.r.left);
  const sopra = pezzi.slice(0, qui).reduce((h, r) => h + r.height, 0) + Math.min(suo.r.height, Math.max(0, y - suo.r.top)), intero = pezzi.reduce((h, r) => h + r.height, 0);
  const siVede = (r, lato) => r[lato] >= q.top - 8 && r[lato] <= q.bottom + 8 && r.right > q.left && r.left < q.right;
  let sotto = sopra > intero / 2;
  // Di un blocco più lungo dello schermo vale il bordo che si vede.
  const cima = pezzi[0], fondo = pezzi.at(-1);
  if (sotto && !siVede(fondo, 'bottom') && siVede(cima, 'top')) sotto = false;
  else if (!sotto && !siVede(cima, 'top') && siVede(fondo, 'bottom')) sotto = true;
  const r = sotto ? fondo : cima, { da, a } = tratto(suo.b);
  return { n: sotto ? a : da, r, y: sotto ? r.bottom : r.top, sotto };
}

/** La riga che fa vedere dove andrà. */
function riga(p) {
  Q.hidden = !p;
  if (!p) return;
  const q = L.getBoundingClientRect();
  Q.style.left = `${p.r.left}px`;
  Q.style.width = `${p.r.width}px`;
  Q.style.top = `${Math.max(q.top + 2, Math.min(q.bottom - 5, p.y + (p.sotto ? 6 : -9)))}px`;
}

let giro = 0;
document.addEventListener('pointermove', e => {
  if (!ora || tira || e.pointerType === 'touch' || giro) return;
  const { clientX: x, clientY: y } = e;
  giro = requestAnimationFrame(() => { giro = 0; if (ora) riga(T.contains(e.target) || e.target === L ? dove(x, y) : null); });
}, { passive: true });
L.addEventListener('scroll', () => { if (!tira) riga(null); }, { passive: true });

function clic(e) {
  if (!ora || tira || e.defaultPrevented || !L.contains(e.target) || !getSelection().isCollapsed) return;
  e.preventDefault();
  e.stopPropagation();
  const p = dove(e.clientX, e.clientY);
  if (p) scrivi(p.n);
}

// ── Trascinare ──────────────────────────────────────────────

let tira = null;   // {ombra, timer}: si sta trascinando

$('#schede').addEventListener('pointerdown', e => {
  if (e.pointerType !== 'mouse' || e.button || app.pagina?.tipo === 'pdf') return;
  const img = e.target.closest('img.disegno'), tasto = e.target.closest('[data-porta]'), s = segno(e.target.closest('.scheda')?.dataset.id);
  if (!s || !img && !tasto) return;
  const testo = img ? img.src.startsWith('data:image/svg') && `\`\`\`svg\n${decodeURIComponent(img.src.slice(img.src.indexOf(',') + 1))}\n\`\`\`` : s.dialogo[+tasto.dataset.porta]?.testo;
  if (!testo) return;
  const { clientX: x0, clientY: y0 } = e;
  let ultimo = e;
  const muovi = x => {
    ultimo = x;
    if (!tira) {
      if (Math.hypot(x.clientX - x0, x.clientY - y0) < 6) return;
      accendi({ testo, s });
      const figura = img?.cloneNode() ?? (ora.solo ? anteprima(ora.disegno).map(f => f.querySelector?.('img')).find(Boolean) : null);
      tira = { ombra: el('div.ombra-trascinata', {}, figura ?? [icona('inserisci'), t('Metti negli appunti')]), timer: setInterval(aiBordi, 90) };
      document.body.append(tira.ombra);
      document.body.classList.add('trascina');
    }
    x.preventDefault();
    tira.ombra.style.transform = `translate(${x.clientX + 12}px, ${x.clientY + 10}px)`;
    riga(dove(x.clientX, x.clientY));
  };
  // Vicino ai bordi il testo scorre: il punto giusto può essere fuori dallo schermo.
  let fermo = 0;
  const aiBordi = () => {
    const q = L.getBoundingClientRect(), { clientX: x, clientY: y } = ultimo;
    if (x < q.left || x > q.right) return fermo = 0;
    if (modo() === 'pagine') {
      const verso = x > q.right - 36 ? 1 : x < q.left + 36 ? -1 : 0;
      fermo = verso ? fermo + 1 : 0;
      if (fermo === 7) { fermo = -5; riga(null); sfoglia(verso); }
    } else {
      const v = y < q.top + 48 ? -1 : y > q.bottom - 48 ? 1 : 0;
      if (v) { L.scrollBy({ top: v * 34, behavior: 'instant' }); riga(dove(x, y)); }
    }
  };
  const lascia = x => {
    removeEventListener('pointermove', muovi);
    removeEventListener('pointerup', lascia);
    removeEventListener('pointercancel', lascia);
    if (!tira) return;
    clearInterval(tira.timer);
    tira.ombra.remove();
    document.body.classList.remove('trascina');
    // Il clic che segue il rilascio non deve aprire il disegno né contare due volte.
    const zitto = c => { c.preventDefault(); c.stopPropagation(); };
    addEventListener('click', zitto, { capture: true, once: true });
    setTimeout(() => { removeEventListener('click', zitto, { capture: true }); }, 0);
    tira = null;
    const p = x.type === 'pointerup' && ora && dove(x.clientX, x.clientY);
    p ? scrivi(p.n) : spegni();
  };
  addEventListener('pointermove', muovi);
  addEventListener('pointerup', lascia);
  addEventListener('pointercancel', lascia);
});
