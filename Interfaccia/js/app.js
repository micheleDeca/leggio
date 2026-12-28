import { $, el, icona, chiama, quando, ricevi, avvisa, sulTablet } from './ponte.js';
import { t, lingua } from './lingua.js';
import { app, trova, figli, corsoDi, cartellaDi, cime, salvaPreferenze, salvaTutto, fotografa, mandaSospesi, CASA } from './stato.js';
import { impagina } from './testo.js';
import * as lettore from './lettore.js';
import * as segni from './segni.js';
import * as bolla from './bolla.js';
import * as slide from './slide.js';
import * as cerca from './cerca.js';
import * as lente from './lente.js';
import * as collega from './collega.js';
import * as posizione from './posizione.js';
import * as impostazioni from './impostazioni.js';
import * as scrivi from './scrivi.js';
import * as esporta from './esporta.js';
import * as ripasso from './ripasso.js';
import * as mappa from './mappa.js';
import * as cartelle from './cartelle.js';
import * as paper from './paper.js';
import * as confronto from './confronto.js';
import * as tempo from './tempo.js';
import * as margine from './margine.js';
import * as scegli from './scegli.js';
import * as metti from './metti.js';
import * as contesto from './contesto.js';
import { quandoManca, pronto } from './claude.js';
import { colDito } from './tocco.js';

const T = $('#testo'), P = app.preferenze;
window.Leggio = { ricevi, salvaTutto, app, apri, lettore, segni, bolla, slide, cerca, lente, collega, posizione, impostazioni, scrivi, esporta, ripasso, mappa, cartelle, paper, confronto, margine, scegli, metti, contesto };
const stretto = matchMedia('(max-width: 900px)');
addEventListener('error', e => chiama('errore', { testo: `${e.message} ${e.filename}:${e.lineno}` }).catch(() => {}));
addEventListener('unhandledrejection', e => chiama('errore', { testo: String(e.reason?.stack ?? e.reason) }).catch(() => {}));

// ── Aprire una pagina ───────────────────────────────────────

const passate = [];   // le pagine aperte prima di questa, per il tasto Indietro di Android

/** I pannelli che coprono tutto: ce n'è aperto uno alla volta. */
const pannelli = [[cerca.aperta, cerca.chiudi], [collega.aperto, collega.chiudi], [impostazioni.aperte, impostazioni.chiudi], [esporta.aperto, esporta.chiudi], [ripasso.aperto, ripasso.chiudi], [mappa.aperto, mappa.chiudi], [paper.aperto, paper.chiudi], [scrivi.aperto, scrivi.lascia], [lente.aperta, lente.chiudi]];

let aperture = 0;
export async function apri(id, indietro, avvio) {
  const casa = id === CASA && app.indice.length > 0, meta = trova(id);
  if (!meta && !casa) return vuoto();
  const prima = app.pagina?.id ?? app.cartella ?? (app.casa ? CASA : null);
  if (!indietro && prima && prima !== id) passate.push(prima);
  const questa = ++aperture;
  bolla.chiudi();
  await salvaTutto();
  slide.chiudi();
  if (casa || meta.tipo === 'cartella') return questa === aperture && apriCartella(id);
  let letta;
  try { letta = await chiama('pagina', { id }); } catch (e) { return avvisa(t('Non riesco ad aprire «{0}»: {1}', meta.titolo.trim(), e.message)); }
  if (questa !== aperture) return;   // nel frattempo se n'è aperta un'altra, o è arrivata una versione più nuova
  const pagina = { ...meta, ...letta }, da = posizione.daDove(id, avvio);
  lettore.sospendi();
  const cambiata = app.pagina?.id !== id;
  cartelle.nascondi();
  app.pagina = pagina;
  aspetto();
  app.segni = pagina.segni;
  fotografa(pagina);
  metti.spegni();
  contesto.chiudi();
  if (cambiata) { ripasso.chiudi(); mappa.chiudi(); scegli.spegni(); }
  ripasso.segnala();
  mappa.segnala();
  P.ultima = id;
  if (stretto.matches && P.barra) P.barra = false;
  aspetto();
  $('#t-pagina').textContent = meta.titolo.trim();
  $('#t-sezione').textContent = '';
  T.replaceChildren();
  try {
    if (meta.tipo === 'pdf') await slide.apri(pagina);
    else {
      impagina(T, pagina, trova);
      T.prepend(el('h1', { 'data-b': -1, 'data-sez': 0 }, meta.titolo.trim()));
      if (pagina.mancanti.length) T.firstElementChild.after(richiamo(pagina.mancanti.length));
      // Le figure cambiano l'altezza del testo: si impagina quando ci sono.
      await Promise.race([Promise.all([...T.querySelectorAll('img')].map(i => i.decode().catch(() => {}))), new Promise(r => setTimeout(r, 2500))]);
    }
  } catch (e) {
    T.replaceChildren(el('p', { 'data-b': 0 }, t('Non riesco ad aprire questa pagina. {0}', e.message)));
  }
  if (app.pagina !== pagina) return;
  if (meta.tipo !== 'pdf' && !T.querySelector(':scope > [data-da]')) T.append(paginaVuota());
  segni.mostraTutti();
  lettore.disponi({ da });
  posizione.aperta();
  segni.schede();   // adesso si sa quale nota è vicina a quello che si legge
  barra();
  salvaPreferenze();
}

const paginaVuota = () => el('div.pagina-vuota', { 'data-b': 0, 'data-sez': 0 }, el('p', {}, t('Questa pagina è ancora vuota.')), el('button.primario', { 'data-comando': 'paginaVuota' }, app.haClaude ? t('Scrivi, o chiedi a Claude') : t('Scrivi qui')));

const richiamo = n => el('div.richiamo', { 'data-b': -1, 'data-sez': 0 },
  el('strong', {}, n === 1 ? t('Una sottopagina è rimasta su Notion') : t('{0} sottopagine sono rimaste su Notion', n)),
  n === 1 ? t('Non era nell’export. Per averla qui:') : t('Non erano nell’export. Per averle qui:'),
  el('ol', {}, el('li', {}, t('su Notion apri la pagina, poi ··· e Esporta')), el('li', {}, t('come formato scegli Markdown & CSV')),
    el('li', {}, t('attiva «Includi sottopagine» (Include subpages)')), el('li', {}, t('trascina qui lo zip'))),
  t('Note ed evidenziazioni restano al loro posto.'));

/** Al posto di una pagina si vede quello che c'è in una cartella, o la Home. */
async function apriCartella(id) {
  lettore.sospendi();
  app.pagina = null;
  app.segni = [];
  ripasso.chiudi();
  mappa.chiudi();
  scegli.spegni();
  metti.spegni();
  if (stretto.matches && P.barra) P.barra = false;
  P.ultima = id;
  T.replaceChildren();
  $('#t-pagina').textContent = id === CASA ? t('Home') : trova(id).titolo.trim();
  $('#t-sezione').textContent = '';
  $('#avviso').hidden = true;   // parlava della pagina di prima
  const aperta = cartelle.mostra(id);
  aspetto();
  lettore.disponi({ da: null });
  segni.schede();
  ripasso.segnala();
  mappa.segnala();
  barra();
  await aperta;
}

function vuoto() {
  cartelle.nascondi();
  scegli.spegni();
  metti.spegni();
  aspetto();
  app.pagina = null;
  app.segni = [];
  $('#t-pagina').textContent = $('#t-sezione').textContent = '';
  T.replaceChildren(el('div.benvenuto', {}, el('h1', {}, t('Porta qui i tuoi appunti')),
    el('p', {}, t('Trascina qui un export di Notion, oppure PDF, Word, PowerPoint, EPUB, Markdown, pagine web, quaderni Jupyter.')),
    el('ol', {}, el('li', {}, t('Su Notion apri la pagina del corso, poi ··· e Esporta')), el('li', {}, t('Formato Markdown & CSV, con «Includi sottopagine» attivo')), el('li', {}, t('Trascina lo zip in questa finestra'))),
    sulTablet ? el('p', {}, t('Si fa dal Mac: appena importi qualcosa, compare anche qui.')) : el('div.azioni', {}, el('button.primario', { 'data-comando': 'importa' }, t('Scegli i file')), el('button.pillola', { 'data-comando': 'esempio' }, t('Prova con una pagina di esempio')), el('button.pillola', { 'data-comando': 'nuovaPagina' }, t('Scrivi una pagina nuova')))));
  lettore.disponi({ da: null });
  segni.schede();
  ripasso.segnala();
  mappa.segnala();
  barra();
}

// ── Barra laterale ──────────────────────────────────────────

function barra() {
  const righe = [];
  const visita = (p, livello) => {
    const sotto = figli(p.id), chiuso = P.chiusi.includes(p.id);
    const raccolta = p.tipo === 'cartella', inCima = !livello || trova(p.genitore)?.tipo === 'cartella';
    const riga = el(`button.voce${raccolta ? '.cartella' : inCima && sotto.length ? '.corso' : ''}`, { 'data-pagina': p.id, 'aria-current': String((app.pagina?.id ?? app.cartella) === p.id), title: p.titolo.trim(), style: `padding-left:${8 + livello * 14}px` },
      icona(raccolta ? 'cartella' : p.tipo === 'pdf' ? 'pdf' : 'pagina'), el('span.nome', {}, p.titolo.trim()), ripasso.segno(p.id), posizione.letto(p.id),
      sotto.length > 0 && el('span.togli', { title: chiuso ? t('Mostra le pagine') : t('Nascondi le pagine'), style: chiuso ? 'opacity:1' : '', onclick: e => {
        e.stopPropagation();
        P.chiusi = chiuso ? P.chiusi.filter(x => x !== p.id) : [...P.chiusi, p.id];
        salvaPreferenze();
        barra();
      } }, icona(chiuso ? 'avanti' : 'indietro')),
      el('span.togli.altro', { title: t('Altro'), onclick: e => { e.stopPropagation(); cartelle.menu(p, e.currentTarget); } }, icona('altro')));
    righe.push(cartelle.trascinabile(riga, p));
    if (!chiuso) sotto.forEach(f => visita(f, livello + 1));
  };
  cime().forEach(p => visita(p, 0));
  $('#scaffale').replaceChildren(...righe);

  const titoli = app.pagina?.tipo === 'pdf' ? [] : [...T.querySelectorAll(':scope > :is(h2, h3)')];
  $('#indice').replaceChildren(...titoli.map(h => {
    const emo = h.querySelector('.emo')?.textContent ?? '', nome = [...h.childNodes].filter(n => !n.matches?.('.emo')).map(n => n.textContent).join('').trim();
    return el(`button.voce${h.matches('h3') ? '.sotto' : ''}`, { 'data-sez': h.dataset.sez, hidden: h.matches('h3'), onclick: () => lettore.vaiA(h, { forza: true }) },
      h.matches('h2') && el('span.emo', {}, emo), el('span.nome', {}, nome));
  }));
}

lettore.quandoCambiaSezione(s => {
  const h = s.nodo?.matches?.('h2') ? s.nodo : null;
  $('#t-sezione').textContent = app.pagina?.tipo === 'pdf' ? s.nome : h ? [...h.childNodes].filter(n => !n.matches?.('.emo')).map(n => n.textContent).join('').trim() : '';
  for (const v of $('#indice').children) {
    const sua = h && v.dataset.sez === h.dataset.sez;
    if (v.matches('.sotto')) v.hidden = !sua;
    else v.setAttribute('aria-current', String(!!sua));
    if (sua && !v.matches('.sotto')) v.scrollIntoView({ block: 'nearest' });
  }
});

let daTogliere = null;
async function togli(p) {
  if (p.tipo === 'cartella') {
    // Le pagine non si toccano: escono dalla cartella.
    const tabella = confronto.paperDi(p.id).length > 0;
    if (tabella && daTogliere !== p.id) {
      daTogliere = p.id;
      setTimeout(() => { daTogliere = null; }, 8000);
      return avvisa(t('Togliere la cartella «{0}»? I paper restano, il confronto e la sintesi vanno nel Cestino.', p.titolo.trim()), { nome: t('Togli'), fai: () => togli(p) });
    }
    daTogliere = null;
    try { app.indice = await chiama('rimuovi', { id: p.id }); } catch (e) { return avvisa(e.message); }
    if (app.cartella === p.id) await apri(trova(p.genitore)?.id ?? CASA); else novita();
    return avvisa(t('Cartella tolta. Quello che c’era dentro è rimasto.'));
  }
  // Si chiede conferma con un secondo clic: le note della pagina se ne vanno con lei.
  if (daTogliere !== p.id) {
    daTogliere = p.id;
    setTimeout(() => { daTogliere = null; }, 8000);
    const n = figli(p.id).length;
    return avvisa(n ? t('Togliere «{0}» e le sue {1} pagine, con le note? Vanno nel Cestino.', p.titolo.trim(), n) : t('Togliere «{0}», con le note? Va nel Cestino.', p.titolo.trim()), { nome: t('Togli'), fai: () => togli(p) });
  }
  daTogliere = null;
  await salvaTutto();
  app.indice = await chiama('rimuovi', { id: p.id });
  if (app.indice.length && (app.cartella || app.casa)) novita(); else if (!trova(app.pagina?.id)) apri(trova(p.genitore)?.id ?? CASA);
  else barra();
}
/** Da dove si comincia quando non c'è altro: la prima pagina che non è una cartella. */
const prima = () => (app.indice.find(p => !p.genitore && p.tipo !== 'cartella') ?? app.indice.find(p => p.tipo !== 'cartella') ?? app.indice[0])?.id;

/** L'elenco è cambiato: si rifanno la barra e la cartella aperta. */
function novita(indice) {
  if (indice) app.indice = indice;
  barra();
  cartelle.disegna();
}

// ── Comandi: barra in alto, menu e tastiera ─────────────────

/** I documenti vanno nel corso aperto; se si sta leggendo un PDF da solo, accanto a lui. */
const doveImportare = () => { const c = corsoDi(app.pagina?.id); return (c?.tipo === 'pdf' ? cartellaDi(c.id) : c)?.id ?? null; };

const comandi = {
  importa: () => chiama('scegliFile', { corso: app.cartella ?? doveImportare() }),
  barra() {
    P.barra = !P.barra;
    if (stretto.matches && P.barra) P.margine = false;
    segni.scordaBarra();
    aspetto();
    lettore.disponi();
  },
  casa: () => { libero(); if (!app.casa) apri(CASA); },
  tablet: () => sulTablet || (collega.aperto() ? collega.chiudi() : collega.apri()),
  margine() { segni.margine(!P.margine); segni.schede(); },
  schermo: () => chiama('schermoIntero'),
  cerca: () => cerca.aperta() ? cerca.chiudi() : cerca.apri(),
  copiaNote: () => app.pagina && segni.copiaTutto(),
  avanti: () => lettore.sfoglia(1),
  indietro: () => lettore.sfoglia(-1),
  piu: () => corpo(P.corpo + 1), meno: () => corpo(P.corpo - 1), normale: () => corpo(17),
  aspetto: () => mostraAspetto(),
  aspettoNote: () => margine.aspetto(),
  segnalibro: () => app.pagina && posizione.segnalibro(),
  vaiSegnalibro: () => app.pagina && posizione.vaiAlSegnalibro(),
  inizio: () => lettore.estremo(false), fine: () => lettore.estremo(true),
  impostazioni: () => impostazioni.aperte() ? impostazioni.chiudi() : (libero(), impostazioni.apri()),
  modifica: () => { if (scrivi.aperto()) return; const b = bolla.aperta(); libero(); if (b || app.pagina) scrivi.modifica(); },
  cambiaBlocco: () => scrivi.sulBlocco({}),
  scriviSotto: () => scrivi.sulBlocco({ sotto: true }),
  claudeSotto: () => scrivi.sulBlocco({ sotto: true, aClaude: true }),
  disegnaSotto: () => scrivi.sulBlocco({ sotto: true, disegno: true }),
  paginaVuota: () => scrivi.modifica({ sotto: true }),
  nuovaPagina: () => { libero(); scrivi.nuovaPagina(id => apri(id)); },
  nuovaCartella: () => { libero(); cartelle.nuova(); },
  aggiungiPaper: () => { if (paper.aperto()) return paper.chiudi(); libero(); paper.apri(); },
  ripasso: () => { if (ripasso.aperto()) return ripasso.chiudi(); if (!app.pagina || !app.haClaude && !app.pagina.ripasso) return; libero(); ripasso.apri(); },
  mappa: () => { if (mappa.aperto()) return mappa.chiudi(); if (!app.pagina) return; libero(); mappa.apri(); },
  esporta: () => sulTablet || (esporta.aperto() ? esporta.chiudi() : (libero(), esporta.apri())),
  scegliRipasso: () => { libero(); if (stretto.matches) libera(); metti.spegni(); scegli.accendi(); },
  contesto: () => contesto.apri(),
  esportaRipasso: () => { libero(); esporta.apri('ripasso'); },
  copiaSicurezza: () => esporta.esporta({ cosa: 'tutto', note: true, formato: 'leggio' }).catch(e => avvisa(e.message)),
  stampa: () => esporta.stampa(),
  esempio: () => chiama('esempio'),
  noteTutte: () => segni.vista('tutte'),
  notaUna: () => segni.vista('una'),
  soloNote: () => segni.soloNote(),
  notaPagina() { if (app.pagina) segni.mostra(segni.nuovo({ nota: '', ...(app.pagina.tipo === 'pdf' ? { pagina: slide.inVista() } : {}) }), true); },
};
for (const c of ['auto', '1', '2', '3']) comandi[`colonne-${c}`] = () => { P.colonne = c; cambiaVista(); };

/** Prima di aprire un pannello si chiude quello che c'è. */
function libero() { bolla.chiudi(); for (const [aperto, chiudi] of pannelli) if (aperto()) chiudi(); }

const cambiaVista = () => { bolla.chiudi(); aspetto(); lettore.disponi(); if (app.pagina?.tipo === 'pdf') slide.ridimensiona(); };
function corpo(n) { P.corpo = Math.max(12, Math.min(28, n)); cambiaVista(); if (!$('#aspetto').hidden) mostraAspetto(true); if (impostazioni.aperte()) impostazioni.apri(); }

const scuroFuori = matchMedia('(prefers-color-scheme: dark)');
/** Col tema automatico decide il sistema: `scuro` dice com'è davvero la pagina adesso. */
const tema = () => { document.documentElement.dataset.tema = P.tema; document.documentElement.classList.toggle('scuro', P.tema === 'scuro' || (P.tema !== 'chiaro' && scuroFuori.matches)); };
scuroFuori.addEventListener('change', tema);

function aspetto() {
  tema();
  document.documentElement.dataset.carattere = P.carattere;
  margine.applica();
  document.body.classList.toggle('con-barra', P.barra);
  document.body.classList.toggle('con-margine', P.margine && !app.cartella && !app.casa);
  document.body.classList.toggle('in-cartella', !!app.cartella || app.casa);
  document.body.classList.toggle('in-casa', app.casa);
  salvaPreferenze();
}

function mostraAspetto(resta) {
  const A = $('#aspetto'), b = $('[data-comando=aspetto]');
  if (!A.hidden && !resta) { A.hidden = true; b.setAttribute('aria-expanded', 'false'); return; }
  A.replaceChildren(...impostazioni.righeAspetto(() => mostraAspetto(true)),
    ...(app.haClaude ? [impostazioni.rigaModello(() => mostraAspetto(true)), el('p', {}, t('Opus spiega meglio. Sonnet e Haiku consumano meno il limite del tuo piano.'))] : []),
    el('button.lega', { 'data-comando': 'impostazioni' }, t('Tutte le impostazioni…')));
  A.hidden = false;
  b.setAttribute('aria-expanded', 'true');
  const q = b.getBoundingClientRect();
  A.style.left = `${Math.min(innerWidth - 302, Math.max(10, q.left + q.width / 2 - 146))}px`;
}

document.addEventListener('click', e => {
  const c = e.target.closest('[data-comando]');
  if (c) return comandi[c.dataset.comando]?.();
  if (e.target.closest('.altro')) return;   // ci pensa il suo menu
  const foglio = e.target.closest('[data-ripasso]');
  if (foglio) return apriRipasso(foglio.dataset.ripasso);
  const pagina = e.target.closest('[data-pagina]');
  if (pagina) { e.preventDefault(); return apri(pagina.dataset.pagina); }
  const a = e.target.closest('a');
  if (a) {
    e.preventDefault();
    if (a.dataset.file) chiama('apriFile', { id: app.pagina.id, file: a.dataset.file });
    else if (a.dataset.fuori) chiama('apriLink', { url: a.dataset.fuori });
    return;
  }
  if (T.contains(e.target) && getSelection().isCollapsed) {
    const m = e.target.closest('[data-segno]');
    const s = m && segni.segno(m.dataset.segno);
    if (s && !segni.soloFormula(s)) {
      if (s.nota || s.dialogo.length || P.margine && !segni.muto(s)) segni.mostra(s);
      // Sul telefono la nota prende tutto lo schermo, e la barretta le finirebbe sopra.
      if (P.margine && innerWidth <= 560) return;
      return bolla.apriSegno(s, m);
    }
    const grande = e.target.closest('figure img, .mate') ?? m?.querySelector('.mate') ?? e.target.closest('.tabella');
    if (grande) return lente.apri(grande);
    if (colDito()) scrivi.tocco(e);
  }
  const disegnato = e.target.closest('#schede img.disegno');
  if (disegnato) lente.apri(disegnato);
});

const apriRipasso = async id => { if (app.pagina?.id !== id) await apri(id); if (app.pagina?.id === id) { libero(); ripasso.apri(); } };
mappa.collega(async (id, da) => { if (app.pagina?.id !== id) await apri(id); if (app.pagina?.id === id) { libero(); mappa.apri(da); } });
ripasso.collega(apriRipasso, () => { barra(); cartelle.disegna(); });
cartelle.collega(novita, id => apri(id), togli);
paper.collega(r => { app.fonti = r.fonti; novita(r.indice); }, id => apri(id));
confronto.collega(cartelle.disegna, async (id, pagina, passo) => {
  const da = app.cartella;
  await apri(id);
  if (app.pagina?.id !== id || !pagina) return;
  await cerca.mostraPasso(pagina, passo);
  avvisa(t('La risposta viene da qui.'), { nome: t('Torna al confronto'), fai: () => trova(da) && cartelle.mostraScheda(da, 'confronto') });
}, (id, indice) => { app.indice = indice; apri(id); });

// ── Selezione ───────────────────────────────────────────────

document.addEventListener('mousedown', e => {
  if (!e.target.closest('#bolla')) bolla.chiudi();
  if (!e.target.closest('#aspetto, [data-comando=aspetto]')) $('#aspetto').hidden = true;
  if (margine.aperto() && !e.target.closest('#aspetto-note, [data-comando=aspettoNote]')) margine.chiudi();
  if (contesto.aperto() && !e.target.closest('#contesto, [data-comando=contesto]')) contesto.chiudi();
  if (T.contains(e.target)) cerca.pulisci();
  if (e.target.closest('#cima') && !e.target.closest('button') && e.button === 0) chiama(e.detail === 2 ? 'ingrandisciFinestra' : 'trascinaFinestra');
});
// La bolla compare quando si lascia il mouse; il testo resta selezionato mentre la si usa.
document.addEventListener('mouseup', e => { if (!e.target.closest('#bolla, #margine, #barra, #cima, #cerca, #lente')) setTimeout(() => { if (!getSelection().isCollapsed) bolla.apriSelezione(); }, 0); });
$('#bolla').addEventListener('mousedown', e => { if (!e.target.closest('textarea, .traduzione .corpo')) e.preventDefault(); });

document.addEventListener('keydown', e => {
  const coperto = pannelli.find(([aperto]) => aperto());
  if (e.key === 'Escape') {
    if (coperto) return coperto[1]();
    if (bolla.aperta()) { bolla.chiudi(); getSelection().removeAllRanges(); return; }
    if (metti.acceso()) return metti.spegni();
    if (scegli.acceso()) return scegli.spegni();
    if (contesto.aperto()) return contesto.chiudi();
    $('#aspetto').hidden = true;
    margine.chiudi();
    cartelle.chiudiMenu();
    document.activeElement?.blur();
    return cerca.pulisci();
  }
  if (e.target.closest('input, textarea, select') || e.metaKey || e.ctrlKey || e.altKey || coperto || !app.pagina) return;
  if (bolla.aperta()) {
    const fai = { n: 'nota', t: 'traduci', s: 'spiega', c: 'chiedi', f: 'formula', m: 'modifica', d: 'disegna', r: 'ripasso', i: 'importante', Backspace: 'elimina' }[e.key];
    if ('1234'.includes(e.key)) { e.preventDefault(); return bolla.azioni.colore(+e.key - 1); }
    if (fai && (app.haClaude || !'scd'.includes(e.key))) { e.preventDefault(); return bolla.azioni[fai](); }
  }
  if (e.target.closest('button') && (e.key === ' ' || e.key === 'Enter')) return;
  if (e.key === 'm') { e.preventDefault(); return comandi.mappa(); }
  const muovi = { ArrowRight: () => lettore.sfoglia(1), PageDown: () => lettore.sfoglia(1), ' ': () => lettore.sfoglia(e.shiftKey ? -1 : 1), ArrowLeft: () => lettore.sfoglia(-1), PageUp: () => lettore.sfoglia(-1),
    ArrowDown: () => lettore.sfoglia(1, true), ArrowUp: () => lettore.sfoglia(-1, true), Home: () => lettore.estremo(false), End: () => lettore.estremo(true) }[e.key];
  if (muovi && !(e.shiftKey && e.key.startsWith('Arrow'))) { e.preventDefault(); muovi(); }
});

$('#chiedi textarea').addEventListener('keydown', segni.invio);
$('#chiedi').addEventListener('submit', e => {
  e.preventDefault();
  const campo = $('#chiedi textarea'), t = campo.value.trim();
  if (t && app.pagina && pronto() && segni.chiedi(t)) campo.value = '';
});

// ── Dalla parte Mac ─────────────────────────────────────────

quando('comando', nome => comandi[nome]?.());
quando('schermoIntero', si => document.body.classList.toggle('schermo-intero', si));
quando('trascinamento', si => { $('#lascia').hidden = !si; });
quando('importazione', nome => avvisa(t('Importo «{0}»…', nome)));
quando('importato', async r => {
  app.indice = r.indice;
  posizione.accogliTutte(r.letture);
  app.ripassi = new Set(r.ripassi);
  app.fonti = r.fonti;
  $('#avviso').hidden = true;
  // Se si sta guardando una cartella ci si resta: i file nuovi compaiono lì.
  if (app.casa || trova(app.cartella)) novita(); else if (r.apri) await apri(r.apri); else if (!app.pagina) vuoto();
  const conta = (n, una, tante) => n && (n === 1 ? una : tante);
  const fatte = [conta(r.nuove, t('una pagina nuova'), t('{0} pagine nuove', r.nuove)), conta(r.aggiornate, t('una aggiornata'), t('{0} aggiornate', r.aggiornate)), conta(r.note, t('una nota'), t('{0} note', r.note))].filter(Boolean).join(', ');
  if (r.errori.length) avvisa([fatte && t('Importazione finita: {0}.', fatte), ...r.errori].filter(Boolean).join(' '));
  else if (r.contrasti) avvisa(t('Importazione finita. Dove avevi cambiato il testo anche tu trovi tutt’e due le versioni: cerca ⚠️ negli appunti ({0}).', r.contrasti));
  else avvisa(fatte ? t('Importazione finita: {0}.', fatte) : t('Era già tutto qui: non è cambiato niente.'));
});

quando('tablet', collega.aggiorna);
quando('segni', segni.aggiornati);
quando('indice', async indice => {
  // Un altro schermo ha importato o tolto qualcosa.
  const id = app.pagina?.id ?? app.cartella, era = trova(id);
  app.indice = indice;
  if (app.casa && indice.length) novita();
  else if (!trova(id)) await apri(indice.length ? CASA : null);
  else if (app.cartella) novita();
  else if (trova(id).aggiornata !== era?.aggiornata) await apri(id);
  else barra();
});

quando('fonti', fonti => { app.fonti = fonti; cartelle.disegna(); });
quando('avviso', testo => avvisa(testo));

// ── Dal tablet ──────────────────────────────────────────────

let isolato;
quando('collegato', async altroMac => {
  clearTimeout(isolato);
  document.body.classList.remove('lontano');
  if (altroMac) { await salvaTutto(); location.reload(); } else mandaSospesi().catch(() => {});
});
quando('scollegato-rete', () => { clearTimeout(isolato); isolato = setTimeout(() => document.body.classList.add('lontano'), 5000); });
quando('scollegato', () => location.reload());

// Su uno schermo stretto barra e margine coprono il testo: partono chiusi, e un tocco fuori li richiude.
const libera = () => { if (stretto.matches && (P.barra || P.margine)) { P.barra = P.margine = false; aspetto(); lettore.disponi(); } };
stretto.addEventListener('change', libera);
$('#velo').addEventListener('click', libera);

// Il tasto Indietro di Android chiude quello che è aperto, poi torna alla pagina di prima, e solo alla fine esce.
function indietro() {
  const coperto = pannelli.find(([aperto]) => aperto());
  if (coperto) coperto[1]();
  else if (bolla.aperta()) { bolla.chiudi(); getSelection().removeAllRanges(); }
  else if (!$('#aspetto').hidden) $('#aspetto').hidden = true;
  else if (margine.aperto()) margine.chiudi();
  else if (contesto.aperto()) contesto.chiudi();
  else if (metti.acceso()) metti.spegni();
  else if (scegli.acceso()) scegli.spegni();
  else if (stretto.matches && (P.barra || P.margine)) libera();
  else {
    let prima;
    while (passate.length && !(prima = passate.pop(), prima === CASA || trova(prima))) prima = null;
    if (!prima) return false;
    apri(prima, true);
  }
  return true;
}
if (sulTablet) {
  history.pushState('aperto', '');
  addEventListener('popstate', () => indietro() ? history.pushState('aperto', '') : history.back());
}

new ResizeObserver(() => { if (app.pagina?.tipo === 'pdf') setTimeout(slide.ridimensiona, 120); }).observe($('#lettore'));
cerca.quandoApre(apri);
scrivi.quandoCambia(id => apri(id, true));
metti.collega(() => { bolla.chiudi(); scegli.spegni(); });
quandoManca(() => impostazioni.apri('claude'));

/** Quello che dipende dalle Impostazioni. */
function applica() {
  app.haClaude = app.impostazioni.claude !== false;
  $('#chiedi').hidden = !app.haClaude;
  document.body.classList.toggle('senza-claude', !app.haClaude);
  tempo.ridisegna();
  segni.schede();
}
impostazioni.collega(cambiaVista, applica, nome => comandi[nome]());

document.body.classList.toggle('tablet', sulTablet);
if (sulTablet) {
  for (const c of ['importa', 'esporta', 'tablet']) $(`[data-comando=${c}]`).hidden = true;
  $('[data-comando=schermo]').hidden = !document.fullscreenEnabled;
  await mandaSospesi().catch(() => {});
}
const { indice, stato, claude, schermoIntero, tablet, letture, lingue, ripassi, fonti, ...avvio } = await chiama('avvio');
app.indice = indice;
app.ripassi = new Set(ripassi);
app.fonti = fonti;
app.letture = letture;
app.claude = claude ? null : { installato: false, dentro: false };
Object.assign(app.impostazioni, avvio.impostazioni);
Object.assign(P, stato);
impostazioni.lingueApp(lingue);
if (stretto.matches) P.barra = P.margine = false;
if (tablet) collega.aggiorna(tablet);
document.body.classList.toggle('schermo-intero', schermoIntero);
applica();
aspetto();
await apri((P.ultima === CASA || trova(P.ultima)?.tipo === 'cartella' ? P.ultima : posizione.ultima() ?? trova(P.ultima)?.id) ?? prima(), false, true);
document.body.classList.add('pronta');
posizione.saluta();
impostazioni.riprendi();
impostazioni.controlla();
