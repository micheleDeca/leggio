// Evidenziazioni, note e spiegazioni: nel testo, nel margine e, se si vuole, inserite fra un paragrafo e l'altro.
//
// Un segno è {id, ancora, pagina, colore, nota, dialogo, nelTesto, creato} e, se lì c'è una formula aggiustata, {formula, grande}.
// `ripasso` è 'titolo' o 'frase' se quel punto non deve mancare nel ripasso; `importante` è la stella di un'evidenziazione.
// `ancora` è null per le note e le domande sull'intera pagina; `pagina` è il numero della slide nei PDF;
// `nota` è null finché non se ne scrive una; `dialogo` è l'elenco [{ruolo: 'tu' | 'claude', testo}]. Una risposta che propone
// di cambiare gli appunti ha anche `posti` e `fatte` (vedi proposte.js).
import { $, el, icona, avvisa, chiama, idNuovo } from './ponte.js';
import { app, salvaSegni, salvaPreferenze, impronta, foglio, inPagine } from './stato.js';
import { t } from './lingua.js';
import { mappa, ritrova, avvolgi, scarta, leggibile, daPosti } from './ancora.js';
import { rendi, formula } from './testo.js';
import { modo, disponi, disegnaPunti, vaiA, bloccoDi, primoInVista } from './lettore.js';
import { manda, domanda, pronto } from './claude.js';
import { modifica } from './scrivi.js';
import { testoDi, haProposte, postiCitati, spezza } from './proposte.js';
import { risposta, viva } from './metti.js';
import { haDisegni, STILI } from './disegno.js';
import * as contesto from './contesto.js';
import { notaInMarkdown } from './esporta.js';
import * as slide from './slide.js';

const T = $('#testo');
export const COLORI = ['giallo', 'verde', 'rosa', 'azzurro'];
const SPIEGA = t('Spiegami questo punto.');
/** La domanda sottintesa, che nel margine non si ripete: può essere stata fatta con l'app in un'altra lingua. */
export const eSpiega = testo => [SPIEGA, 'Spiegami questo punto.', 'Explain this point to me.'].includes(testo);
const DISEGNO = t('Un disegno');
const SEGUITI = [[t('Più semplice'), t('Spiegamelo in modo più semplice, con un’analogia.')], [t('Un esempio'), t('Fammi un esempio concreto, svolto passo per passo.')], [DISEGNO, t('Spiegamelo con un disegno.')],
  [t('Domanda d’esame'), t('Fammi una domanda che potrebbe uscire all’esame su questo punto, poi la risposta che daresti tu.')]];

const inCorso = new Map();   // id del segno → {testo, errore, ferma}
const posti = new Map();     // id del segno → {ini, fine} nel testo di adesso, o null se non si trova più
let attivo = null;           // la nota di cui si sta parlando: nella vista «Questo punto» si vede solo lei

export const segno = id => app.segni.find(s => s.id === id);
const radiceDi = s => app.pagina.tipo === 'pdf' ? T.querySelector(`.foglio[data-n="${s.pagina}"] .strato`) : T;
const nodi = id => T.querySelectorAll(`[data-segno="${id}"]`);
const classi = s => [s.colore && `c-${s.colore}`, s.nota && 'con-nota', s.ripasso && 'scelto', (s.dialogo.length || inCorso.has(s.id)) && 'con-claude'].filter(Boolean);

const spoglio = s => !s.colore && s.nota === null && !s.dialogo.length;
/** Non c'è più niente da ricordare: il segno si può togliere. */
const inutile = s => spoglio(s) && !s.formula && !s.ripasso;
/** Una formula aggiustata o un punto scelto per il ripasso, senza note: si vede solo nel testo, non nel margine. */
export const muto = s => !!(s.formula || s.ripasso) && spoglio(s) && !inCorso.has(s.id);
export const soloFormula = s => muto(s) && !s.ripasso;
/** Un pezzo colorato e basta, senza niente di scritto. */
export const soloColore = s => !!s.colore && s.nota === null && !s.dialogo.length && !inCorso.has(s.id);
/** Tante evidenziazioni insieme coprirebbero le note vere: dall'elenco si possono togliere, tranne quelle con la stella. */
const minore = s => soloColore(s) && !s.importante;

// ── Nel testo ───────────────────────────────────────────────

function cancella(id) {
  for (const n of nodi(id)) {
    if (n.matches('mark')) scarta(n);
    else if (n.matches('.composta')) n.remove();
    else {
      n.classList.remove('segnato', 'scelto', 'con-nota', 'con-claude', 'nascosta', ...COLORI.map(c => 'c-' + c));
      delete n.dataset.segno;
      delete n.dataset.muto;
      if (n.originale) { n.innerHTML = n.originale.html; n.dataset.tex = n.originale.tex; delete n.originale; }
    }
  }
  T.querySelector(`.innesto[data-di="${id}"]`)?.remove();
}

function disegna(s) {
  cancella(s.id);
  const radice = radiceDi(s);
  if (!s.ancora || !radice) return;
  const p = ritrova(mappa(radice).testo, s.ancora);
  posti.set(s.id, p);
  if (!p) return;
  avvolgi(radice, p.ini, p.fine,
    () => el('mark', { class: classi(s).join(' '), 'data-segno': s.id }),
    n => { if (!soloFormula(s)) n.classList.add(...(muto(s) ? [] : ['segnato']), ...classi(s)); n.dataset.segno = s.id; });
  if (s.formula) componi(s);
  if (muto(s)) nodi(s.id).forEach(n => { n.dataset.muto = ''; });
  if (s.nelTesto) innesta(s);
}

/** Mette la formula aggiustata al posto di quella scritta male. L'originale resta nel documento, nascosto: le altre note non si spostano. */
function componi(s) {
  const suoi = [...nodi(s.id)], primo = suoi[0];
  if (!primo) return;
  if (suoi.length === 1 && primo.matches('.mate')) {
    primo.originale = { html: primo.innerHTML, tex: primo.dataset.tex };
    const d = el('div', { html: formula(s.formula, primo.matches('.blocco')) }).firstElementChild;
    primo.innerHTML = d.innerHTML;
    primo.dataset.tex = d.dataset.tex;
    return;
  }
  suoi.forEach(n => n.classList.add('nascosta'));
  primo.before(el('span', { class: ['composta', ...classi(s)].join(' '), 'data-segno': s.id, html: formula(s.formula, !!s.grande) }));
}

/** Salva una formula aggiustata. `dove` = {segno} oppure {ancora, grande}. */
export function tieniFormula({ segno: s, ancora, grande }, tex) {
  if (!s) return nuovo({ ancora, formula: tex, ...(grande ? { grande } : {}) }, true);
  s.formula = tex;
  cambiato(s, true);
  return s;
}

export function rimettiFormula(s) {
  const prima = s.formula, pagina = app.pagina;
  delete s.formula;
  if (inutile(s)) { app.segni.splice(app.segni.indexOf(s), 1); cancella(s.id); }
  cambiato(s, true);
  avvisa(t('Formula rimessa com’era'), { nome: t('Annulla'), fai: () => {
    if (app.pagina !== pagina) return avvisa(t('Per annullare torna prima sulla pagina della formula'));
    s.formula = prima;
    if (!app.segni.includes(s)) app.segni.push(s);
    cambiato(s, true);
  } });
}

function innesta(s) {
  const ultimo = [...nodi(s.id)].at(-1);
  if (!ultimo || app.pagina.tipo === 'pdf') return;
  const corpo = el('div.corpo');
  if (s.nota) corpo.append(...rendi(s.nota));
  s.dialogo.forEach((d, i) => {
    if (d.ruolo === 'claude') corpo.append(...rendi(testoDi(d)));
    else if (i > 0) corpo.append(el('p', {}, el('strong', {}, d.testo)));
  });
  const blocco = el('div', { class: `innesto${s.dialogo.length ? '' : ' di-nota'}`, 'data-di': s.id },
    el('div.capo', {}, icona(s.dialogo.length ? 'claude' : 'nota'), s.dialogo.length ? t('Spiegazione') : t('Nota'),
      el('button', { onclick: () => { s.nelTesto = false; cambiato(s, true); } }, t('Togli dal testo'))),
    corpo);
  const li = ultimo.closest('li');
  if (li) li.append(blocco);
  else (ultimo.closest('.tabella, blockquote, figure, pre, p, h1, h2, h3, h4') ?? bloccoDi(ultimo)).after(blocco);
}

/** Ridisegna tutto: all'apertura di una pagina. */
export function mostraTutti() {
  posti.clear();
  attivo = null;
  app.segni.forEach(disegna);
}

/** I segni di una slide appena disegnata. */
export function mostraSlide(n) {
  app.segni.filter(s => s.pagina === n).forEach(disegna);
  disegnaPunti();
}

function cambiato(s, impagina) {
  if (app.segni.includes(s)) disegna(s);
  salvaSegni();
  schede();
  impagina ? disponi() : disegnaPunti();
}

// ── Creare e modificare ─────────────────────────────────────

export function nuovo(dati, impagina) {
  const uguale = dati.ancora && app.segni.find(s => s.ancora?.ini === dati.ancora.ini && s.ancora.fine === dati.ancora.fine && s.pagina === dati.pagina);
  if (uguale) {
    if (dati.colore) uguale.colore = dati.colore;
    if (dati.ripasso) uguale.ripasso = dati.ripasso;
    if (dati.importante) { uguale.importante = true; uguale.colore ??= COLORI[0]; }
    if (dati.formula) Object.assign(uguale, { formula: dati.formula, grande: dati.grande });
    if (dati.nota) uguale.nota = uguale.nota ? `${uguale.nota}\n\n${dati.nota}` : dati.nota;
    else if (dati.nota === '') uguale.nota ??= '';
    cambiato(uguale, impagina || uguale.nelTesto);
    return uguale;
  }
  const s = { id: idNuovo(), ancora: null, colore: dati.importante ? COLORI[0] : null, nota: null, dialogo: [], nelTesto: false, creato: new Date().toISOString(), ...dati };
  app.segni.push(s);
  cambiato(s, impagina);
  return s;
}

/** Una passata di evidenziatore. Si fonde con quelle dello stesso colore che tocca e copre quelle di altri colori che ha sotto. */
export function evidenzia({ ini, fine, pagina }, colore) {
  const radice = radiceDi({ pagina });
  if (!radice) return;
  const { testo } = mappa(radice);
  let importante = false;
  for (const s of [...app.segni]) {
    const p = s.pagina === pagina && s.colore && !s.formula && !s.ripasso && s.nota === null && !s.dialogo.length && !inCorso.has(s.id) && posti.get(s.id);
    if (!p) continue;
    const tocca = p.ini < fine && p.fine > ini || testo.slice(p.fine, ini) === ' ' || testo.slice(fine, p.ini) === ' ';
    if (!(s.colore === colore ? tocca : p.ini >= ini && p.fine <= fine)) continue;
    if (s.colore === colore) { ini = Math.min(ini, p.ini); fine = Math.max(fine, p.fine); }
    importante ||= !!s.importante;
    app.segni.splice(app.segni.indexOf(s), 1);
    cancella(s.id);
  }
  return nuovo({ ancora: daPosti(radice, ini, fine), pagina, colore, ...(importante ? { importante } : {}) });
}

export function colora(s, colore) {
  s.colore = s.colore === colore ? null : colore;
  if (!s.colore) delete s.importante;
  if (inutile(s)) return elimina(s);
  cambiato(s, s.nelTesto);
}

/** Mette la stella a un'evidenziazione, o la toglie: con la stella resta nell'elenco anche quando le altre sono nascoste. */
export function stella(s) {
  const pagina = app.pagina, P = app.preferenze;
  if (s.importante) delete s.importante; else s.importante = true;
  cambiato(s);
  // Toglierla dall'elenco che si ha davanti la farebbe sparire sotto le dita: si può tornare indietro.
  if (P.margine && P.vista === 'tutte' && P.soloNote && minore(s)) avvisa(t('Nascosta con le altre evidenziazioni'), { nome: t('Annulla'), fai: () => { if (app.pagina === pagina && app.segni.includes(s) && !s.importante) stella(s); } });
}

export function elimina(s) {
  const i = app.segni.indexOf(s), pagina = app.pagina;
  if (i < 0) return;
  inCorso.get(s.id)?.ferma();
  inCorso.delete(s.id);
  if (s.formula) {
    // Se ne vanno nota e colore; la formula aggiustata resta.
    const { colore, nota, dialogo, nelTesto, ripasso, importante } = s;
    Object.assign(s, { colore: null, nota: null, dialogo: [], nelTesto: false });
    delete s.ripasso;
    delete s.importante;
    cambiato(s, nelTesto);
    if (nota || dialogo.length) avvisa(t('Nota eliminata'), { nome: t('Annulla'), fai: () => { if (app.pagina === pagina) { Object.assign(s, { colore, nota, dialogo, nelTesto, ...(ripasso ? { ripasso } : {}), ...(importante ? { importante } : {}) }); cambiato(s, nelTesto); } } });
    return;
  }
  app.segni.splice(i, 1);
  cancella(s.id);
  salvaSegni();
  schede();
  s.nelTesto ? disponi() : disegnaPunti();
  if (s.nota || s.dialogo.length) avvisa(s.dialogo.length ? t('Spiegazione eliminata') : t('Nota eliminata'), { nome: t('Annulla'), fai: () => {
    if (app.pagina !== pagina) return avvisa(t('Per annullare torna prima sulla pagina della nota'));
    app.segni.splice(i, 0, s);
    cambiato(s, s.nelTesto);
  } });
}

// ── I punti scelti per il ripasso ───────────────────────────

let suScelte = () => {};
export const quandoCambiano = f => { suScelte = f; };
const presi = () => app.segni.filter(s => s.ripasso && !persa(s));
export const quantiScelti = () => presi().length;

/** Nell'ordine del testo: {id, tipo, pagina, nodo, testo}. */
export const scelti = () => presi().sort((a, b) => chiave(a) - chiave(b)).map(s => {
  const p = posti.get(s.id), testo = s.pagina ? s.ancora.testo.replace(/(\p{Ll})-\n(\p{Ll})/gu, '$1$2') : leggibile(T, p.ini, p.fine).replaceAll('[figura]', '');
  return { id: s.id, tipo: s.ripasso, pagina: s.pagina, nodo: nodi(s.id)[0], testo: testo.replace(/\s+/g, ' ').trim() };
}).filter(s => s.testo);

const sopra = ({ ini, fine, pagina }) => presi().filter(s => s.pagina === pagina && (p => p && p.ini < fine && p.fine > ini)(posti.get(s.id)));
export const doveSta = s => ({ ...posti.get(s.id), pagina: s.pagina });
/** Il punto è già tutto dentro una scelta? */
export const giaScelto = dove => sopra(dove).filter(s => (p => p.ini <= dove.ini && p.fine >= dove.fine)(posti.get(s.id)));

function scorda(s) {
  delete s.ripasso;
  inutile(s) ? elimina(s) : cambiato(s);
}
/** Mette un punto fra quelli che non devono mancare nel ripasso; se c'è già, lo toglie. Dice se adesso c'è. */
export function scegli(dove, tipo) {
  const radice = radiceDi(dove), gia = giaScelto(dove);
  if (!radice) return false;
  (gia.length ? gia : sopra(dove)).forEach(scorda);
  if (!gia.length) nuovo({ ancora: daPosti(radice, dove.ini, dove.fine), pagina: dove.pagina, ripasso: tipo });
  return !gia.length;
}
export function scordaScelte() {
  const pagina = app.pagina, tolte = presi().map(s => [s, s.ripasso]);
  tolte.forEach(([s]) => scorda(s));
  avvisa(tolte.length === 1 ? t('Tolto un punto dal ripasso') : t('Tolti {0} punti dal ripasso', tolte.length), { nome: t('Annulla'), fai: () => {
    if (app.pagina !== pagina) return avvisa(t('Per annullare torna prima sulla pagina della nota'));
    for (const [s, tipo] of tolte) { s.ripasso = tipo; if (!app.segni.includes(s)) app.segni.push(s); cambiato(s); }
  } });
}

/** Apre il margine sulla nota di un punto. */
export function mostra(s, scrivi) {
  const chiuso = !app.preferenze.margine;
  if (chiuso) margine(true);
  apriSola(s);
  if (scrivi) $('#schede .nota')?.focus();
  const n = nodi(s.id)[0];
  if (n) vaiA(n, { subito: chiuso });
}

// Su uno schermo piccolo le due barre insieme lascerebbero una colonna sola: quella di sinistra si fa da parte e poi torna.
let barraTolta = false;
export const scordaBarra = () => { barraTolta = false; };
export function margine(aperto) {
  const P = app.preferenze;
  if (aperto && P.barra && innerWidth < 1600) { P.barra = false; barraTolta = innerWidth > 900; }
  else if (!aperto && barraTolta) { P.barra = true; barraTolta = false; }
  document.body.classList.toggle('con-barra', P.barra);
  P.margine = aperto;
  document.body.classList.toggle('con-margine', aperto);
  salvaPreferenze();
  disponi();
}

// ── Claude ──────────────────────────────────────────────────

/** Il testo di una slide o di una pagina di un PDF, con quelle vicine che si è scelto di far leggere. */
async function attorno(n, misura) {
  const [da, a] = contesto.pagine(n, slide.quante(), misura), nome = inPagine(app.pagina) ? 'p.' : 'slide';
  if (da === a && nome === 'slide') return slide.testo(n);
  const testi = await Promise.all(Array.from({ length: a - da + 1 }, async (_, i) => `[${nome} ${da + i}]\n${await slide.testo(da + i)}`));
  return testi.join('\n\n').slice(0, 200000);
}

async function dove(s) {
  if (app.pagina.tipo === 'pdf') {
    const n = s.pagina ?? slide.inVista();
    return { passaggio: s.ancora?.testo, numeroSlide: n, testoSlide: await attorno(n, contesto.misura(s)), figure: [await slide.immagine(n)].filter(Boolean) };
  }
  const p = posti.get(s.id);
  if (!p) return { blocco: primoInVista(), passaggio: s.ancora?.testo };
  const blocco = bloccoDi(nodi(s.id)[0]);
  const figure = mappa(T).pezzi.filter(x => x.atomo && x.nodo.matches('img') && x.ini >= p.ini && x.fine <= p.fine).map(x => x.nodo);
  const passaggio = leggibile(T, p.ini, p.fine).replaceAll('[figura]', '').trim();
  return { blocco, passaggio, figure };
}

/** L'ultimo blocco degli appunti di cui parla una nota, se c'è. */
export const ultimoPezzo = s => { const n = posti.get(s.id) && [...nodi(s.id)].at(-1), b = n && bloccoDi(n); return contesto.conRighe(b) ? b : null; };
const bloccoAttivo = s => s && posti.get(s.id) && nodi(s.id)[0] ? bloccoDi(nodi(s.id)[0]) : primoInVista();

/**
 * Gli appunti sono cambiati partendo da una nota (o si è annullato, con `si` falso), e la pagina si è riaperta. La conversazione resta
 * davanti; le proposte `quali` della risposta `j` risultano accettate; se il pezzo di cui parlava è stato riscritto, lo segue.
 */
export function dopoModifica(id, { si, primo, j, quali = [], ancora }) {
  const s = segno(id), d = s?.dialogo[j];
  if (!s) return;
  if (d) {
    const fatte = new Set(d.fatte);
    quali.forEach(i => si ? fatte.add(i) : fatte.delete(i));
    if (fatte.size) d.fatte = [...fatte].sort((a, b) => a - b); else delete d.fatte;
  }
  if (!si) { if (ancora) s.ancora = ancora; } else if (persa(s) && primo) {
    const suoi = mappa(T).pezzi.filter(p => primo.contains(p.nodo));
    if (suoi.length) s.ancora = daPosti(T, suoi[0].ini, suoi.at(-1).fine);
  }
  attivo = id;
  cambiato(s, s.nelTesto);
}

export const occupato = () => [...inCorso.values()].some(v => !v.errore);

export async function chiediSu(s, testo = SPIEGA) {
  if (!pronto()) { if (app.segni.includes(s) && inutile(s)) elimina(s); return; }
  if (inCorso.has(s.id) && !inCorso.get(s.id).errore) return;
  // Se l'ultima domanda è rimasta senza risposta, quella nuova la sostituisce.
  if (s.dialogo.at(-1)?.ruolo === 'tu') s.dialogo.pop();
  s.dialogo.push({ ruolo: 'tu', testo });
  const pagina = app.pagina, segni = pagina.segni, stato = { testo: '', errore: null, ferma: () => {} };
  inCorso.set(s.id, stato);
  disegna(s);
  mostra(s);
  tenuto = null;
  segui();
  let disegno = 0;
  const aggiorna = () => {
    clearTimeout(disegno);
    disegno = 0;
    const r = $('#schede').querySelector(`[data-id="${s.id}"] .risposta.viva`);
    if (r) { r.replaceChildren(...viva(stato.testo)); r.nextElementSibling?.matches('.attesa') && r.nextElementSibling.classList.toggle('muta', !!stato.testo); segui(); }
  };
  try {
    const { sistema, contenuto, segnali } = await domanda(await dove(s), s.dialogo, s.nota, contesto.misura(s));
    stato.ferma = manda({ sistema, contenuto,
      pezzo: t => { stato.testo += t; disegno ||= setTimeout(aggiorna, 70); },
      fine: errore => {
        clearTimeout(disegno);
        if (!segni.includes(s)) return;
        if (stato.testo) { s.dialogo.push({ ruolo: 'claude', testo: stato.testo, ...(haProposte(stato.testo) ? { posti: postiCitati(stato.testo, segnali) } : {}) }); inCorso.delete(s.id); }
        else if (errore) stato.errore = errore;
        else { s.dialogo.pop(); inCorso.delete(s.id); }
        // La risposta può arrivare quando si sta già leggendo un'altra pagina.
        if (app.pagina === pagina) {
          if (inutile(s) && !stato.errore) return elimina(s);
          cambiato(s, s.nelTesto);
        } else salvaSegni(pagina);
        if (errore && stato.testo) avvisa(errore);
      } });
  } catch (e) { stato.errore = e.message; schede(); }
}

// ── Margine ─────────────────────────────────────────────────

const chiave = s => (s.pagina ?? 0) * 1e8 + (posti.get(s.id)?.ini ?? s.ancora?.ini ?? 1e7);

let lista = [], posto = 0;   // le note nell'ordine del testo, e a che punto è quella aperta
const persa = s => !!s.ancora && posti.get(s.id) === null;

export function schede() {
  const P = app.preferenze, mostrati = app.segni.filter(s => !muto(s) || s.ripasso && persa(s)).sort((a, b) => chiave(a) - chiave(b));
  const sola = P.vista === 'una', colorati = mostrati.filter(minore).length, contano = mostrati.filter(s => !P.soloNote || !minore(s));
  // Un'evidenziazione aperta apposta, con un clic nel testo, si vede anche quando le altre sono nascoste.
  const elenco = mostrati.filter(s => contano.includes(s) || sola && s.id === attivo);
  lista = [...elenco.filter(s => !persa(s)), ...elenco.filter(persa)];
  $('#conta').textContent = contano.length || '';
  suScelte();
  if (!P.margine) return;
  // Eliminata quella aperta, si passa a quella che ne prende il posto.
  if (!lista.some(s => s.id === attivo)) attivo = (!sola ? null : attivo ? lista[Math.min(posto, lista.length - 1)] : vicina())?.id ?? null;
  const questa = sola ? segno(attivo) : null, C = $('#schede');
  posto = Math.max(0, lista.findIndex(s => s.id === attivo));

  // Chi sta scrivendo non deve perdere il cursore, e chi legge non deve perdere il punto.
  const campo = scrive() && document.activeElement, cursore = campo && { id: campo.closest('.scheda')?.dataset.id, a: campo.selectionStart, b: campo.selectionEnd };
  const cosa = questa?.id ?? P.vista, scorso = C.dataset.cosa === cosa ? C.scrollTop : 0;
  C.dataset.cosa = cosa;
  // Il tasto sta fuori dall'elenco: si trova anche dopo aver fatto scorrere le note.
  const filtro = $('#filtro'), [nome, quanti] = filtro.querySelectorAll('span, b');
  filtro.hidden = !colorati || sola && !!lista.length;
  filtro.firstElementChild.classList.toggle('nascoste', !!P.soloNote);
  nome.textContent = P.soloNote ? t('Mostra le evidenziazioni') : t('Nascondi le evidenziazioni');
  quanti.textContent = colorati;
  const vuoto = () => colorati ? el('div.spiega-vuoto', {}, t('In questa pagina ci sono solo evidenziazioni, senza note.')) : el('div.spiega-vuoto', {}, el('strong', {}, t('Qui restano le tue note')),
    t('Seleziona un pezzo di testo: puoi evidenziarlo, tradurlo, annotarlo o fartelo spiegare da Claude. Tutto rimane legato a quel punto, anche quando reimporti la pagina da Notion.'));
  if (!lista.length) C.replaceChildren(vuoto());
  else if (questa) C.replaceChildren(giro(), scheda(questa));
  else {
    const primaPersa = lista.findIndex(persa);
    C.replaceChildren(...lista.flatMap((s, i) => [i === primaPersa && el('p.divisore', {}, t('Il testo a cui si riferivano queste non c’è più nella pagina aggiornata:')), riassunto(s)]).filter(Boolean));
  }
  C.scrollTop = scorso;
  C.querySelectorAll('textarea').forEach(adatta);
  const nuovo = cursore && C.querySelector(`[data-id="${cursore.id}"] .nota`);
  if (nuovo) { nuovo.focus({ preventScroll: true }); nuovo.setSelectionRange(cursore.a, cursore.b); }

  for (const b of $('#viste').children) b.setAttribute('aria-pressed', String((b.dataset.comando === 'notaUna') === sola));
  // Il campo in fondo parla della nota aperta, oppure di tutta la pagina.
  const chiede = $('#chiedi textarea'), invito = !questa ? t('Chiedi a Claude su questa pagina') : questa.dialogo.length ? t('Chiedi ancora su questo punto') : t('Chiedi a Claude su questo punto');
  chiede.placeholder = invito;
  chiede.setAttribute('aria-label', invito);
  $('#chiedi [data-comando=notaPagina]').hidden = !!questa;
  contesto.segnala(questa, () => bloccoAttivo(questa));
}

// ── Le due viste: tutte le note, o solo quella di questo punto ──

/** Quanto è lontano dallo schermo il punto di una nota: 0 se si vede. */
function lontana(s) {
  const r = nodi(s.id)[0]?.getClientRects()[0] ?? (s.pagina && T.querySelector(`.foglio[data-n="${s.pagina}"]`)?.getBoundingClientRect());
  if (!r) return Infinity;
  const q = $('#lettore').getBoundingClientRect();
  return modo() === 'pagine' ? Math.max(0, q.left - r.right, r.left - q.right) : Math.max(0, q.top - r.bottom, r.top - q.bottom);
}
/** La nota di quello che si sta leggendo: la prima che si vede, altrimenti la più vicina. */
const vicina = () => lista.length ? lista.reduce((a, b) => lontana(b) < lontana(a) ? b : a) : null;

export function vista(quale) {
  app.preferenze.vista = quale;
  salvaPreferenze();
  if (quale === 'una') {
    const aperta = segno(attivo), v = vicina();
    if (v && (!aperta || lontana(aperta) > 0 && lontana(v) === 0)) attivo = v.id;
  }
  schede();
  if (quale === 'tutte') $('#schede').querySelector('.attiva')?.scrollIntoView({ block: 'nearest' });
}

/** Toglie dall'elenco le evidenziazioni senza stella, o ce le rimette. Nel testo restano. Quello che si stava guardando non si sposta. */
export function soloNote() {
  const P = app.preferenze, C = $('#schede'), cima = C.getBoundingClientRect().top;
  const prima = [...C.querySelectorAll('.scheda')].map(n => [n.dataset.id, n.getBoundingClientRect()]).find(([id, q]) => q.bottom > cima && !minore(segno(id)));
  P.soloNote = !P.soloNote;
  salvaPreferenze();
  schede();
  const n = prima && C.querySelector(`[data-id="${prima[0]}"]`);
  if (n) C.scrollTop += n.getBoundingClientRect().top - prima[1].top;
}

function apriSola(s) {
  attivo = s.id;
  app.preferenze.vista = 'una';
  salvaPreferenze();
  schede();
}

/** Porta al pezzo di testo di una nota. Dove il pannello copre il testo, si fa da parte. */
export function portami(s) {
  attivo = s.id;
  if (innerWidth <= 900) margine(false);
  accendi();
  lampeggia(s);
}
const vaiAlTesto = s => (s.ancora ? !persa(s) : s.pagina) && el('button.pillola.vai', { onclick: () => portami(s) }, icona('vai'), s.ancora ? t('Portami al testo') : inPagine(app.pagina) ? t('Portami alla pagina') : t('Portami alla slide'));

/** Dal campo in fondo al pannello. Falso se la domanda non può partire adesso. */
export function chiedi(testo) {
  const s = app.preferenze.vista === 'una' && segno(attivo);
  if (s && inCorso.has(s.id) && !inCorso.get(s.id).errore) { avvisa(t('Claude sta ancora rispondendo. Aspetta, oppure premi Ferma.')); return false; }
  const su = s || nuovo(app.pagina.tipo === 'pdf' ? { pagina: slide.inVista() } : {});
  if (!s) contesto.passa(su);
  chiediSu(su, testo);
  return true;
}

/** Mentre Claude scrive la domanda resta in alto, così si legge dall'inizio. Se si scorre a mano non si tocca più. */
let tenuto = null;
function segui() {
  const C = $('#schede'), viva = C.querySelector('.risposta.viva');
  if (!viva || tenuto !== null && Math.abs(C.scrollTop - tenuto) > 4) return;
  const da = viva.previousElementSibling?.matches('.domanda') ? viva.previousElementSibling : viva;
  C.scrollTop += da.getBoundingClientRect().top - C.getBoundingClientRect().top - 10;
  tenuto = C.scrollTop;
}

function giro() {
  const passa = (verso, ic, nome) => el('button.icona', { title: nome, 'aria-label': nome, disabled: !lista[posto + verso], onclick: () => apriSola(lista[posto + verso]) }, icona(ic));
  return el('div.giro', {}, t('{0} di {1}', posto + 1, lista.length), el('span.spinta', {}, passa(-1, 'indietro', t('Nota precedente')), passa(1, 'avanti', t('Nota seguente'))));
}

// I browser meno recenti non allungano da soli un campo mentre ci si scrive.
const DA_SOLI = CSS.supports('field-sizing', 'content');
function adatta(campo) {
  if (DA_SOLI) return;
  campo.style.height = 'auto';
  campo.style.height = `${campo.scrollHeight}px`;
}
document.addEventListener('input', e => { if (e.target.matches('textarea')) adatta(e.target); });

// ── Le note prese su un altro schermo ───────────────────────

let daRifare = false;
const scrive = () => !!document.activeElement?.closest('#schede') && document.activeElement.matches('textarea');
$('#schede').addEventListener('focusout', () => setTimeout(() => { if (daRifare && !scrive()) { daRifare = false; schede(); } }, 200));

/** Arrivano le note di una pagina, cambiate altrove. Quelle toccate qui e non ancora salvate restano come sono. */
export function aggiornati({ id, segni: nuovi }) {
  const p = app.pagina;
  if (p?.id !== id) return;
  const arrivati = new Map(nuovi.map(n => [n.id, n]));
  const intatto = s => p.salvati.get(s.id) === impronta(s) && !inCorso.has(s.id);
  let impagina = false, tocco = false;
  for (const s of [...app.segni]) {
    if (arrivati.has(s.id) || !p.salvati.has(s.id) || !intatto(s)) continue;
    app.segni.splice(app.segni.indexOf(s), 1);
    p.salvati.delete(s.id);
    cancella(s.id);
    tocco = true;
    impagina ||= s.nelTesto || !!s.formula;
  }
  for (const n of nuovi) {
    let s = segno(n.id);
    if (!s) {
      if (p.salvati.has(n.id)) continue;   // tolto qui, sta per essere salvato
      app.segni.push(s = n);
    } else {
      if (!intatto(s) || impronta(n) === impronta(s)) continue;
      impagina ||= s.nelTesto || !!s.formula;
      for (const k of Object.keys(s)) if (!(k in n)) delete s[k];
      Object.assign(s, n);
    }
    p.salvati.set(s.id, impronta(s));
    disegna(s);
    tocco = true;
    impagina ||= s.nelTesto || !!s.formula;
  }
  if (!tocco) return;
  scrive() ? daRifare = true : schede();
  impagina ? disponi() : disegnaPunti();
}

/** Il pezzo di testo a cui si riferisce. */
function citazione(s) {
  if (!s.ancora) return s.pagina ? el('div.cita', {}, foglio(s.pagina)) : el('div.cita', {}, t('Su tutta la pagina'));
  const figura = s.ancora.testo === '\uFFFC' && nodi(s.id)[0];
  return el('div', { class: `cita c-${s.colore}` },
    figura?.matches?.('img') ? el('img', { src: figura.src }) : figura?.dataset?.tex ? el('span', { html: formula(figura.dataset.tex, false) }) : figura ? figura.cloneNode(true)
      : el('span', {}, el('i', {}, (s.pagina ? `${foglio(s.pagina)}: ` : '') + s.ancora.testo.replaceAll('\uFFFC', '…'))));
}

const tastoStella = s => soloColore(s) && el('button.icona.stella', { title: s.importante ? t('Importante: resta in elenco anche quando nascondi le altre') : t('Segna come importante'), 'aria-label': t('Importante'), 'aria-pressed': String(!!s.importante), onclick: () => stella(s) }, icona('stella'));

/** Nella vista con tutte le note: di che punto si parla, come comincia, e dove andare. */
function riassunto(s) {
  const prima = s.dialogo.find(d => d.ruolo === 'claude'), detto = prima && (spezza(prima.testo).find(p => !p.tipo)?.testo ?? testoDi(prima)), vivo = inCorso.get(s.id);
  const inizio = (testo, ic) => el('div.anteprima', {}, icona(ic), el('div', {}, rendi(testo)[0] ?? ''));
  return el('div', { class: ['scheda', attivo === s.id && 'attiva', s.dialogo.length && 'con-claude'].filter(Boolean).join(' '), 'data-id': s.id },
    el('div.tocca', { onclick: () => { if (getSelection().isCollapsed) apriSola(s); } },
      citazione(s), s.nota?.trim() && inizio(s.nota, 'nota'), detto && inizio(detto, 'claude'),
      vivo && (vivo.errore ? el('p.guasto', {}, vivo.errore) : el('p.attesa', {}, icona('claude'), t('Claude sta scrivendo')))),
    el('div.azioni', {}, vaiAlTesto(s), el('button.pillola', { onclick: () => apriSola(s) }, t('Apri')),
      el('span.spinta', {}, tastoStella(s), el('button.icona', { title: t('Elimina'), 'aria-label': t('Elimina'), onclick: () => elimina(s) }, icona('cestino')))));
}

/** Se ha appena disegnato, al posto di «Un disegno» ci sono gli altri modi di disegnare la stessa cosa. */
const seguiti = s => haDisegni(s.dialogo.at(-1)?.testo ?? '') ? SEGUITI.flatMap(x => x[0] === DISEGNO ? STILI.filter(([v]) => v !== (app.preferenze.disegno ?? 'schema')).map(([v, nome]) => [nome, t('Rifai il disegno nello stile «{0}».', nome)]) : [x]) : SEGUITI;

/** Una nota sola, per intero. Le domande si scrivono nel campo in fondo. */
function scheda(s) {
  const vivo = inCorso.get(s.id), parla = s.dialogo.length > 0;
  const dialogo = s.dialogo.flatMap((d, i) => d.ruolo === 'claude' ? risposta(s, i)
    : i === 0 && eSpiega(d.testo) ? [] : [el('p.domanda', {}, d.testo)]);

  const azioni = el('div.azioni');
  if (vivo && !vivo.errore) azioni.append(el('button.pillola', { onclick: () => vivo.ferma() }, icona('ferma'), t('Ferma')));
  else {
    if (app.haClaude) {
      if (vivo?.errore) azioni.append(el('button.pillola', { onclick: () => { const d = s.dialogo.at(-1).testo; inCorso.delete(s.id); chiediSu(s, d); } }, t('Riprova')));
      else if (parla) for (const [nome, d] of seguiti(s)) azioni.append(el('button.pillola', { onclick: () => chiediSu(s, d) }, nome));
      else azioni.append(el('button.pillola', { onclick: () => chiediSu(s) }, icona('claude'), t('Spiega')));
    }
    if (s.nota === null) azioni.append(el('button.pillola', { onclick: () => { s.nota = ''; mostra(s, true); } }, icona('nota'), t('Nota')));
    const fine = el('span.spinta');
    if (s.ancora && (s.nota || parla) && app.pagina.tipo !== 'pdf') fine.append(el('button.icona', { title: s.nelTesto ? t('Togli dal testo') : t('Mostra la spiegazione nel testo'), 'aria-pressed': s.nelTesto,
      onclick: () => { s.nelTesto = !s.nelTesto; cambiato(s, true); const n = nodi(s.id)[0]; if (n) vaiA(n); } }, icona('cita')));
    if ((s.nota || parla) && app.pagina.tipo !== 'pdf') fine.append(el('button.icona', { title: t('Correggi, poi metti negli appunti'), 'aria-label': t('Correggi, poi metti negli appunti'),
      onclick: () => modifica({ blocco: nodi(s.id)[0] && bloccoDi([...nodi(s.id)].at(-1)), sotto: true, testo: (d => d ? testoDi(d) : s.nota)(s.dialogo.findLast(d => d.ruolo === 'claude')), misura: contesto.scelta(s) }) }, icona('modifica')));
    if (s.nota || parla) fine.append(el('button.icona', { title: t('Copia'), onclick: () => { chiama('copia', { testo: inMarkdown(s) }); avvisa(t('Copiato')); } }, icona('copia')));
    if (soloColore(s)) fine.append(tastoStella(s));
    fine.append(el('button.icona', { title: t('Elimina'), onclick: () => elimina(s) }, icona('cestino')));
    azioni.append(fine);
  }

  return el('div', { class: ['scheda sola', parla && 'con-claude'].filter(Boolean).join(' '), 'data-id': s.id },
    citazione(s), persa(s) && el('p.divisore', {}, t('Questo testo non c’è più nella pagina aggiornata.')), vaiAlTesto(s),
    s.nota !== null && campoNota(s), ...dialogo,
    vivo && !vivo.errore && [el('div.risposta.viva', {}, ...viva(vivo.testo)), el('p.attesa', {}, icona('claude'), t('Claude sta scrivendo'))],
    vivo?.errore && el('p.guasto', {}, vivo.errore),
    azioni);
}

export const invio = e => { if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) { e.preventDefault(); e.target.form.requestSubmit(); } };

function campoNota(s) {
  const campo = el('textarea.nota', { rows: 1, placeholder: t('Scrivi la tua nota'), 'aria-label': t('Nota') });
  campo.value = s.nota;
  campo.addEventListener('input', () => { s.nota = campo.value; salvaSegni(); });
  campo.addEventListener('blur', () => setTimeout(() => {
    // Il campo può essere stato rifatto mentre ci si scriveva: conta la nota, non il campo.
    if (document.activeElement?.matches('.nota') && document.activeElement.closest('.scheda')?.dataset.id === s.id) return;
    if (!app.segni.includes(s) || s.nota === null) return;
    if (!s.nota.trim()) {
      s.nota = null;
      if (inutile(s)) return elimina(s);
    }
    cambiato(s, s.nelTesto);
  }, 120));
  return campo;
}

function accendi() {
  for (const n of $('#schede').children) n.classList.toggle('attiva', n.dataset.id === attivo);
}

function lampeggia(s) {
  const n = [...nodi(s.id)];
  if (!n.length && s.pagina) n.push(T.querySelector(`.foglio[data-n="${s.pagina}"]`));   // slide non ancora disegnata
  if (!n[0]) return;
  vaiA(n[0]);
  n.forEach(x => { x.classList.remove('lampo'); void x.offsetWidth; x.classList.add('lampo'); });
}

// ── Portare fuori ───────────────────────────────────────────

function inMarkdown(s) {
  const p = posti.get(s.id);
  return notaInMarkdown(s, p && app.pagina.tipo !== 'pdf' ? leggibile(T, p.ini, p.fine) : undefined);
}

export function copiaTutto() {
  if (!app.segni.some(s => !muto(s))) return avvisa(t('In questa pagina non ci sono ancora note'));
  const testo = `# ${app.pagina.titolo.trim()}: ${t('note')}\n\n` + app.segni.filter(s => !muto(s)).sort((a, b) => chiave(a) - chiave(b)).map(inMarkdown).filter(Boolean).join('\n\n---\n\n');
  chiama('copia', { testo });
  avvisa(t('Note e spiegazioni copiate: puoi incollarle in Notion'));
}
