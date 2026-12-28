// La piccola barra che compare sul testo selezionato: colori, nota, traduzione, Claude.
import { $, el, icona, chiama, avvisa } from './ponte.js';
import { t, lingua, nomeLingua } from './lingua.js';
import { app, inPagine } from './stato.js';
import { daIntervallo, leggibile, mappa } from './ancora.js';
import { formula } from './testo.js';
import { bloccoDi } from './lettore.js';
import { COLORI, nuovo, colora, stella, soloColore, elimina, mostra, chiediSu, invio, scegli, giaScelto, doveSta } from './segni.js';
import { traduciMeglio, pronto } from './claude.js';
import * as contesto from './contesto.js';
import { modifica } from './scrivi.js';
import * as slide from './slide.js';
import * as lente from './lente.js';
import * as ripasso from './ripasso.js';

const B = $('#bolla'), T = $('#testo'), L = $('#lettore');
let ora = null;      // {ancora, pagina, testo, blocco, rett} oppure {segno, …}
let ferma = null;    // traduzione di Claude in corso
let posto = [0, 0];  // dov'era il testo quando si è aperta
let dito = false;    // si sta usando un tablet: servono più spazio e meno scorciatoie
export const colDito = si => { dito = si; };

const MATEMATICA = /[=<>≤≥≈≠∝∑∏∫√±·×÷∈∪∩→^_\\$]|[\u0370-\u03ff\u2080-\u209c²³¹⁻]/;
const FOGLIA = 'p, li, td, th, h1, h2, h3, h4, pre, figcaption, blockquote';

// Se il testo si sposta la bolla non indica più niente: si chiude, a meno che ci si stia scrivendo.
L.addEventListener('scroll', () => {
  if (ora && Math.hypot(L.scrollLeft - posto[0], L.scrollTop - posto[1]) > 4 && !B.contains(document.activeElement)) chiudi();
}, { passive: true });

// Copiando un pezzo con delle formule si ritrova quello che c'era scritto, o il LaTeX, e non i simboli alla rinfusa.
document.addEventListener('copy', e => {
  const s = getSelection();
  if (!s.rangeCount || s.isCollapsed || !T.contains(s.anchorNode) || app.pagina?.tipo === 'pdf') return;
  const r = s.getRangeAt(0), a = daIntervallo(T, r);
  if (!a || ![...T.querySelectorAll('.mate')].some(m => r.intersectsNode(m))) return;
  e.clipboardData.setData('text/plain', leggibile(T, a.ini, a.fine));
  e.preventDefault();
});

export const aperta = () => !B.hidden;
export function chiudi() {
  ferma?.();
  ferma = null;
  ora = null;
  B.hidden = true;
}

/** Legge la selezione. Nei PDF vale dentro una slide sola. */
export function daSelezione() {
  const s = getSelection();
  if (!s.rangeCount || s.isCollapsed) return null;
  const r = s.getRangeAt(0);
  if (!T.contains(r.commonAncestorContainer)) return null;
  let radice = T, pagina;
  if (app.pagina?.tipo === 'pdf') {
    const n = r.startContainer.nodeType === 1 ? r.startContainer : r.startContainer.parentElement;
    radice = n.closest('.strato');
    if (!radice) return null;
    pagina = +radice.closest('.foglio').dataset.n;
  }
  const ancora = daIntervallo(radice, r);
  if (!ancora) return null;
  const testo = leggibile(radice, ancora.ini, ancora.fine).replaceAll('[figura]', '').trim();
  const rett = [...r.getClientRects()].filter(q => q.width > 1);
  const pezzo = mappa(radice).pezzi.find(p => p.fine > ancora.ini);
  // Una formula, o un pezzo di testo che potrebbe diventarlo: tutto dentro lo stesso paragrafo.
  const nodo = pezzo.atomo && pezzo.ini === ancora.ini && pezzo.fine === ancora.fine && pezzo.nodo.matches('.mate') ? pezzo.nodo : null;
  const foglia = [r.startContainer, r.endContainer].map(n => (n.nodeType === 1 ? n : n.parentElement).closest(FOGLIA));
  const formula = nodo ? { nodo } : pagina === undefined && testo.length <= 600 && MATEMATICA.test(testo) && foglia[0] && foglia[0] === foglia[1]
    && { ancora, testo, blocco: bloccoDi(pezzo.nodo), grande: foglia[0].matches('p') && mappa(foglia[0]).testo.trim() === ancora.testo };
  return { ancora, pagina, testo, formula, blocco: bloccoDi(pezzo.nodo), rett: rett.at(-1) ?? r.getBoundingClientRect(), alto: rett[0] };
}

/** Con `seCambia` non si rifà la bolla per la stessa selezione, né mentre ci si scrive dentro. */
export function apriSelezione(seCambia) {
  if (seCambia === true && ora && B.contains(document.activeElement)) return;
  const s = daSelezione();
  if (!s) return chiudi();
  if (seCambia === true && ora?.ancora?.ini === s.ancora.ini && ora.ancora.fine === s.ancora.fine) return;
  ferma?.();
  ferma = null;
  contesto.scorda({ id: PROVA });
  ora = s;
  disegna();
}

export function apriSegno(segno, nodo) {
  const rett = nodo.getClientRects()[0];
  const testo = segno.ancora.testo === '\uFFFC' ? '' : segno.ancora.testo;
  const mate = nodo.matches('.mate') ? nodo : nodo.querySelector('.mate');
  const tutta = mate && (mate.dataset.testo ?? segno.ancora.testo) === segno.ancora.testo;
  ora = { segno, testo, formula: tutta && { nodo: mate }, blocco: bloccoDi(nodo), rett, alto: rett };
  disegna();
}

/** Finché non diventa una nota, la selezione tiene da parte quanto si è scelto di far leggere. */
const PROVA = 'selezione', sua = () => ora.segno ?? { id: PROVA, ancora: ora.ancora, pagina: ora.pagina };
function prendi(dati) {
  if (ora.segno) return ora.segno;
  const s = nuovo({ ancora: ora.ancora, pagina: ora.pagina, ...dati });
  contesto.passa(s, sua());
  return s;
}

export const azioni = {
  colore(n) {
    if (ora.segno) colora(ora.segno, COLORI[n]);
    else nuovo({ ancora: ora.ancora, pagina: ora.pagina, colore: COLORI[n] });
    finisci();
  },
  /** La stella: evidenzia, se non lo è già, e tiene il punto fra le cose importanti. */
  importante() {
    const { segno: s, ancora, pagina } = ora;
    if (s && !soloColore(s)) return;   // le note in elenco ci sono sempre
    s ? stella(s) : nuovo({ ancora, pagina, importante: true });
    finisci();
    if (!s || s.importante) avvisa(t('Importante: resta in elenco anche quando nascondi le altre'));
  },
  nota() {
    const s = prendi({ nota: '' });
    s.nota ??= '';
    finisci();
    mostra(s, true);
  },
  spiega() {
    if (!ora.segno?.dialogo.length && !pronto()) return finisci();
    const s = prendi({}), ancora = ora.cambiata;
    finisci();
    // Già spiegato: si riapre la spiegazione, a meno che adesso si voglia far leggere altro.
    s.dialogo.length && !ancora ? mostra(s) : chiediSu(s);
  },
  chiedi() {
    if (!pronto()) return finisci();
    const campo = el('textarea', { rows: 1, placeholder: t('Che cosa vuoi sapere su questo punto?'), 'aria-label': t('Domanda per Claude'), onkeydown: invio });
    B.querySelector('form, .traduzione')?.remove();
    B.append(el('form', { onsubmit: e => {
      e.preventDefault();
      const t = campo.value.trim();
      if (!t) return;
      const s = prendi({});
      finisci();
      chiediSu(s, t);
    } }, campo, el('button.invia', { type: 'submit', 'aria-label': t('Chiedi') }, icona('invia'))));
    colloca();
    campo.focus();
  },
  formula() { const f = ora.formula; if (!f) return; finisci(); lente.aggiusta(f); },
  traduci,
  /** Cambia gli appunti, non la nota. */
  modifica() { const { blocco, segno } = ora, misura = contesto.scelta(sua()); chiudi(); modifica({ ...(segno ? { blocco } : {}), misura }); },
  /** Un disegno che spiega proprio questo passaggio, da mettere sotto. */
  disegna() {
    if (app.pagina.tipo === 'pdf' || !pronto()) return finisci();
    const { blocco, segno, testo } = ora, misura = contesto.scelta(sua());
    chiudi();
    modifica({ ...(segno ? { blocco } : {}), sotto: true, disegno: true, punto: testo, misura });
  },
  /** Quello che è selezionato non deve mancare nel ripasso. */
  ripasso() {
    if (!perRipasso()) return;
    const messo = scegli(qui(), 'frase');
    finisci();
    avvisa(messo ? t('Questo ci sarà nel ripasso') : t('Tolto un punto dal ripasso'), messo ? { nome: app.pagina.ripasso ? t('Apri il ripasso') : t('Prepara il ripasso'), fai: () => ripasso.apri() } : undefined);
  },
  elimina() { const s = ora.segno; finisci(); if (s) elimina(s); },
};

/** Il titolo della pagina non è un punto degli appunti. */
const perRipasso = () => app.haClaude && (app.pagina.tipo === 'pdf' || ora.blocco?.dataset.b >= 0);
const qui = () => ora.segno ? doveSta(ora.segno) : { ini: ora.ancora.ini, fine: ora.ancora.fine, pagina: ora.pagina };

function finisci() {
  chiudi();
  getSelection().removeAllRanges();
}

function disegna() {
  const s = ora.segno;
  const fai = (nome, ic, azione, tasto, classe = '') => el('button', { class: `fai ${classe}`, title: `${nome} (${tasto})`, onclick: azione }, icona(ic), nome);
  B.replaceChildren(el('div.strumenti', {},
    COLORI.map((c, i) => el('button', { class: `colore c-${c}`, title: `${t('Evidenzia in {0}', t(c))} (${i + 1})`, 'aria-label': t('Evidenzia in {0}', t(c)), 'aria-pressed': String(s?.colore === c), onclick: () => azioni.colore(i) })),
    (!s || soloColore(s)) && el('button.fai.stella', { title: `${t('Importante: resta in elenco anche quando nascondi le altre')} (I)`, 'aria-label': t('Importante'), 'aria-pressed': String(!!s?.importante), onclick: azioni.importante }, icona('stella')),
    el('span.stacco'),
    fai(t('Nota'), 'nota', azioni.nota, 'N'),
    ora.testo && fai(t('Traduci'), 'traduci', azioni.traduci, 'T'),
    app.haClaude && fai(t('Spiega'), 'claude', azioni.spiega, 'S', 'claude'),
    app.haClaude && fai(t('Chiedi'), 'invia', azioni.chiedi, 'C', 'claude'),
    ora.formula && fai(ora.formula.nodo ? t('Aggiusta') : t('Formula'), 'formula', azioni.formula, 'F'),
    app.haClaude && app.pagina.tipo !== 'pdf' && fai(t('Disegna'), 'disegna', azioni.disegna, 'D', 'claude'),
    app.pagina.tipo !== 'pdf' && fai(t('Modifica'), 'modifica', azioni.modifica, 'M'),
    perRipasso() && el('button.fai.breve', { title: `${t('Non deve mancare nel ripasso')} (R)`, 'aria-label': t('Non deve mancare nel ripasso'), 'aria-pressed': String(giaScelto(qui()).length > 0), onclick: azioni.ripasso }, icona('ripasso'), el('span', {}, t('Ripasso'))),
    s && el('button.fai', { title: t('Elimina'), 'aria-label': t('Elimina'), onclick: azioni.elimina }, icona('cestino'))),
  app.haClaude ? contesto.riga(sua(), () => ora.blocco, scelta => { if (scelta) ora.cambiata = true; colloca(); }) ?? '' : '');
  B.hidden = false;
  posto = [L.scrollLeft, L.scrollTop];
  colloca();
}

// Quando si apre la tastiera lo spazio si accorcia.
addEventListener('resize', () => { if (ora) colloca(); });

/** Sotto la fine della selezione, o sopra l'inizio se in basso non c'è posto. Se non c'è da nessuna parte, dove copre meno. */
function colloca() {
  // Sul tablet in verticale le note stanno sopra il testo: resta lo spazio accanto.
  const largo = app.preferenze.margine && innerWidth <= 900 && innerWidth > 560 ? innerWidth - $('#margine').offsetWidth : innerWidth;
  B.style.setProperty('--largo', `${largo}px`);
  const { rett, alto } = ora, w = B.offsetWidth, h = B.offsetHeight;
  // Col dito ci vuole posto per le maniglie della selezione.
  const aria = dito && !ora.segno ? 32 : 9;
  const cima = alto ?? rett, sotto = rett.bottom + aria + h < innerHeight - 12 || cima.top - h - aria < 10 && innerHeight - rett.bottom > cima.top;
  const base = sotto ? rett : cima;
  B.style.left = `${Math.max(10, Math.min(largo - w - 10, base.left + base.width / 2 - w / 2))}px`;
  B.style.top = `${Math.min(innerHeight - h - 10, sotto ? rett.bottom + aria : Math.max(10, base.top - h - aria))}px`;
}

// ── Traduzione ──────────────────────────────────────────────

/** Le formule non si traducono: si mettono da parte e poi si rimettono al loro posto. */
function nascondiFormule(testo) {
  const formule = [];
  return { formule, nudo: testo.replace(/\$([^$]+)\$/g, (_, tex) => { formule.push(tex); return `⟦${formule.length}⟧`; }) };
}

function conFormule(testo, formule) {
  const d = el('span');
  for (const pezzo of testo.split(/(⟦\s*\d+\s*⟧|\$[^$]+\$)/)) {
    const n = /^⟦\s*(\d+)\s*⟧$/.exec(pezzo)?.[1], tex = n ? formule[n - 1] : /^\$([^$]+)\$$/.exec(pezzo)?.[1];
    if (tex) d.append(el('span', { html: formula(tex, false) }));
    else d.append(pezzo);
  }
  return d.childNodes;
}

const arrivo = () => app.impostazioni.traduciIn === 'app' ? lingua : app.impostazioni.traduciIn;

async function traduci() {
  const questa = ora, testo = questa.testo;
  if (!testo) return;
  ferma?.();
  const { nudo, formule } = nascondiFormule(testo);
  const corpo = el('div.corpo.attende', {}, 'Traduco…'), fonte = el('span.fonte'), riga = el('div.azioni', {}, fonte);
  let risultato = '';
  B.querySelector('form, .traduzione')?.remove();
  B.append(el('div.traduzione', {}, corpo, riga));
  colloca();

  const scrivi = t => { corpo.classList.remove('attende'); corpo.replaceChildren(...conFormule(t, formule)); colloca(); };
  const conClaude = () => {
    if (!pronto()) return finisci();
    risultato = '';
    corpo.classList.add('attende');
    fonte.textContent = 'Claude';
    meglio.remove();
    ferma = traduciMeglio(testo, app.pagina.tipo === 'pdf' ? '' : contesto.contestoDi(questa.blocco, contesto.scelta(sua())), t => { risultato += t; scrivi(risultato); }, e => { ferma = null; if (e) { fonte.textContent = e; } });
  };
  const meglio = el('button.pillola', { title: t('Traduce tenendo conto della sezione: più lenta, più precisa'), onclick: conClaude }, icona('claude'), t('Più precisa'));
  const bottoni = [app.haClaude && meglio,
    el('button.pillola', { onclick: () => {
      const s = ora.segno ?? nuovo({ ancora: ora.ancora, pagina: ora.pagina });
      const pulito = risultato.replace(/⟦\s*(\d+)\s*⟧/g, (_, n) => `$${formule[n - 1]}$`);
      s.nota = s.nota ? `${s.nota}\n\n${pulito}` : pulito;
      finisci();
      mostra(s);
    } }, icona('nota'), t('Tieni come nota'))].filter(Boolean);

  try {
    const r = await chiama('traduci', { testo: nudo });
    if (ora !== questa) return;
    risultato = r.testo;
    fonte.textContent = r.a === arrivo() ? '' : t('in {0}', nomeLingua(r.a));
    scrivi(r.testo);
    riga.prepend(...bottoni);
  } catch (e) {
    if (ora !== questa) return;
    // Lingua non scaricata o non riconosciuta: ci pensa Claude.
    if (app.haClaude && (!app.claude || app.claude.dentro)) { conClaude(); riga.prepend(bottoni.at(-1)); }
    else { corpo.classList.remove('attende'); corpo.textContent = e.message; }
  }
  if (ora === questa) colloca();
}

export async function spiegaSlide(n) {
  if (!app.haClaude || !pronto()) return;
  const s = app.segni.find(s => s.pagina === n && !s.ancora && s.dialogo.length) ?? nuovo({ pagina: n });
  s.dialogo.length ? mostra(s) : chiediSu(s, inPagine(app.pagina) ? t('Spiegami questa pagina.') : t('Spiegami questa slide.'));
}
slide.quandoSiChiede(spiegaSlide);
