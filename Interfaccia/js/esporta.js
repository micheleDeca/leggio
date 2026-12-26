// Portare fuori pagine e note: PDF, Word, pagina web, Markdown, carte per Anki e copie di Leggio.
// Qui si prepara il contenuto; a scegliere dove salvarlo e a scriverlo ci pensa Sorgenti/Esporta.swift.
import { $, el, icona, chiama, avvisa } from './ponte.js';
import { t, lingua } from './lingua.js';
import { app, trova, figli, corsoDi, cartellaDi, cime, salvaTutto } from './stato.js';
import { impagina, rendi, formula } from './testo.js';
import { finito, haDisegni, sostituisci } from './disegno.js';
import { mappa, ritrova, avvolgi, leggibile } from './ancora.js';
import { muto, eSpiega } from './segni.js';
import { testoDi } from './proposte.js';
import { documentoWord } from './word.js';
import { componi, pulito } from './ripasso.js';

const Q = $('#esporta');
const scelte = { cosa: 'pagina', note: true, formato: 'pdf' };

export const aperto = () => !Q.hidden;
export const chiudi = () => { Q.hidden = true; };
Q.addEventListener('mousedown', e => { if (e.target === Q) chiudi(); });

const FORMATI = [
  ['pdf', 'PDF', t('Da stampare o leggere ovunque'), 'pdf'],
  ['docx', 'Word', t('Con titoli, tabelle e formule modificabili'), 'pagina'],
  ['html', t('Pagina web'), t('Un file solo, si apre in ogni browser'), 'due'],
  ['md', 'Markdown', t('Per Notion, Obsidian e altri'), 'modifica'],
  ['tsv', 'Anki', t('Ogni nota diventa una carta'), 'copia'],
  ['leggio', 'Leggio', t('Per un altro Mac o un compagno'), 'libreria'],
];

/** Con `note` si parte da quella scelta: true, false, 'solo' o 'ripasso'. */
export function apri(note) {
  if (!app.indice.length) return avvisa(t('Non c’è ancora niente da esportare.'));
  if (note === 'ripasso') Object.assign(scelte, { note, cosa: 'pagina', formato: ['pdf', 'docx', 'html', 'md'].includes(scelte.formato) ? scelte.formato : 'pdf' });
  if (!app.pagina) scelte.cosa = app.cartella ? 'cartella' : 'tutto';
  Q.hidden = false;
  disegna();
}

function disegna() {
  const corso = corsoDi(app.pagina?.id), rami = corso && figli(corso.id).length > 0, cartella = quale();
  if (scelte.cosa === 'corso' && !rami || scelte.cosa === 'cartella' && !cartella) scelte.cosa = app.pagina ? 'pagina' : 'tutto';
  if (scelte.note === 'ripasso' && (scelte.formato === 'leggio' || !app.ripassi.size)) scelte.note = true;
  const gruppo = (voci, ora, poi) => el('div.scelta', { role: 'group' }, voci.filter(Boolean).map(([v, n]) => el('button', { 'aria-pressed': String(v === ora), onclick: () => { poi(v); disegna(); } }, n)));
  const soloNote = scelte.note === 'solo', senza = scelte.formato === 'tsv';
  const parte = el('button.primario', { onclick: async () => {
    parte.disabled = true;
    parte.textContent = t('Preparo…');
    try { if (await esporta(scelte)) chiudi(); } catch (e) { avvisa(t('Non riesco a esportare: {0}', e.message)); }
    if (aperto()) disegna();
  } }, t('Esporta'));
  Q.replaceChildren(el('div.pannello', { role: 'dialog', 'aria-label': t('Esporta') },
    el('div.capo', {}, el('h2', {}, t('Esporta')), el('button.icona', { title: t('Chiudi'), 'aria-label': t('Chiudi'), onclick: chiudi }, icona('chiudi'))),
    gruppo([app.pagina && ['pagina', t('Questa pagina')], rami && ['corso', t('Tutto il corso')], cartella && ['cartella', t('Cartella «{0}»', cartella.titolo.trim())], ['tutto', t('Tutta la libreria')]], scelte.cosa, v => { scelte.cosa = v; }),
    el('div.formati', {}, FORMATI.map(([v, nome, cosa, ic]) => el('button', { 'aria-pressed': String(v === scelte.formato), onclick: () => { scelte.formato = v; disegna(); } }, icona(ic), el('b', {}, nome), el('small', {}, cosa)))),
    senza ? el('p', {}, t('Davanti il passaggio, dietro la tua nota e la spiegazione. In Anki: File → Importa.'))
      : gruppo([[true, t('Appunti e note')], [false, t('Solo gli appunti')], ['solo', t('Solo le note')], app.ripassi.size && ['ripasso', t('Solo il ripasso')]].filter(x => x && (scelte.formato !== 'leggio' || ![false, 'ripasso'].includes(x[0]))), scelte.note, v => { scelte.note = v; }),
    scelte.formato === 'leggio' && el('p', {}, soloNote ? t('Chi ha già gli stessi appunti importa solo le tue note: si aggiungono alle sue.') : t('Pagine, figure, slide e note. Si apre con un doppio clic.')),
    el('div.azioni', {}, el('span.spinta'), el('button.pillola', { onclick: chiudi }, t('Annulla|chiudi')), parte)));
}

const quale = () => trova(app.cartella) ?? cartellaDi(app.pagina?.id);
/** Le pagine da esportare, ognuna seguita dalle sue sottopagine. */
function quali(cosa) {
  const con = p => [p, ...figli(p.id).flatMap(con)];
  if (cosa === 'pagina') return [trova(app.pagina.id)];
  if (cosa === 'corso') return con(corsoDi(app.pagina.id));
  if (cosa === 'cartella') return con(quale());
  return cime().flatMap(con);
}

export async function esporta({ cosa, note, formato }) {
  await salvaTutto();
  const tutte = quali(cosa), pagine = formato === 'leggio' ? tutte : tutte.filter(p => p.tipo !== 'cartella'), nome = (cosa === 'pagina' ? app.pagina.titolo : cosa === 'corso' ? tutte[0].titolo : cosa === 'cartella' ? quale().titolo : 'Leggio').trim() + (formato === 'tsv' ? '' : note === 'solo' ? ` - ${t('note')}` : note === 'ripasso' ? ` - ${t('ripasso')}` : '');
  if (!tutte.length) { avvisa(t('Non c’è ancora niente da esportare.')); return false; }
  let r;
  if (formato === 'leggio') r = await chiama('esporta', { nome, est: 'leggio', pagine: pagine.map(p => p.id), soloNote: note === 'solo' });
  else {
    const lette = await Promise.all(pagine.map(async p => ({ ...p, ...await chiama('pagina', { id: p.id }) })));
    const conNote = lette.filter(p => p.segni.some(s => !muto(s)));
    if ((formato === 'tsv' || note === 'solo') && !conNote.length) { avvisa(t('Non ci sono note da esportare.')); return false; }
    const conRipasso = lette.filter(p => p.ripasso);
    if (formato !== 'tsv' && note === 'ripasso' && !conRipasso.length) { avvisa(t('Qui non c’è ancora nessun ripasso da esportare.')); return false; }
    if (formato === 'tsv') r = await chiama('esporta', { nome, est: 'tsv', file: [{ nome: 'note.tsv', testo: anki(conNote) }] });
    else if (formato === 'md' && note === 'ripasso') r = await chiama('esporta', { nome, est: 'md', file: [{ nome: `${nome}.md`, testo: conRipasso.map(p => `# ${p.titolo.trim()}: ${t('ripasso')}\n\n${pulito(p.ripasso.testo).trim()}\n`).join('\n---\n\n') }] });
    else if (formato === 'md') r = await markdown(note === 'solo' ? conNote : lette, note, nome);
    else {
      const articoli = note === 'ripasso' ? conRipasso.map(vestiRipasso) : (note === 'solo' ? conNote : lette.filter(p => p.tipo !== 'pdf' || note && conNote.includes(p))).map(p => vesti(p, note, lette));
      if (!articoli.length) { avvisa(t('Qui ci sono solo PDF, che sono già pronti: non c’è altro da esportare.')); return false; }
      r = formato === 'docx' ? await chiama('esporta', { nome, est: 'docx', file: await documentoWord(articoli) })
        : await chiama('esporta', { nome, est: formato, ...(formato === 'pdf' ? { html: await paginaWeb(articoli, nome) } : { file: [{ nome: 'pagina.html', testo: await paginaWeb(articoli, nome) }] }) });
    }
  }
  if (!r) return false;   // si è chiusa la finestra senza salvare
  avvisa(t('Salvato: {0}', r.nome), { nome: t('Mostra nel Finder'), fai: () => chiama('mostraFile', { percorso: r.percorso }) });
  return true;
}

export async function stampa() {
  if (!app.pagina) return;
  if (app.pagina.tipo === 'pdf') return chiama('apriFile', { id: app.pagina.id, file: app.pagina.file });
  await salvaTutto();
  const p = { ...trova(app.pagina.id), ...await chiama('pagina', { id: app.pagina.id }) };
  await chiama('esporta', { stampa: true, html: await paginaWeb([vesti(p, true, [p])], p.titolo.trim()) }).catch(e => avvisa(e.message));
}

// ── Una pagina con le sue note, fuori dallo schermo ─────────

const scritte = s => s.nota?.trim() || s.dialogo.length > 0;
const ordine = posti => (a, b) => (a.pagina ?? 0) - (b.pagina ?? 0) || (posti.get(a.id)?.ini ?? 1e9) - (posti.get(b.id)?.ini ?? 1e9);

/** Il testo impaginato e dove sta ogni nota. Le formule aggiustate prendono il posto di quelle rotte. */
function prepara(p) {
  const d = el('article', { id: `p-${p.id}`, 'data-id': p.id }), posti = new Map();
  if (p.tipo === 'pdf') return { d, posti };
  impagina(d, p, trova);
  for (const s of p.segni) if (s.ancora) { const r = ritrova(mappa(d).testo, s.ancora); if (r) posti.set(s.id, r); }
  return { d, posti };
}

function riquadro(s, cita) {
  const b = el('div', { class: `innesto${s.dialogo.length ? '' : ' di-nota'}` }, el('p.capo', {}, s.dialogo.length ? t('Spiegazione') : t('Nota')), cita && el('p.cita', {}, cita));
  if (s.nota?.trim()) b.append(...rendi(s.nota));
  s.dialogo.forEach((x, i) => { if (x.ruolo === 'claude') b.append(...rendi(testoDi(x))); else if (i || !eSpiega(x.testo)) b.append(el('p', {}, el('strong', {}, x.testo))); });
  return b;
}
const citazione = s => (s.pagina ? `Slide ${s.pagina}${s.ancora ? ': ' : ''}` : '') + (s.ancora && s.ancora.testo !== '\uFFFC' ? `«${s.ancora.testo.replaceAll('\uFFFC', '…').trim()}»` : '');

function vesti(p, note, tutte) {
  const { d, posti } = prepara(p), segni = p.segni.filter(s => !muto(s)).sort(ordine(posti));
  if (note === 'solo' || p.tipo === 'pdf') {
    const citati = new Map(segni.map(s => [s.id, posti.has(s.id) ? leggibile(d, posti.get(s.id).ini, posti.get(s.id).fine) : '']));
    d.replaceChildren(...segni.map(s => scritte(s) ? riquadro(s, s.pagina || !citati.get(s.id) ? citazione(s) : null) : el('p', {}, el('mark', { class: `c-${s.colore}` }, ...(citati.get(s.id) ? [] : [citazione(s)])))));
    // Il passaggio citato si impagina, così le formule restano formule.
    segni.forEach((s, i) => { const c = citati.get(s.id); if (!c) return; const q = el('div', {}, ...rendi(c)); if (scritte(s)) d.children[i].firstChild.after(el('blockquote', {}, ...q.childNodes)); else d.children[i].firstChild.append(...[...q.childNodes].flatMap(n => [...n.childNodes])); });
  } else {
    for (const s of p.segni.filter(s => s.formula && posti.has(s.id))) aggiusta(d, s, posti.get(s.id));
    if (note) {
      const dopo = new Map();
      for (const s of segni) {
        const r = posti.get(s.id);
        let ultimo = null;
        if (r) {
          const colora = n => { if (s.colore) n.classList.add(`c-${s.colore}`); if (scritte(s)) n.classList.add('con-nota'); ultimo = n; };
          avvolgi(d, r.ini, r.fine, () => { const m = el('mark'); colora(m); return m; }, colora);
          // Lo stesso segno può toccare più pezzi: il riquadro va dopo l'ultimo.
        }
        if (!scritte(s)) continue;
        let b = ultimo;
        while (b && b.parentNode !== d) b = b.parentNode;
        if (b) { (dopo.get(b) ?? b).after(dopo.set(b, riquadro(s)).get(b)); } else d.append(riquadro(s, citazione(s)));
      }
    }
  }
  d.prepend(el('h1', {}, p.titolo.trim()));
  d.querySelectorAll('.via').forEach(n => n.remove());
  d.querySelectorAll('sub[data-t]').forEach(n => { n.textContent = n.dataset.t; });
  for (const b of d.querySelectorAll('.sottopagina')) {
    const qui = b.dataset.pagina && tutte.some(x => x.id === b.dataset.pagina && x.tipo !== 'pdf'), nome = b.querySelector('span').textContent.trim();
    b.replaceWith(el('p.sottopagina', {}, qui && tutte.length > 1 ? el('a', { href: `#p-${b.dataset.pagina}` }, nome) : nome));
  }
  for (const a of d.querySelectorAll('a')) {
    if (a.dataset.pagina) { if (tutte.some(x => x.id === a.dataset.pagina)) a.setAttribute('href', `#p-${a.dataset.pagina}`); else a.replaceWith(...a.childNodes); }
    else if (a.dataset.file) a.replaceWith(...a.childNodes);
  }
  return d;
}

/** Il foglio di ripasso come una pagina qualsiasi, senza i tasti che riportano al testo. */
function vestiRipasso(p) {
  const { testa, parti } = componi(pulito(p.ripasso.testo));
  return el('article.ripasso', { id: `p-${p.id}` }, el('h1', {}, p.titolo.trim()), ...testa, ...parti.flatMap(x => [el('h2', {}, ...x.titolo), ...x.punti]));
}

function aggiusta(d, s, r) {
  const { pezzi } = mappa(d), sue = pezzi.filter(x => x.fine > r.ini && x.ini < r.fine);
  const nuova = el('div', { html: formula(s.formula, !!s.grande || sue[0]?.nodo.matches?.('.mate.blocco')) }).firstElementChild;
  // Il testo di prima resta contato come era, così le altre note non si spostano.
  nuova.dataset.testo = mappa(d).testo.slice(r.ini, r.fine);
  if (sue.length === 1 && sue[0].atomo) return sue[0].nodo.replaceWith(nuova);
  let messa = false;
  avvolgi(d, r.ini, r.fine, () => el('span.tolta'), n => n.classList.add('tolta'));
  for (const n of d.querySelectorAll('.tolta')) { if (messa) n.remove(); else { n.replaceWith(nuova); messa = true; } }
}

// ── Pagina web, usata anche per il PDF ──────────────────────

const inDati = async indirizzo => {
  const r = await fetch(indirizzo);
  if (!r.ok) return null;
  const b = await r.blob();
  return new Promise(fatto => { const f = new FileReader(); f.onload = () => fatto(f.result); f.onerror = () => fatto(null); f.readAsDataURL(b); });
};

async function paginaWeb(articoli, titolo) {
  let stile = await (await fetch('/esporta.css')).text();
  if (articoli.some(a => a.querySelector('.katex'))) {
    let k = await (await fetch('/lib/katex/katex.min.css')).text();
    const usati = [...new Set(k.match(/fonts\/[\w-]+\.woff2/g))], pronti = new Map(await Promise.all(usati.map(async f => [f, await inDati(`/lib/katex/${f}`)])));
    k = k.replace(/src:url\((fonts\/[\w-]+\.woff2)\) format\("woff2"\)[^;}]*/g, (_, f) => `src:url(${pronti.get(f)}) format("woff2")`);
    stile = `${k}\n${stile}`;
  }
  for (const a of articoli) for (const i of a.querySelectorAll('img')) if (!/^(https|data):/.test(i.getAttribute('src'))) { const d = await inDati(i.getAttribute('src')); if (d) i.src = d; else i.remove(); }
  // Fuori da Leggio servono solo il testo e il suo aspetto.
  for (const a of articoli) for (const n of a.querySelectorAll('*')) for (const { name } of [...n.attributes]) if (/^data-(?!emo)|^draggable$/.test(name)) n.removeAttribute(name);
  const sicuro = s => s.replace(/[&<>"]/g, c => `&#${c.charCodeAt(0)};`);
  return `<!DOCTYPE html>\n<html lang="${lingua}">\n<head>\n<meta charset="utf-8">\n<meta name="viewport" content="width=device-width, initial-scale=1">\n<title>${sicuro(titolo)}</title>\n<style>\n${stile}\n</style>\n</head>\n<body>\n${articoli.map(a => a.outerHTML).join('\n')}\n</body>\n</html>\n`;
}

// ── Markdown ────────────────────────────────────────────────

/** I disegni dentro una nota, fuori da Leggio: file in `file`, se si può scriverne, altrimenti solo di che cosa parlano. */
function fuoriDisegni(testo, file) {
  if (!haDisegni(testo)) return testo;
  return sostituisci(testo, codice => {
    const d = finito(codice);
    if (!d) return '';
    if (!file) return `\n\n[${t('disegno')}: ${d.didascalia}]\n\n`;
    const nome = `file/${t('disegno')}-${file.length + 1}.svg`;
    file.push({ nome, testo: d.codice });
    return `\n\n![${d.didascalia}](${nome})\n\n`;
  }).replace(/\n{3,}/g, '\n\n').trim();
}

/** Una nota in Markdown, con sopra il passaggio a cui si riferisce. In `file` finiscono i suoi disegni. */
export function notaInMarkdown(s, passaggio, file) {
  const cita = passaggio ?? (s.ancora && s.ancora.testo !== '\uFFFC' ? s.ancora.testo.replaceAll('\uFFFC', '…') : '');
  return [cita && `> ${cita.replace(/\n/g, '\n> ')}`, s.pagina && !cita && `**Slide ${s.pagina}**`, s.nota?.trim(), ...s.dialogo.map((d, i) => d.ruolo === 'claude' ? fuoriDisegni(testoDi(d), file) : i || !eSpiega(d.testo) ? `**${d.testo}**` : '')].filter(Boolean).join('\n\n');
}

function noteInMarkdown(p, file) {
  const { d, posti } = prepara(p);
  return p.segni.filter(s => !muto(s)).sort(ordine(posti)).map(s => notaInMarkdown(s, posti.has(s.id) ? leggibile(d, posti.get(s.id).ini, posti.get(s.id).fine) : undefined, file)).join('\n\n---\n\n');
}

/** Cambia le destinazioni dei collegamenti. Come in Libreria.swift, ammette parentesi annidate. */
function cambiaLink(md, f) {
  return md.replace(/\]\(((?:[^()\n]|\((?:[^()\n]|\([^()\n]*\))*\))*)\)/g, (tutto, dove) => {
    let chiaro = dove.trim().replace(/^<(.*)>$/, '$1');
    try { chiaro = decodeURIComponent(chiaro); } catch { /* resta com'è */ }
    const nuovo = f(chiaro.normalize('NFC'));
    return nuovo ? `](${nuovo.split('/').map(encodeURIComponent).join('/').replace(/[()]/g, c => c === '(' ? '%28' : '%29')})` : tutto;
  });
}

async function markdown(pagine, note, nome) {
  const pulito = s => s.trim().replace(/[/:\\]/g, '-').slice(0, 90), usati = new Set(), nomi = new Map();
  for (const p of pagine) {
    // Con l'identificativo di Notion nel nome, reimportando si ritrova la stessa pagina.
    let n = pulito(p.titolo) + (/^[0-9a-f]{32}$/.test(p.id) ? ` ${p.id}` : ''), i = 1;
    while (usati.has(n.toLowerCase())) n = `${pulito(p.titolo)} ${++i}`;
    usati.add(n.toLowerCase());
    nomi.set(p.id, n);
  }
  const file = [], disegni = [];
  for (const p of pagine) {
    const suo = nomi.get(p.id), sue = note ? noteInMarkdown(p, disegni) : '';
    if (p.tipo === 'pdf') {
      if (note !== 'solo') file.push({ nome: `${suo}.pdf`, da: `/pagine/${p.id}/${p.file}` });
      if (sue) file.push({ nome: `${suo} - ${t('note')}.md`, testo: `# ${p.titolo.trim()}: ${t('note')}\n\n${sue}\n` });
      continue;
    }
    const allegati = [];
    const testo = note === 'solo' ? `# ${p.titolo.trim()}: ${t('note')}` : cambiaLink(p.md.trimEnd(), dove => {
      const l = p.legami[dove];
      if (l?.file) { allegati.push({ nome: `file/${p.id.slice(0, 8)}/${l.file}`, da: `/pagine/${p.id}/${l.file}` }); return allegati.at(-1).nome; }
      if (!l?.pagina || !nomi.has(l.pagina)) return null;
      return `${nomi.get(l.pagina)}${trova(l.pagina)?.tipo === 'pdf' ? '.pdf' : '.md'}`;
    });
    file.push({ nome: `${suo}.md`, testo: `${testo}${sue ? `${note === 'solo' ? '' : `\n\n---\n\n## ${t('Le mie note')}`}\n\n${sue}` : ''}\n` }, ...allegati);
  }
  file.push(...disegni);
  return chiama('esporta', { nome, est: file.length === 1 ? 'md' : 'zip', file });
}

// ── Anki ────────────────────────────────────────────────────

function anki(pagine) {
  // Anki compone le formule da \(…\) e \[…\].
  const inHTML = testo => {
    const d = el('div', {}, ...rendi(testo));
    for (const m of d.querySelectorAll('.mate')) m.replaceWith(m.matches('.blocco') ? `\\[${m.dataset.tex}\\]` : `\\(${m.dataset.tex}\\)`);
    for (const a of d.querySelectorAll('[data-fuori]')) a.removeAttribute('data-fuori');
    return d.innerHTML.replace(/[\t\n]+/g, ' ').trim();
  };
  const carte = pagine.flatMap(p => {
    const { d, posti } = prepara(p);
    return p.segni.filter(s => !muto(s) && scritte(s)).sort(ordine(posti)).map(s => {
      const passaggio = posti.has(s.id) ? leggibile(d, posti.get(s.id).ini, posti.get(s.id).fine) : citazione(s), domande = s.dialogo.filter((x, i) => x.ruolo === 'tu' && !eSpiega(x.testo)).map(x => x.testo);
      const davanti = [passaggio.replace('[figura]', '').trim(), ...domande].filter(Boolean).join('\n\n') || p.titolo.trim();
      const dietro = [s.nota?.trim(), ...s.dialogo.filter(x => x.ruolo === 'claude').map(testoDi)].filter(Boolean).join('\n\n');
      return [inHTML(davanti), inHTML(dietro), `Leggio ${p.titolo.trim().replace(/\s+/g, '-')}`].join('\t');
    });
  });
  return `#separator:tab\n#html:true\n#tags column:3\n${carte.join('\n')}\n`;
}
