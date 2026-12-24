// Come la pagina occupa lo schermo: colonne da sfogliare, scorrimento e la mappa in basso.
import { $, el, sulTablet } from './ponte.js';
import { app } from './stato.js';
import * as tempo from './tempo.js';
import { mappa, ancora, ritrova, intervallo } from './ancora.js';

const L = $('#lettore'), T = $('#testo'), fondo = $('#fondo');
let colonne = 2, passo = 1, totale = 1, bordo = 40, spazio = 48;
let animazione = 0, attesa, partenza = null, suSezione = () => {}, sezioni = [], sezioneAttuale = -2;
let suFermo = () => {}, suDisegno = () => {};
let qui = null, fermo = null, sospeso = false, misura;   // il punto di lettura, dov'era lo scorrimento quando lo si è preso, e se una pagina si sta ancora aprendo

/** Sul tablet e sul telefono gli appunti si scorrono sempre in verticale. */
export const modo = () => !app.pagina ? 'vuoto' : app.pagina.tipo === 'pdf' ? 'slide-pdf' : sulTablet || app.preferenze.colonne === '1' ? 'scorri' : 'pagine';
export const quandoCambiaSezione = f => { suSezione = f; };
/** `f(punto)` ogni volta che ci si ferma in un punto diverso. */
export const quandoSiFerma = f => { suFermo = f; };
/** `f()` dopo ogni impaginazione. */
export const quandoDisegna = f => { suDisegno = f; };
/** Mentre una pagina si apre il punto di lettura non si tocca. */
export const sospendi = () => { sospeso = true; clearTimeout(misura); };
const stringi = (v, a, b) => Math.max(a, Math.min(b, v));

function quante(larghezza, corpo) {
  const scelte = app.preferenze.colonne;
  if (modo() === 'slide-pdf') return scelte === 'auto' ? (larghezza > 1500 ? 3 : larghezza > 760 ? 2 : 1) : +scelte;
  // Una riga comoda è di circa 29 volte il corpo del testo; sotto i 250 punti non si legge più.
  const ideali = Math.round((larghezza - 2 * bordo + spazio) / (29 * corpo + spazio));
  const massime = Math.floor((larghezza - 2 * bordo + spazio) / (250 + spazio));
  return stringi(scelte === 'auto' ? ideali : +scelte, 1, Math.max(1, Math.min(scelte === 'auto' ? 4 : 3, massime)));
}

/** Rifà l'impaginazione restando dove si stava leggendo, oppure andando al punto `da` (null: dall'inizio). */
export function disponi({ da } = {}) {
  if (sospeso && da === undefined) return;
  sospeso = false;
  const m = modo();
  if (da === undefined) da = mosso() ? punto() : qui;
  clearTimeout(misura);
  for (const c of ['vuoto', 'pagine', 'scorri', 'slide-pdf']) document.body.classList.toggle(c, c === m);
  fermaAnimazione();
  const W = L.clientWidth, corpo = app.preferenze.corpo;
  T.style.setProperty('--corpo', corpo + 'px');
  if (m === 'pagine') {
    bordo = Math.round(stringi(W * .036, 26, 68));
    spazio = Math.round(stringi(W * .042, 34, 68));
    colonne = quante(W, corpo);
    const larga = Math.floor((W - 2 * bordo - spazio * (colonne - 1)) / colonne);
    passo = larga + spazio;
    bordo = Math.floor((W - larga * colonne - spazio * (colonne - 1)) / 2);
    for (const [k, v] of Object.entries({ colonne, larga: `${passo * colonne - spazio}px`, spazio: `${spazio}px`, bordo: `${bordo}px` })) T.style.setProperty('--' + k, v);
    adattaFormule();
    riservaTitoli();
    totale = Math.max(1, Math.round((T.scrollWidth + spazio) / passo));
    fondo.style.left = `${2 * bordo + Math.max(totale, colonne) * passo - spazio - 1}px`;
  } else {
    fondo.style.left = '0';
    L.scrollLeft = 0;
    colonne = m === 'slide-pdf' && W > 560 ? quante(W, corpo) : 1;   // sul telefono una slide per riga
    T.style.setProperty('--colonne', colonne);
    adattaFormule();
  }
  if (!da || !vaiAlPunto(da, { subito: true, silenzioso: true })) { L.scrollLeft = L.scrollTop = 0; da = null; }
  disegnaMappa();
  qui = m === 'vuoto' ? null : da?.testo || da?.slide ? da : punto();
  fermo = scorso();
  mostraPremute();
  suDisegno();
}

function mostraPremute() {
  const attive = modo() === 'scorri' ? 1 : colonne > 1 ? colonne : 0;
  for (const b of $('#colonne').children) b.setAttribute('aria-pressed', b.dataset.comando === `colonne-${attive}`);
}

/**
 * Le formule più larghe della colonna: se manca poco si stringono, altrimenti vanno a capo dopo un uguale o un più.
 * Quelle che non si possono spezzare (matrici, frazioni lunghe) e le tabelle larghe si rimpiccioliscono: con un clic si
 * vedono in grande. Non devono mai scorrere: WebKit non disegna affatto un blocco che scorre dentro una colonna.
 */
function adattaFormule() {
  const f = [...T.querySelectorAll('.mate.blocco')];
  f.forEach(m => { m.style.fontSize = ''; m.classList.remove('spezzata'); });
  const quanto = m => m.clientWidth / m.scrollWidth;
  const larghe = f.map(m => [m, quanto(m)]).filter(([, q]) => q < 1);
  for (const [m, q] of larghe) if (q < .84) m.classList.add('spezzata');
  const misure = larghe.map(([m]) => quanto(m));
  larghe.forEach(([m], i) => { if (misure[i] < 1) m.style.fontSize = `${Math.max(.4, misure[i] * .985)}em`; });
  const tabelle = [...T.querySelectorAll('.tabella')];
  tabelle.forEach(t => { t.style.fontSize = ''; t.classList.remove('spezzata', 'fitta'); });
  const quote = tabelle.map(quanto);
  tabelle.forEach((t, i) => { if (quote[i] < 1) t.style.fontSize = `${Math.max(.82, quote[i] * .97)}em`; });
  // Piccole oltre così non si leggono: piuttosto si spezzano le parole.
  const spezzate = tabelle.filter((t, i) => quote[i] < 1 && quanto(t) < 1);
  spezzate.forEach(t => {
    // Nessuna colonna diventa una striscia di lettere: a ognuna almeno due terzi della sua parte.
    t.style.setProperty('--cella', `${Math.floor(t.clientWidth / (t.querySelector('tr')?.cells.length || 1) * .68)}px`);
    t.classList.add('spezzata');
  });
  const fitte = spezzate.filter(t => quanto(t) < 1);
  fitte.forEach(t => t.classList.add('fitta'));
  fitte.forEach(t => { const q = quanto(t); if (q < 1) t.style.fontSize = `${parseFloat(t.style.fontSize) * q * .97}em`; });
}

/** Un titolo seguito da una figura o da una tabella che non si può spezzare le sta sempre sopra, nella stessa colonna. */
function riservaTitoli() {
  const alta = T.clientHeight, misure = [];
  for (const h of T.querySelectorAll(':scope > :is(h2, h3, h4)')) {
    let n = h.nextElementSibling, quanto = 0;
    while (n?.matches('.rif, h3, h4')) { quanto += n.offsetHeight + 22; n = n.nextElementSibling; }
    const intero = n?.matches('figure, .tabella.corta, .esame, .mate.blocco, pre.corto');
    misure.push([h, intero ? Math.min(quanto + n.offsetHeight + 34, alta - h.offsetHeight - 40) : quanto + app.preferenze.corpo * 5]);
  }
  for (const [h, q] of misure) h.style.setProperty('--riserva', `${Math.max(0, Math.round(q))}px`);
}

const blocchi = () => [...T.children].filter(b => b.dataset.b !== undefined);

function primoBlocco() {
  const q = L.getBoundingClientRect();
  return blocchi().find(b => {
    const r = b.getClientRects()[0];
    return r && (document.body.classList.contains('pagine') ? r.left >= q.left + bordo - 3 : r.bottom > q.top + 12);
  });
}

// ── Il punto di lettura ─────────────────────────────────────

const scorso = () => [L.scrollLeft, L.scrollTop];
const mosso = () => !fermo || Math.hypot(L.scrollLeft - fermo[0], L.scrollTop - fermo[1]) > 3;
/** Vero se un pezzo di testo sta nello schermo o dopo: sfogliando conta la colonna, scorrendo la riga. */
const daLeggere = r => { const q = L.getBoundingClientRect(); return modo() === 'pagine' ? r.left >= q.left + bordo - 4 : r.top >= q.top - 3; };

/**
 * Il primo pezzo di testo che si vede, da ritrovare anche se cambiano le colonne, la grandezza del testo o gli appunti:
 * {ini, fine, testo, prima, dopo} come le note, oppure {slide, giu} nei PDF. In più quanto si è letto e in che sezione si è.
 */
export function punto() {
  if (modo() === 'vuoto' || !T.childElementCount) return null;
  const dati = { quanto: +tempo.letto().toFixed(3), sezione: sezioni[Math.max(0, sezioneAttuale)]?.nome.replace(/^[\p{Extended_Pictographic}\u200d\ufe0f\s]+/u, '').trim() };
  if (modo() === 'slide-pdf') {
    const q = L.getBoundingClientRect(), f = [...T.querySelectorAll('.foglio')].find(f => f.getBoundingClientRect().bottom > q.top + 24), r = f?.getBoundingClientRect();
    return r ? { slide: +f.dataset.n, giu: +Math.max(0, (q.top - r.top) / r.height).toFixed(3), ...dati } : null;
  }
  const tutti = [...T.children], i = tutti.findIndex(b => { const r = b.getClientRects()[0]; return r && daLeggere(r); });
  const { testo, pezzi } = mappa(T), r = document.createRange();
  const rett = (n, a, b) => { r.setStart(n, a); r.setEnd(n, b); return r.getClientRects(); };
  // Il blocco prima può cominciare fuori dallo schermo e finire dentro.
  const vicini = (i < 0 ? tutti.slice(-1) : tutti.slice(Math.max(0, i - 1), i + 3)), primo = pezzi.findIndex(p => vicini.some(b => b.contains(p.nodo)));
  for (const p of primo < 0 ? [] : pezzi.slice(primo)) {
    if (p.atomo) { const a = p.nodo.getClientRects()[0]; if (a && daLeggere(a)) return { ...ancora(testo, p.ini, Math.min(testo.length, p.ini + 60)), ...dati }; continue; }
    const lungo = p.nodo.data.length, ultima = [...rett(p.nodo, 0, lungo)].at(-1);
    if (!ultima || !p.nodo.data.trim() || !daLeggere(ultima)) continue;
    let a = 0, b = lungo - 1;
    while (a < b) { const m = a + b >> 1, x = rett(p.nodo, m, m + 1)[0]; if (x && daLeggere(x)) b = m; else a = m + 1; }
    while (/\s/.test(testo[p.ini + a] ?? '')) a++;
    return { ...ancora(testo, p.ini + a, Math.min(testo.length, p.ini + a + 60)), ...dati };
  }
  return null;
}

const nodoDi = p => {
  if (p.slide) return T.querySelector(`.foglio[data-n="${p.slide}"]`);
  if (p.blocco !== undefined) return T.querySelector(`:scope > [data-b="${p.blocco}"]`);
  const dove = ritrova(mappa(T).testo, p);
  return dove && intervallo(T, dove.ini, dove.ini + 1);
};
export const rettangolo = p => nodoDi(p)?.getClientRects()[0] ?? null;
export function siVede(p) {
  const r = rettangolo(p), q = L.getBoundingClientRect();
  return !!r && (modo() === 'pagine' ? r.left >= q.left - 2 && r.left < q.right : r.bottom > q.top && r.top < q.bottom - 20);
}
/** Dove comincia, sullo schermo, la colonna che contiene un rettangolo. */
export const inizioColonna = r => { const q = L.getBoundingClientRect(); return modo() === 'pagine' ? q.left - L.scrollLeft + bordo + Math.floor((r.left - q.left + L.scrollLeft - bordo + 3) / passo) * passo : T.getBoundingClientRect().left + parseFloat(getComputedStyle(T).paddingLeft); };

/** Falso se quel punto non c'è più e non si sa nemmeno a che altezza era. */
export function vaiAlPunto(p, come = {}) {
  const n = nodoDi(p);
  if (n) {
    vaiA(n, { forza: true, ...come });
    if (p.giu && modo() === 'slide-pdf') L.scrollTop += p.giu * n.getBoundingClientRect().height + 14;
    return true;
  }
  if (!p.quanto) return false;
  if (modo() === 'pagine') vaiColonna(Math.round(p.quanto * totale), come.subito); else L.scrollTop = p.quanto * (L.scrollHeight - L.clientHeight);
  return true;
}

/** Quando lo scorrimento si ferma si prende nota del punto. */
function prendiNota() {
  clearTimeout(misura);
  misura = setTimeout(() => {
    if (sospeso || animazione || modo() === 'vuoto' || !mosso()) return;
    fermo = scorso();
    if (qui = punto()) suFermo(qui);
  }, 180);
}

// ── Spostarsi ───────────────────────────────────────────────

function fermaAnimazione() { cancelAnimationFrame(animazione); animazione = 0; clearTimeout(attesa); partenza = null; }

function scorriA(x, subito) {
  fermaAnimazione();
  if (subito || document.hidden || matchMedia('(prefers-reduced-motion: reduce)').matches) { L.scrollLeft = x; aggiorna(); return; }
  const da = L.scrollLeft, t0 = performance.now();
  const avanti = t => {
    const k = stringi((t - t0) / 260, 0, 1);
    L.scrollLeft = da + (x - da) * (1 - (1 - k) ** 3);
    if (k < 1) animazione = requestAnimationFrame(avanti);
    else { animazione = 0; aggiorna(); }
  };
  animazione = requestAnimationFrame(avanti);
}

const colonnaAttuale = () => Math.round(L.scrollLeft / passo);
let meta = 0;
function vaiColonna(n, subito) {
  meta = stringi(n, 0, Math.max(0, totale - colonne));
  scorriA(meta * passo, subito);
}

/** Avanti o indietro: di una schermata, oppure di una colonna sola. */
export function sfoglia(verso, unaColonna) {
  if (modo() === 'pagine') vaiColonna((animazione ? meta : colonnaAttuale()) + verso * (unaColonna ? 1 : colonne));
  else L.scrollBy({ top: verso * (unaColonna ? 90 : L.clientHeight * .88), behavior: document.hidden ? 'instant' : 'smooth' });
}
export function estremo(fine) {
  if (modo() === 'pagine') vaiColonna(fine ? totale : 0);
  else L.scrollTo({ top: fine ? L.scrollHeight : 0 });
}

/** Porta in vista un elemento o un intervallo di testo. */
export function vaiA(cosa, { subito, forza, silenzioso } = {}) {
  const r = cosa.getClientRects()[0], q = L.getBoundingClientRect();
  if (!r) return;
  if (modo() === 'pagine') {
    const c = Math.floor((r.left - q.left + L.scrollLeft - bordo + 3) / passo), ora = colonnaAttuale();
    if (!forza && c >= ora && c < ora + colonne) return;
    vaiColonna(forza || colonne < 3 ? c : c - 1, subito);
  } else {
    if (!forza && r.top > q.top + 20 && r.bottom < q.bottom - 60) return;
    const su = r.top - q.top + L.scrollTop - (forza ? 14 : L.clientHeight * .3), salto = su - L.scrollTop, h = L.clientHeight;
    const secco = subito || document.hidden || matchMedia('(prefers-reduced-motion: reduce)').matches;
    // Da lontano lo scorrimento durerebbe troppo: si parte già a una schermata dall'arrivo.
    if (!secco && Math.abs(salto) > 3 * h) L.scrollTo({ top: su - Math.sign(salto) * h, behavior: 'instant' });
    L.scrollTo({ top: su, behavior: secco ? 'instant' : 'smooth' });
  }
  if (!silenzioso) aggiorna();
}

// La rotella verticale sfoglia in orizzontale; quando si ferma, la colonna si allinea nel verso del movimento.
L.addEventListener('wheel', e => {
  if (modo() !== 'pagine' || e.ctrlKey) return;
  if (animazione) fermaAnimazione();
  partenza ??= colonnaAttuale();
  if (Math.abs(e.deltaY) > Math.abs(e.deltaX)) {
    e.preventDefault();
    L.scrollLeft += e.deltaMode === 1 ? e.deltaY * 24 : e.deltaY;
  }
  clearTimeout(attesa);
  attesa = setTimeout(allinea, 110);
}, { passive: false });

function allinea() {
  if (partenza === null) return;
  const fatto = L.scrollLeft - partenza * passo;
  const c = Math.abs(fatto) < 5 ? partenza : fatto > 0 ? Math.ceil((L.scrollLeft - 5) / passo) : Math.floor((L.scrollLeft + 5) / passo);
  vaiColonna(c);
}

let quadro = 0;
L.addEventListener('scroll', () => {
  if (!quadro) quadro = requestAnimationFrame(() => { quadro = 0; if (!animazione) aggiorna(); else muoviVista(); });
}, { passive: true });

// ── Mappa in basso: una sezione per tratto, un punto per ogni segno ──

export function dove(r) {
  const q = L.getBoundingClientRect();
  if (modo() !== 'pagine') return (r.top - q.top + L.scrollTop) / Math.max(1, L.scrollHeight);
  const t = T.getBoundingClientRect(), c = Math.floor((r.left - q.left + L.scrollLeft - bordo + 3) / passo);
  return (c + stringi((r.top - t.top) / t.height, 0, .999)) / Math.max(totale, colonne);
}

export function disegnaMappa() {
  if (modo() === 'vuoto') return;
  const capi = modo() === 'slide-pdf' ? [...T.querySelectorAll('.foglio')] : [...T.querySelectorAll(':scope > h2')];
  const inizi = capi.map(c => ({ nodo: c, a: dove(c.getClientRects()[0] ?? c.getBoundingClientRect()), nome: c.dataset.nome ?? c.textContent }));
  if (modo() === 'slide-pdf' && colonne > 1) inizi.forEach((s, i) => { s.a = i / inizi.length; });
  if (!inizi.length || inizi[0].a > .004) inizi.unshift({ nodo: T.firstElementChild, a: 0, nome: app.pagina.titolo });
  const fine = modo() === 'pagine' ? totale / Math.max(totale, colonne) : 1;
  sezioni = inizi.map((s, i) => ({ ...s, b: inizi[i + 1]?.a ?? fine }));
  $('#tratti').replaceChildren(...sezioni.map(s => {
    const i = el('i');
    i.style.left = `${s.a * 100}%`;
    i.style.width = `max(2px, calc(${(s.b - s.a) * 100}% - 3px))`;
    return i;
  }));
  const letti = [...T.children].map(nodo => ({ nodo, r: nodo.getClientRects() })).filter(b => b.r.length), ultimo = letti.at(-1)?.r;
  if (ultimo) tempo.prepara(letti.map(({ nodo, r }) => ({ nodo, a: dove(r[0]) })), dove({ left: ultimo[ultimo.length - 1].left, top: ultimo[ultimo.length - 1].bottom }));
  disegnaPunti();
  sezioneAttuale = -2;
  aggiorna();
}

export function disegnaPunti() {
  const visti = new Set();
  $('#punti').replaceChildren(...[...T.querySelectorAll('[data-segno]:not([data-formula], .nascosta)')].flatMap(m => {
    if (visti.has(m.dataset.segno)) return [];
    visti.add(m.dataset.segno);
    const r = m.getClientRects()[0];
    if (!r) return [];
    const p = el('i');
    p.className = m.className.replace(/segnato|composta/, '');
    p.style.left = `${dove(r) * 100}%`;
    return [p];
  }));
}

/** Quello che si vede, in frazioni della mappa: [inizio, quanto]. */
function finestra() {
  const tutte = Math.max(totale, colonne);
  return modo() === 'pagine' ? [L.scrollLeft / passo / tutte, Math.min(colonne, totale) / tutte] : [L.scrollTop / L.scrollHeight, Math.min(1, L.clientHeight / L.scrollHeight)];
}

function muoviVista() {
  const [da, quanto] = finestra();
  $('#vista').style.left = `${da * 100}%`;
  $('#vista').style.width = `${quanto * 100}%`;
}

function aggiorna() {
  if (modo() === 'vuoto' || !sezioni.length) return;
  muoviVista();
  const [da, quanto] = finestra();
  tempo.segna(da, da + quanto);
  const punto = modo() === 'pagine' ? (colonnaAttuale() + .98) / Math.max(totale, colonne) : (L.scrollTop + L.clientHeight * .25) / L.scrollHeight;
  const i = Math.max(0, sezioni.findLastIndex(s => s.a <= punto));
  if (i !== sezioneAttuale) {
    sezioneAttuale = i;
    [...$('#tratti').children].forEach((t, n) => t.classList.toggle('qui', n === i));
    suSezione(sezioni[i]);
  }
  prendiNota();
}

const M = $('#mappa');
const suMappa = e => { const r = M.getBoundingClientRect(); return stringi((e.clientX - r.left) / r.width, 0, .9999); };
// Col dito o con la penna la mappa si trascina, per arrivare in fretta lontano.
let tira = false;
M.addEventListener('pointerdown', e => {
  if (e.pointerType === 'mouse' || modo() === 'pagine') return;
  tira = true;
  M.setPointerCapture?.(e.pointerId);
  M.classList.add('tira');
  etichetta(e);
});
M.addEventListener('pointermove', e => {
  if (tira) L.scrollTop = suMappa(e) * L.scrollHeight - L.clientHeight / 3;
  if (tira || e.pointerType === 'mouse') etichetta(e);
});
for (const fine of ['pointerup', 'pointercancel']) M.addEventListener(fine, () => { tira = false; M.classList.remove('tira'); });

function etichetta(e) {
  const x = suMappa(e), i = sezioni.findLastIndex(s => s.a <= x);
  [...$('#tratti').children].forEach((t, n) => t.classList.toggle('sotto', n === i));
  const et = $('#etichetta');
  et.textContent = sezioni[i] ? sezioni[i].nome + (modo() === 'slide-pdf' || !app.impostazioni.tempo ? '' : ` · ${tempo.fra(sezioni[i].a, sezioni[i].b)}`) : '';
  const mezza = et.offsetWidth / 2;
  et.style.left = `${stringi(x * M.clientWidth, mezza, M.clientWidth - mezza)}px`;
}
M.addEventListener('click', e => {
  const x = suMappa(e);
  if (modo() === 'pagine') vaiColonna(Math.floor(x * Math.max(totale, colonne)) - (colonne > 2 ? 1 : 0));
  else L.scrollTo({ top: x * L.scrollHeight - L.clientHeight / 3, behavior: 'smooth' });
});

let ridisegna, larghezza = 0;
new ResizeObserver(() => {
  clearTimeout(ridisegna);
  ridisegna = setTimeout(() => {
    const cambiata = L.clientWidth !== larghezza;
    larghezza = L.clientWidth;
    // Se si apre la tastiera cambia solo l'altezza: il testo che scorre resta dov'è.
    if (modo() === 'scorri' && !cambiata) aggiorna(); else if (modo() !== 'vuoto') disponi();
  }, 60);
}).observe(L);

/** Il blocco della pagina che contiene un nodo: serve a sapere in che sezione siamo. */
export const bloccoDi = nodo => (nodo.nodeType === 1 ? nodo : nodo.parentElement).closest('#testo > *');
export const primoInVista = primoBlocco;
export const misure = () => ({ colonne, totale, passo, colonna: colonnaAttuale(), sezioni: sezioni.length });
