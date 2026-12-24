// Le cartelle: la loro pagina, con quello che contengono, e il menu di ogni voce nella barra laterale.
import { $, el, icona, chiama, avvisa, sulTablet } from './ponte.js';
import { t, lingua } from './lingua.js';
import { app, trova, figli, cime, percorso, CASA } from './stato.js';
import { chiedi, chiudi as chiudiDomanda } from './scrivi.js';
import * as posizione from './posizione.js';
import * as ripasso from './ripasso.js';
import * as paper from './paper.js';
import * as confronto from './confronto.js';

const C = $('#cartella'), M = $('#menu-voce');
let scheda = 'elenco', cerco = false;
const lasciata = new Map();     // id della cartella → la scheda aperta e il punto in cui si era: tornando si ritrovano
let suIndice = () => {}, suApri = () => {}, suTogli = () => {};
/** `indice(nuovo)` quando l'elenco cambia, `apri(id)`, `togli(pagina)`. */
export const collega = (indice, apri, togli) => { suIndice = indice; suApri = apri; suTogli = togli; };

const cartelle = () => app.indice.filter(p => p.tipo === 'cartella');
/** Le sottopagine di Notion stanno dentro la loro: si spostano con lei. */
const siSposta = p => p.tipo === 'cartella' || !trova(p.genitore) || trova(p.genitore).tipo === 'cartella';

async function fai(azione, dati) {
  try { const r = await chiama(azione, dati); suIndice(r?.indice ?? r); return r; } catch (e) { avvisa(e.message); return null; }
}
export const sposta = (id, dove) => fai('sposta', { pagine: [id], cartella: dove });

const inOrdine = quali => quali.sort((a, b) => percorso(a).localeCompare(percorso(b), lingua));

/** Una cartella nuova: dove metterla e, se sta in Home, che cosa metterci subito. */
export function nuova() {
  let madre = app.cartella ?? null;
  const altre = inOrdine(cartelle()), libere = cime().filter(p => p.tipo !== 'cartella'), scelte = new Set();
  const cose = libere.length > 0 && el('fieldset.da-mettere', { hidden: !!madre }, el('legend', {}, t('Che cosa ci metti?')),
    libere.map(p => el('label', {}, el('input', { type: 'checkbox', onchange: e => { e.target.checked ? scelte.add(p.id) : scelte.delete(p.id); } }), icona(p.tipo === 'pdf' ? 'pdf' : 'pagina'), el('span', {}, p.titolo.trim()))));
  const dove = altre.length > 0 && el('select', { onchange: e => { madre = e.target.value || null; if (cose) cose.hidden = !!madre; } },
    el('option', { value: '' }, t('Home, fuori dalle cartelle')), altre.map(c => el('option', { value: c.id }, percorso(c))));
  if (dove) dove.value = madre ?? '';
  chiedi(t('Nuova cartella'), '', t('Crea'), async nome => {
    const r = await fai('nuovaCartella', { nome, genitore: madre, dentro: madre ? [] : [...scelte] });
    if (!r) return false;
    chiudiDomanda();
    suApri(r.id);
    return false;
  }, el('div', {}, dove && el('label.dove', {}, t('Dove'), el('span.menu', {}, dove, icona('avanti'))), cose));
}

const rinomina = p => chiedi(p.tipo === 'cartella' ? t('Nome della cartella') : t('Titolo'), p.titolo.trim(), t('Salva'), nome => fai('rinomina', { id: p.id, nome }).then(r => !!r));

// ── Il menu di una voce ─────────────────────────────────────

export const chiudiMenu = () => { M.hidden = true; };
document.addEventListener('mousedown', e => { if (!e.target.closest('#menu-voce, .altro')) chiudiMenu(); });
export function menu(p, bottone) {
  if (!M.hidden && M.dataset.di === p.id) return chiudiMenu();
  M.dataset.di = p.id;
  const voce = (ic, nome, poi) => el('button', { onclick: () => { chiudiMenu(); poi(); } }, icona(ic), el('span', {}, nome));
  const principale = () => mostra([
    siSposta(p) && el('button', { onclick: dove }, icona('cartella'), el('span', {}, t('Sposta in')), icona('avanti')),
    p.tipo !== 'nota' && voce('modifica', t('Cambia nome'), () => rinomina(p)),
    app.fonti[p.id] && voce('copia', t('Copia la citazione'), () => paper.copiaCitazione(p)),
    app.fonti[p.id] && p.tipo === 'nota' && !sulTablet && voce('piu', t('Aggiungi il PDF…'), () => chiama('allegaPDF', { id: p.id })),
    !sulTablet && voce('cestino', p.tipo === 'cartella' ? t('Togli la cartella') : t('Togli dalla libreria'), () => suTogli(p)),
  ]);
  const dove = () => {
    // Una cartella non può andare dentro sé stessa.
    const sotto = x => { for (let c = x, i = 0; c && i < 50; c = trova(c.genitore), i++) if (c.id === p.id) return true; return false; };
    mostra([el('p', {}, t('Sposta in')), ...inOrdine(cartelle().filter(c => !sotto(c) && c.id !== p.genitore)).map(c => voce('cartella', percorso(c), () => sposta(p.id, c.id))),
      trova(p.genitore) && voce('casa', t('Home, fuori dalle cartelle'), () => sposta(p.id, null)), voce('piu', t('Nuova cartella…'), () => nuovaCon(p))]);
  };
  const mostra = voci => {
    M.replaceChildren(...voci.filter(Boolean));
    M.hidden = false;
    const q = bottone.getBoundingClientRect();
    M.style.left = `${Math.max(8, Math.min(innerWidth - M.offsetWidth - 8, q.left))}px`;
    M.style.top = `${Math.max(8, Math.min(innerHeight - M.offsetHeight - 8, q.bottom + 4))}px`;
  };
  principale();
}
const nuovaCon = p => chiedi(t('Nuova cartella'), '', t('Crea'), nome => fai('nuovaCartella', { nome, genitore: null, dentro: [p.id] }).then(r => !!r), t('Ci va dentro «{0}».', p.titolo.trim()));

/** Trascinare le voci della barra dentro le cartelle. */
export function trascinabile(riga, p) {
  if (sulTablet) return riga;
  if (siSposta(p)) {
    riga.draggable = true;
    riga.addEventListener('dragstart', e => { e.dataTransfer.setData('text/x-leggio', p.id); e.dataTransfer.effectAllowed = 'move'; chiudiMenu(); });
  }
  if (p.tipo === 'cartella') lasciaQui(riga, p.id);
  return riga;
}
function lasciaQui(nodo, cartella) {
  const mio = e => e.dataTransfer.types.includes('text/x-leggio');
  nodo.addEventListener('dragover', e => { if (!mio(e)) return; e.preventDefault(); e.stopPropagation(); nodo.classList.add('sopra'); });
  nodo.addEventListener('dragleave', () => nodo.classList.remove('sopra'));
  nodo.addEventListener('drop', e => {
    nodo.classList.remove('sopra');
    if (!mio(e)) return;
    e.preventDefault();
    e.stopPropagation();
    const p = trova(e.dataTransfer.getData('text/x-leggio'));
    if (p && p.id !== cartella && (p.genitore ?? null) !== cartella) sposta(p.id, cartella);
  });
}
lasciaQui($('#scaffale'), null);

// ── La pagina della cartella ────────────────────────────────

/** Apre una cartella, o la Home con `CASA`. */
export async function mostra(id) {
  ricorda();
  const prima = lasciata.get(id), casa = id === CASA;
  scheda = prima?.scheda ?? 'elenco';
  if (casa && app.cartella) chiama('fuoriCartella').catch(() => {});
  app.cartella = casa ? null : id;
  app.casa = casa;
  C.hidden = false;
  C.replaceChildren();
  if (!casa) {
    try { await confronto.carica(id); } catch (e) { avvisa(e.message); }
    if (app.cartella !== id) return;
  }
  disegna();
  C.querySelector('.scorre, .elenco-cartella')?.scrollTo(prima?.x ?? 0, prima?.y ?? 0);
}
function ricorda() {
  const q = !C.hidden && C.querySelector('.scorre, .elenco-cartella');
  if (q) lasciata.set(app.cartella ?? CASA, { scheda, x: q.scrollLeft, y: q.scrollTop });
}
export function nascondi() {
  if (C.hidden) return;
  ricorda();
  if (app.cartella) chiama('fuoriCartella').catch(() => {});
  app.cartella = null;
  app.casa = false;
  C.hidden = true;
}
/** Torna alla tabella dopo aver guardato un punto del PDF. */
export const mostraScheda = (id, quale) => { if (lasciata.get(id)?.scheda !== quale) lasciata.set(id, { scheda: quale }); return suApri(id); };

/** Le pagine, i PDF e le cartelle qui dentro, comprese quelle nelle sottocartelle. */
const conta = id => figli(id).reduce((n, p) => n + (p.tipo === 'cartella' ? conta(p.id) : 1), 0);

function voce(p) {
  const f = app.fonti[p.id], n = p.tipo === 'cartella' ? conta(p.id) : 0;
  return el('div.riga-voce', {},
    el('button.apre', { 'data-pagina': p.id }, icona(p.tipo === 'cartella' ? 'cartella' : p.tipo === 'pdf' ? 'pdf' : 'pagina'),
      el('span.testi', {}, el('b', {}, p.titolo.trim()), el('small', {}, f ? paper.dati(f) : p.tipo === 'cartella' ? n === 1 ? t('una voce') : t('{0} voci', n) : p.tipo === 'pdf' ? 'PDF' : figli(p.id).length ? t('{0} sottopagine', figli(p.id).length) : t('Appunti')))),
    ripasso.segno(p.id), posizione.letto(p.id),
    f && p.tipo === 'nota' && el('span.manca-pdf', {}, el('span', {}, t('manca il PDF')), f.url && el('button.pillola', { onclick: () => chiama('apriLink', { url: f.url }) }, t('Apri il sito')), !sulTablet && el('button.pillola', { onclick: () => chiama('allegaPDF', { id: p.id }) }, t('Aggiungi il PDF…'))),
    f && el('button.icona', { title: t('Copia la citazione (BibTeX)'), 'aria-label': t('Copia la citazione (BibTeX)'), onclick: () => paper.copiaCitazione(p) }, icona('cita')),
    el('button.icona.altro', { title: t('Altro'), 'aria-label': t('Altro'), onclick: e => menu(p, e.currentTarget) }, icona('altro')));
}

/** Cerca autori, anno e DOI dei PDF importati a mano. */
async function trovaDati(quali) {
  if (cerco) return;
  cerco = true;
  let trovati = 0, errore = '';
  disegna();
  for (const p of quali) {
    try { const r = await chiama('trovaDati', { id: p.id }); if (r) { trovati++; app.fonti = r.fonti; suIndice(r.indice); } } catch (e) { errore = e.message; }
  }
  cerco = false;
  if (app.cartella) disegna();
  avvisa(trovati === quali.length ? t('Dati trovati.') : [trovati ? t('Dati trovati per {0} su {1}.', trovati, quali.length) : t('Non li ho riconosciuti: nei cataloghi non c’è un titolo uguale.'), errore].filter(Boolean).join(' '));
}

async function bibliografia(id) {
  const r = await chiama('esporta', { nome: trova(id).titolo.trim(), est: 'bib', file: [{ nome: 'bibliografia.bib', testo: `${paper.bibtex(confronto.paperDi(id))}\n` }] }).catch(e => avvisa(e.message));
  if (r) avvisa(t('Salvato: {0}', r.nome), { nome: t('Mostra nel Finder'), fai: () => chiama('mostraFile', { percorso: r.percorso }) });
}

const comando = (nome, testo, primo) => el(primo ? 'button.primario' : 'button.pillola', { 'data-comando': nome }, primo && icona('piu'), testo);

/** La Home: le ultime pagine lasciate a metà, poi tutto quello che non sta in una cartella. */
function casa() {
  const recenti = posizione.ultime().filter(posizione.aMeta).slice(0, 3).map(trova);
  const riprendi = p => el('div.riga-voce', {}, el('button.apre', { 'data-pagina': p.id }, icona(p.tipo === 'pdf' ? 'pdf' : 'pagina'),
    el('span.testi', {}, el('b', {}, p.titolo.trim()), el('small', {}, [trova(p.genitore) && percorso(trova(p.genitore)), app.letture[p.id].qui?.sezione].filter(x => x && x !== p.titolo.trim()).join(' · ')))), ripasso.segno(p.id), posizione.letto(p.id));
  const su = C.querySelector('.elenco-cartella')?.scrollTop ?? 0;
  C.replaceChildren(el('header', {}, el('div.titolo-cartella', {}, el('h1', {}, t('Home'))),
    el('div.azioni', {}, comando('nuovaCartella', t('Nuova cartella'), true), comando('aggiungiPaper', t('Aggiungi un paper')), !sulTablet && comando('importa', t('Importa file')), comando('nuovaPagina', t('Nuova pagina')))),
  el('div.corpo-cartella', {}, el('div.elenco-cartella', {}, recenti.length > 0 && el('h2', {}, t('Continua a leggere')), recenti.map(riprendi), recenti.length > 0 && el('h2', {}, t('Tutta la libreria')), cime().map(voce))));
  C.querySelector('.elenco-cartella').scrollTop = su;
}

export function disegna() {
  if (C.hidden) return;
  if (app.casa) return casa();
  const c = trova(app.cartella);
  if (!c) return;
  const dentro = figli(c.id), suoi = confronto.paperDi(c.id), senzaDati = suoi.filter(p => p.tipo === 'pdf' && !app.fonti[p.id]);
  if (!suoi.length) scheda = 'elenco';
  const corpo = C.querySelector('.corpo-cartella')?.dataset.di === `${c.id}-${scheda}` ? C.querySelector('.corpo-cartella') : el('div.corpo-cartella', { 'data-di': `${c.id}-${scheda}` });
  const sopra = [];
  for (let m = trova(c.genitore), i = 0; m && i < 50; m = trova(m.genitore), i++) sopra.unshift(m);
  const testata = el('header', {},
    el('div.titolo-cartella', {}, el('nav.sopra-di-lei', { 'aria-label': t('Dove si trova') }, el('button.lega', { 'data-comando': 'casa' }, t('Home')), sopra.flatMap(m => ['›', el('button.lega', { 'data-pagina': m.id }, m.titolo.trim())])), el('h1', {}, el('button', { title: t('Cambia nome'), onclick: () => rinomina(c) }, c.titolo.trim()))),
    el('div.azioni', {}, comando('aggiungiPaper', t('Aggiungi un paper'), true), !sulTablet && comando('importa', t('Importa file')), comando('nuovaPagina', t('Nuova pagina')), comando('nuovaCartella', t('Nuova cartella'))),
    suoi.length > 0 && el('div.scelta', { role: 'group', 'aria-label': t('Che cosa mostrare') }, [['elenco', t('Elenco')], ['confronto', t('Confronto')], ['sintesi', t('Sintesi')]].map(([v, n]) => el('button', { 'aria-pressed': String(v === scheda), onclick: () => { scheda = v; disegna(); } }, n))));
  if (corpo.parentNode === C) C.firstElementChild.replaceWith(testata); else C.replaceChildren(testata, corpo);
  if (scheda === 'confronto') return confronto.disegnaTabella(corpo);
  if (scheda === 'sintesi') return confronto.disegnaSintesi(corpo);
  corpo.replaceChildren(dentro.length ? el('div.elenco-cartella', {}, ...dentro.map(voce)) : el('div.invito-tabella', {}, el('h2', {}, t('Questa cartella è ancora vuota')),
    el('p', {}, sulTablet ? t('Aggiungi un paper, oppure sposta qui una pagina dal menu ··· della barra laterale.') : t('Aggiungi un paper, trascina qui dei PDF, oppure sposta una pagina dalla barra laterale.')))
  , suoi.length > 0 ? el('div.sotto-tabella', {},
    senzaDati.length > 0 && el('button.pillola', { disabled: cerco, title: t('Cerca nei cataloghi autori, anno e DOI. Si mandano solo il titolo o il DOI.'), onclick: () => trovaDati(senzaDati) }, icona('cerca'), cerco ? t('Cerco…') : t('Trova autori e anno ({0})', senzaDati.length)),
    !sulTablet && suoi.some(p => app.fonti[p.id]) && el('button.pillola', { title: t('Per LaTeX, Zotero e Mendeley'), onclick: () => bibliografia(c.id) }, icona('esporta'), t('Bibliografia .bib'))) : '');
}
