// I paper: cercarli nei cataloghi aperti, aggiungerli a una cartella, citarli. In rete ci va Sorgenti/Fonti.swift.
import { $, el, icona, chiama, avvisa } from './ponte.js';
import { t, lingua } from './lingua.js';
import { app, trova, cartellaDi, percorso } from './stato.js';

const Q = $('#paper');
let cartella = null, dove = 'ovunque', scritto = '', risultati = null, errore = '', cerco = 0;
let suNovita = () => {}, suApri = () => {};
/** `novita(r)` quando l'elenco cambia, `apri(id)` per leggere un paper. */
export const collega = (novita, apri) => { suNovita = novita; suApri = apri; };

export const aperto = () => !Q.hidden;
export const chiudi = () => { Q.hidden = true; };
Q.addEventListener('mousedown', e => { if (e.target === Q) chiudi(); });

// ── Come si citano ──────────────────────────────────────────

/** "Lewis, Patrick" e "Patrick Lewis" danno Lewis. Le particelle restano: "Laurens van der Maaten" → van der Maaten. */
export function cognome(a) {
  if (a.includes(',')) return a.split(',')[0].trim();
  const p = a.trim().split(/\s+/);
  let i = p.length - 1;
  while (i > 1 && /^(van|von|der|den|de|del|della|di|da|dos|la|le|ten|ter|al|el)$/.test(p[i - 1])) i--;
  return p.slice(i).join(' ');
}
/** "Lewis e altri" */
export function autoriBrevi(f) {
  const c = (f?.autori ?? []).map(cognome);
  return !c.length ? '' : c.length === 1 ? c[0] : c.length === 2 ? t('{0} e {1}', c[0], c[1]) : t('{0} e altri', c[0]);
}
/** "Lewis e altri 2020", oppure il titolo se non si sa altro. */
export const etichetta = p => { const f = app.fonti[p.id]; return f?.autori?.length ? [autoriBrevi(f), f.anno].filter(Boolean).join(' ') : p.titolo.trim(); };
export const dati = f => [(f.autori ?? []).length > 4 ? t('{0} e altri', f.autori.slice(0, 3).map(cognome).join(', ')) : (f.autori ?? []).map(cognome).join(', '), f.anno, f.dove].filter(Boolean).join(' · ');

/** Una voce di bibliografia scritta per esteso. */
export const riferimento = p => {
  const f = app.fonti[p.id];
  if (!f) return p.titolo.trim();
  const link = f.doi ? `https://doi.org/${f.doi}` : f.url;
  return `${[f.autori?.join('; '), f.anno && `(${f.anno})`].filter(Boolean).join(' ')}${f.autori?.length || f.anno ? '. ' : ''}${f.titolo}.${f.dove ? ` ${f.dove}${f.volume ? ` ${f.volume}` : ''}${f.numero ? `(${f.numero})` : ''}${f.pagine ? `, ${f.pagine}` : ''}.` : ''}${link ? ` ${link}` : ''}`;
};

const semplice = s => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '');
const VUOTE = new Set(['a', 'an', 'the', 'on', 'of', 'in', 'for', 'to', 'and', 'with', 'il', 'lo', 'la', 'i', 'gli', 'le', 'un', 'una', 'di', 'per', 'e']);

/** Le voci BibTeX di un elenco di pagine, ognuna con una chiave diversa. */
export function bibtex(pagine) {
  const usate = new Map(), pulito = s => String(s).replace(/[\\{}]/g, '').replace(/([&%$#_])/g, '\\$1').replace(/~/g, '\\textasciitilde{}').replace(/\^/g, '\\textasciicircum{}');
  return pagine.filter(p => app.fonti[p.id]).map(p => {
    const f = app.fonti[p.id];
    const parola = f.titolo.split(/[^\p{L}\p{N}]+/u).map(semplice).find(x => x && !VUOTE.has(x)) ?? '';
    const base = `${semplice(cognome(f.autori?.[0] ?? '')) || 'anonimo'}${f.anno ?? ''}${parola}`, n = usate.get(base) ?? 0;
    usate.set(base, n + 1);
    const tipo = { articolo: 'article', atti: 'inproceedings', libro: 'book' }[f.genere] ?? 'misc';
    const preprint = f.arxiv && (!f.dove || /arxiv/i.test(f.dove));
    const campi = [['title', `{${pulito(f.titolo)}}`], ['author', (f.autori ?? []).map(pulito).join(' and ')], ['year', f.anno],
      f.dove && !preprint && [{ article: 'journal', inproceedings: 'booktitle' }[tipo] ?? 'howpublished', pulito(f.dove)],
      ['volume', f.volume], ['number', f.numero], ['pages', f.pagine?.replace(/[-–]+/, '--')], ['publisher', f.editore && pulito(f.editore)], ['doi', f.doi],
      ...(f.arxiv ? [['eprint', f.arxiv], ['archivePrefix', 'arXiv']] : []), !f.doi && ['url', f.url]];
    return `@${tipo}{${base}${n ? String.fromCharCode(96 + n) : ''},\n${campi.filter(c => c && c[1]).map(([k, v]) => `  ${k} = {${v}}`).join(',\n')}\n}`;
  }).join('\n\n');
}
export const copiaCitazione = p => chiama('copia', { testo: bibtex([p]) }).then(() => avvisa(t('Citazione copiata, in BibTeX.')));

// ── Cercare ─────────────────────────────────────────────────

const DOVE = [['ovunque', t('Ovunque')], ['arxiv', 'arXiv'], ['zenodo', 'Zenodo']];
const GENERI = { dati: t('Dati'), software: t('Software'), libro: t('Libro'), preprint: t('Preprint') };

export function apri(id = app.cartella ?? cartellaDi(app.pagina?.id)?.id ?? null) {
  cartella = trova(id)?.tipo === 'cartella' ? id : null;
  // Quello che si era trovato resta, ma nel frattempo qualcosa può essere stato tolto.
  if (risultati) for (const r of risultati) if (r.qui && !trova(r.qui)) r.qui = r.motivo = null;
  Q.hidden = false;
  disegna();
}

async function cerca() {
  const q = scritto.trim();
  if (q.length < 2) return;
  const questa = ++cerco;
  risultati = null;
  errore = '';
  lista(true);
  try {
    const r = await chiama('cercaPaper', { testo: q, dove });
    if (questa !== cerco) return;
    risultati = r;
  } catch (e) { if (questa !== cerco) return; errore = e.message; }
  lista();
}

async function aggiungi(r) {
  if (r.arriva || r.qui) return;
  r.arriva = true;
  lista();
  try {
    const fatto = await chiama('aggiungiPaper', { chiave: r.chiave, cartella });
    r.qui = fatto.id;
    r.motivo = fatto.senzaPDF;
    suNovita(fatto);
  } catch (e) { avvisa(e.message); }
  r.arriva = false;
  if (aperto()) lista();
}

function voce(r) {
  const nome = r.qui ? t('Leggi') : r.arriva ? t('Scarico…') : r.pdf ? t('Aggiungi') : t('Aggiungi la scheda');
  return el('article.trovato-paper', {},
    el('div', {}, el('h3', {}, r.titolo), el('p.dati', {}, dati(r), r.citato > 0 && ` · ${t('citato {0} volte', r.citato.toLocaleString(lingua))}`),
      el('p.segnalini', {}, GENERI[r.genere] && el('span', {}, GENERI[r.genere]), r.pdf ? el('span.libero', {}, t('PDF libero')) : el('span', {}, t('Senza PDF libero')),
        r.riassunto && el('button.lega', { type: 'button', 'aria-expanded': String(!!r.aperto), onclick: () => { r.aperto = !r.aperto; lista(); } }, r.aperto ? t('Nascondi il riassunto') : t('Riassunto')),
        r.url && el('button.lega', { type: 'button', onclick: () => chiama('apriLink', { url: r.url }) }, t('Pagina web'))),
      r.aperto && el('p.riassunto', {}, r.riassunto),
      r.motivo && el('p.manca', {}, t('Aggiunto senza PDF. {0} Aprilo nel browser, poi mettilo dalla cartella con «Aggiungi il PDF».', r.motivo))),
    el(r.qui ? 'button.pillola' : 'button.primario', { type: 'button', disabled: !!r.arriva, onclick: () => r.qui ? (chiudi(), suApri(r.qui)) : aggiungi(r) }, r.qui && icona('fatto'), nome));
}

function lista(aspetta) {
  const L = Q.querySelector('.trovati');
  if (!L) return;
  const su = L.scrollTop, mancano = risultati?.filter(r => !r.qui && !r.arriva) ?? [];
  L.replaceChildren(...(aspetta ? [el('p.vuota', {}, t('Cerco…'))] : errore ? [el('p.vuota.guasto', {}, errore)]
    : !risultati ? [el('div.vuota', {}, el('p', {}, t('Scrivi un argomento, un titolo o un autore.')), el('p', {}, t('Oppure incolla DOI e link di arXiv o Zenodo, anche dieci insieme.')))]
    : !risultati.length ? [el('p.vuota', {}, t('Non ho trovato niente. Prova con meno parole, meglio se in inglese.'))]
    : [...(tutti() && mancano.length > 1 ? [el('div.tutti', {}, t('{0} paper trovati', risultati.length), el('button.primario', { type: 'button', onclick: async () => { for (const r of mancano) await aggiungi(r); } }, t('Aggiungi tutti')))] : []), ...risultati.map(voce)]));
  L.scrollTop = su;
}
/** Se si sono incollati dei codici, i risultati sono proprio quelli. */
const tutti = () => /10\.\d{4,9}\/|arxiv|zenodo\.org|\b\d{4}\.\d{4,5}\b/i.test(scritto);

function disegna() {
  const campo = el('input', { type: 'text', 'aria-label': t('Cerca un paper'), placeholder: t('Argomento, titolo, DOI o link'), spellcheck: 'false', oninput: e => { scritto = e.target.value; } });
  campo.value = scritto;
  const cartelle = app.indice.filter(p => p.tipo === 'cartella').map(p => [p.id, percorso(p)]).sort((a, b) => a[1].localeCompare(b[1], lingua));
  const scegli = el('select', { 'aria-label': t('In quale cartella'), onchange: e => { cartella = e.target.value || null; } }, el('option', { value: '' }, t('Nessuna cartella')), cartelle.map(([id, n]) => el('option', { value: id }, n)));
  scegli.value = cartella ?? '';
  Q.replaceChildren(el('div.pannello', { role: 'dialog', 'aria-label': t('Aggiungi un paper') },
    el('div.capo', {}, el('h2', {}, t('Aggiungi un paper')), el('span.spinta'), cartelle.length > 0 && el('label.dentro', {}, t('In'), el('span.menu', {}, scegli, icona('avanti'))),
      el('button.icona.chiudi', { title: t('Chiudi'), 'aria-label': t('Chiudi'), onclick: chiudi }, icona('chiudi'))),
    el('form.cerca-paper', { onsubmit: e => { e.preventDefault(); cerca(); } }, icona('cerca'), campo,
      el('div.scelta', { role: 'group', 'aria-label': t('Dove cercare') }, DOVE.map(([v, n]) => el('button', { type: 'button', 'aria-pressed': String(v === dove), onclick: e => {
        dove = v;
        for (const b of e.target.parentNode.children) b.setAttribute('aria-pressed', String(b === e.target));
        cerca();
      } }, n))), el('button.primario', { type: 'submit' }, t('Cerca'))),
    el('div.trovati')));
  lista();
  campo.focus();
  campo.select();
}
