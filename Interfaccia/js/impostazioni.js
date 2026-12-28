// Le Impostazioni (⌘,). Quello che vale per tutti gli schermi sta in `app.impostazioni`, l'aspetto in `app.preferenze`.
import { $, el, icona, chiama, quando, avvisa, sulTablet } from './ponte.js';
import { t, lingua, nomeLingua } from './lingua.js';
import { app, cambiaImpostazioni, salvaPreferenze } from './stato.js';
import * as tempo from './tempo.js';
import { MISURE } from './contesto.js';
import { schede } from './segni.js';

const Q = $('#impostazioni'), I = app.impostazioni, P = app.preferenze;
let sezione = 'generale', lingue = [], traduzione = null, attesa = 0, suAspetto = () => {}, suCambio = () => {}, fai = () => {};
/** `aspetto()` rifà la pagina, `cambio()` aggiorna quello che dipende dalle impostazioni, `comando(nome)` esegue un comando dell'app. */
export const collega = (aspetto, cambio, comando) => { suAspetto = aspetto; suCambio = cambio; fai = comando; };
export const lingueApp = l => { lingue = l; };

export const aperte = () => !Q.hidden;
export function chiudi() { Q.hidden = true; clearInterval(attesa); attesa = 0; }
Q.addEventListener('mousedown', e => { if (e.target === Q) chiudi(); });

export function apri(quale) {
  if (quale) sezione = quale;
  Q.hidden = false;
  disegna();
  if (sezione === 'claude') controlla();
}

async function cambia(nuove) {
  try {
    const codice = await cambiaImpostazioni(nuove);
    // I testi si scelgono all'avvio: cambiata la lingua si riparte, e si resta dov'eri.
    if (codice !== lingua) { sessionStorage.setItem('leggio-impostazioni', sezione); await window.Leggio.salvaTutto(); return location.reload(); }
  } catch (e) { return avvisa(e.message); }
  suCambio();
  disegna();
}

// ── Pezzi ───────────────────────────────────────────────────

const riga = (nome, comando, spiega) => el('div.r', {}, el('div.di', {}, nome, spiega && el('small', {}, spiega)), comando);
const scelta = (voci, ora, poi, nome) => el('div.scelta', { role: 'group', 'aria-label': nome }, voci.map(([v, n]) => el('button', { 'aria-pressed': String(v === ora), onclick: () => poi(v) }, n)));
const menu = (voci, ora, poi, nome) => {
  const s = el('select', { 'aria-label': nome, onchange: e => poi(e.target.value) }, voci.map(([v, n]) => el('option', { value: v }, n)));
  s.value = ora;
  return el('span.menu', {}, s, icona('avanti'));
};
const interruttore = (acceso, poi, nome) => el('button.interruttore', { role: 'switch', 'aria-checked': String(!!acceso), 'aria-label': nome, onclick: () => poi(!acceso) });
const bottone = (nome, onclick, ic) => el('button.pillola', { onclick }, ic && icona(ic), nome);

/** Dimensione, carattere e tema: li usa anche il riquadro Aa. */
export function righeAspetto(poi) {
  const metti = chiave => v => { P[chiave] = v; suAspetto(); poi(); };
  return [
    riga(t('Dimensione'), el('div.passo', {}, el('button.icona', { 'data-comando': 'meno', 'aria-label': t('Più piccolo') }, 'A−'), `${P.corpo}`, el('button.icona', { 'data-comando': 'piu', 'aria-label': t('Più grande') }, 'A+'))),
    riga(t('Carattere'), scelta(sulTablet ? [['serif', t('Con grazie')], ['sans', t('Senza')]] : [['serif', 'New York'], ['charter', 'Charter'], ['sans', 'SF']], P.carattere, metti('carattere'), t('Carattere'))),
    riga(t('Tema'), scelta([['auto', t('Auto')], ['chiaro', t('Chiaro')], ['scuro', t('Scuro')]], P.tema, metti('tema'), t('Tema'))),
  ];
}
export const rigaModello = poi => riga(t('Modello'), scelta([['opus', 'Opus'], ['sonnet', 'Sonnet'], ['haiku', 'Haiku']], P.modello, v => { P.modello = v; salvaPreferenze(); poi(); }, t('Modello')));

// ── Le sezioni ──────────────────────────────────────────────

const sezioni = {
  generale: [t('Generale'), 'ingranaggio', () => [
    riga(t('Lingua'), menu([['sistema', t('Come il Mac')], ...lingue.map(l => [l.codice, l.nome])], I.lingua, v => cambia({ lingua: v }), t('Lingua'))),
    riga(t('Quando apro Leggio'), menu([['qui', t('Torna dove ero rimasto')], ['segnalibro', t('Vai al segnalibro')], ['inizio', t('Parti dall’inizio della pagina')]], I.riapri, v => cambia({ riapri: v }), t('Quando apro Leggio')),
      t('Il punto di lettura si salva da solo ed è lo stesso su Mac e tablet. Per il segnalibro c’è il nastro in alto.')),
    riga(t('Mostra quanto manca'), interruttore(I.tempo, v => cambia({ tempo: v }), t('Mostra quanto manca')), t('Si nasconde anche con un clic sulla stima, in basso. Leggio continua a contare.')),
    riga(t('Ritmo di lettura'), bottone(t('Azzera'), () => { tempo.azzeraRitmo(); avvisa(t('Fatto: la stima riparte dal ritmo medio.')); }), t('La stima si regola sul tuo ritmo. Azzeralo se lo usa qualcun altro.')),
  ]],
  aspetto: [t('Aspetto'), 'due', () => [
    ...righeAspetto(disegna),
    !sulTablet && riga(t('Colonne'), scelta([['auto', t('Auto')], ['1', '1'], ['2', '2'], ['3', '3']], P.colonne, v => { P.colonne = v; suAspetto(); disegna(); }, t('Colonne')), t('Con una sola colonna il testo scorre, con due o tre si sfoglia.')),
    el('p.nota-sezione', {}, sulTablet ? t('Queste scelte valgono per i tablet. Il Mac ha le sue.') : t('Queste scelte valgono per il Mac. Il tablet ha le sue.')),
  ]],
  traduzione: [t('Traduzione'), 'traduci', () => {
    const codici = (traduzione?.lingue ?? ['it', 'en', 'fr', 'de', 'es']).map(c => [c, maiuscola(nomeLingua(c))]).sort((a, b) => a[1].localeCompare(b[1], lingua));
    const arrivo = I.traduciIn === 'app' ? lingua : I.traduciIn, metti = async v => { await cambia(v); leggiLingue(); };
    if (!traduzione) leggiLingue();
    const stato = traduzione?.stato;
    return [
      riga(t('Traduci in'), menu([['app', t('Lingua dell’app ({0})', nomeLingua(lingua))], ...codici], I.traduciIn, v => metti({ traduciIn: v }), t('Traduci in'))),
      riga(t('I miei appunti sono di solito in'), menu(codici, I.altraLingua, v => metti({ altraLingua: v }), t('I miei appunti sono di solito in')), t('Un testo che è già in {0} viene tradotto in questa.', nomeLingua(arrivo))),
      stato && el('div.stato-riga', { class: `stato-riga ${stato === 'pronta' ? 'bene' : ''}` }, icona(stato === 'pronta' ? 'fatto' : 'info'), el('div', {},
        { pronta: t('Pronta: la fa il Mac, senza Internet.'), 'da scaricare': t('Per tradurre senza Internet manca il pacchetto della lingua. Si scarica da Impostazioni di Sistema → Generali → Lingua e Zona → Lingue di traduzione.'),
          uguali: t('Le due lingue sono uguali: quando il testo è già in {0} si traduce in {1}.', nomeLingua(arrivo), nomeLingua(arrivo === 'en' ? 'it' : 'en')), no: t('Il Mac non traduce fra queste due lingue: ci pensa Claude.') }[stato],
        stato === 'da scaricare' && !sulTablet && el('div', {}, bottone(t('Apri Impostazioni di Sistema'), () => chiama('lingueSistema'))))),
      el('p.nota-sezione', {}, t('Con «Più precisa» la rifà Claude, tenendo conto del contesto.')),
    ];
  }],
  claude: ['Claude', 'claude', claude],
  libreria: [t('Libreria'), 'libreria', () => {
    const pdf = app.indice.filter(p => p.tipo === 'pdf').length;
    return [
      riga(t('{0} pagine di appunti, {1} PDF', app.indice.filter(p => p.tipo === 'nota').length, pdf), bottone(t('Mostra nel Finder'), () => chiama('mostraLibreria'))),
      riga(t('Importa'), bottone(t('Scegli…'), () => { chiudi(); fai('importa'); }, 'piu'), t('Notion, PDF, Word, PowerPoint, EPUB, Markdown, pagine web, Jupyter, testo, tabelle CSV, foto. Si possono anche trascinare nella finestra.')),
      riga(t('Esporta'), bottone(t('Scegli…'), () => { chiudi(); fai('esporta'); }, 'esporta'), t('Pagine e note in PDF, Word, pagina web o Markdown, oppure le note come carte per Anki.')),
      riga(t('Copia di sicurezza'), bottone(t('Salva una copia'), () => { chiudi(); fai('copiaSicurezza'); }, 'copia'), t('Un file .leggio con tutti gli appunti e le note. Reimportandolo si aggiunge quello che manca, senza sovrascrivere niente.')),
    ];
  }],
  informazioni: [t('Informazioni'), 'info', () => [
    el('table.tasti', {}, el('tbody', {}, [
      ['→  ←', t('Schermata avanti o indietro')], ['↓  ↑', t('Una colonna alla volta')], ['1 2 3 4', t('Evidenzia il testo selezionato')],
      ['N T S C M', t('Nota, traduci, spiega, chiedi, modifica: sul testo selezionato')], ['⌘E', t('Cambia il testo degli appunti')], ['⌘D', t('Segnalibro')], ['⇧⌘D', t('Vai al segnalibro')],
      ['⌘F', t('Cerca in tutti gli appunti')], ['⌘1  ⌘2', t('Mostra l’indice o le note')], ['⌘O  ⇧⌘E', t('Importa, esporta')],
    ].map(([tasto, cosa]) => el('tr', {}, el('td', {}, el('kbd', {}, tasto)), el('td', {}, cosa))))),
    el('p.nota-sezione', {}, t('Leggio è un progetto libero e indipendente. Per le spiegazioni avvia Claude Code con l’account di chi lo usa; non è un prodotto di Anthropic, né di Notion.')),
    el('p.nota-sezione', {}, t('Usa markdown-it, KaTeX, highlight.js e pdf.js. Le licenze sono nella cartella dell’app, in Interfaccia/lib.')),
  ]],
};
const maiuscola = s => s[0].toLocaleUpperCase(lingua) + s.slice(1);
const soloMac = ['libreria'];

async function leggiLingue() {
  try { traduzione = await chiama('lingueTraduzione'); } catch { traduzione = { lingue: ['it', 'en', 'fr', 'de', 'es'] }; }
  if (aperte() && sezione === 'traduzione') disegna();
}

function disegna() {
  const voci = Object.entries(sezioni).filter(([k]) => !sulTablet || !soloMac.includes(k)), vecchio = Q.querySelector('.contenuto')?.scrollTop ?? 0;
  const contenuto = el('div.contenuto', {}, el('h2', {}, sezioni[sezione][0]), sezioni[sezione][2]());
  Q.replaceChildren(el('div.pannello', { role: 'dialog', 'aria-label': t('Impostazioni') },
    el('nav', {}, voci.map(([k, [nome, ic]]) => el('button', { 'aria-current': String(k === sezione), onclick: () => { sezione = k; Q.querySelector('.contenuto').scrollTop = 0; disegna(); if (k === 'claude') controlla(); } }, icona(ic), nome))),
    contenuto, el('button.icona.chiudi', { title: t('Chiudi'), 'aria-label': t('Chiudi'), onclick: chiudi }, icona('chiudi'))));
  contenuto.scrollTop = vecchio;
  Q.querySelector('[aria-current=true]').scrollIntoView({ block: 'nearest', inline: 'nearest' });   // sul telefono le voci scorrono
}

// ── Claude: ognuno con il suo account ───────────────────────

let conChiave = false, comandoInstalla = '', uscire = '';   // uscire: '' | 'chiedi' | 'esce'

export async function controlla() {
  const prima = app.claude?.dentro;
  try { app.claude = await chiama('claudeStato'); } catch { return; }
  if (app.claude.dentro && attesa) {
    clearInterval(attesa);
    attesa = 0;
    avvisa(t('Claude è collegato: adesso puoi farti spiegare gli appunti.'));
  }
  if (!app.claude.installato && !comandoInstalla && !sulTablet) comandoInstalla = await chiama('claudeComando', { cosa: 'installa' });
  // Chi sta scrivendo la chiave non deve vedersela sparire.
  if (aperte() && sezione === 'claude' && !Q.querySelector('input')?.value && (prima !== app.claude.dentro || !Q.querySelector('.stato-riga'))) disegna();
}

async function nelTerminale(cosa) {
  try { await chiama('claudeTerminale', { cosa }); } catch (e) { return avvisa(e.message); }
  clearInterval(attesa);
  attesa = setInterval(controlla, 3000);
  disegna();
}

function claude() {
  const c = app.claude, acceso = I.claude !== false;
  const piano = c?.piano ? maiuscola(c.piano) : '', aConsumo = c?.metodo === 'chiave' || c?.metodo === 'consumo';
  const stato = !c ? el('div.stato-riga', {}, icona('orologio'), t('Controllo se Claude è collegato…'))
    : c.dentro ? el('div', { class: `stato-riga ${aConsumo ? 'consumo' : 'bene'}` }, icona(aConsumo ? 'info' : 'fatto'), el('div', {},
      c.metodo === 'chiave' ? t('Collegato con una chiave API. Le domande si pagano a consumo.') : aConsumo ? t('Collegato con la Console. Le domande si pagano a consumo, anche se hai un abbonamento.')
        : piano ? t('Collegato con il tuo abbonamento, piano {0}.', piano) : t('Collegato.'),
      c.chiave ? el('div', {}, bottone(t('Togli la chiave da questo Mac'), async () => { await chiama('claudeChiave', { chiave: '' }); app.claude = null; disegna(); controlla(); }))
        : !sulTablet && (uscire ? conferma() : el('div', {}, bottone(aConsumo ? t('Scollega e usa l’abbonamento') : t('Scollega'), () => { uscire = 'chiedi'; disegna(); })))))
    : null;
  if (sulTablet) return [stato ?? el('p', {}, t('Claude non è collegato. Si collega dal Mac, in Leggio → Impostazioni → Claude.')), rigaModello(disegna), rigaRisposte(), rigaContesto()];

  const passo = (n, titolo, ...dentro) => el('div.passo-claude', {}, el('b', {}, n), el('div', {}, el('strong', {}, titolo), ...dentro));
  const accedi = !c || c.dentro ? null : [
    el('p', {}, t('Per spiegazioni e modifiche Leggio usa Claude Code, il programma ufficiale di Anthropic, con il tuo account. Leggio non vede mai la password.')),
    passo(c.installato ? '✓' : '1', c.installato ? t('Claude Code è installato') : t('Installa Claude Code'),
      !c.installato && el('p', {}, t('Si apre il Terminale ed esegue il comando ufficiale:')), !c.installato && el('code.comando', {}, comandoInstalla),
      !c.installato && el('div.azioni', {}, el('button.primario', { onclick: () => nelTerminale('installa') }, t('Installa')), bottone(t('Leggi la guida'), () => chiama('apriLink', { url: 'https://code.claude.com/docs/en/setup' })))),
    passo('2', t('Accedi'), el('p', {}, t('Si apre il Terminale e poi il browser, sulla pagina di Anthropic. Con un abbonamento (Pro, Max, Team…) scegli il primo tasto: con la Console e le chiavi API si paga a parte, a consumo.')),
      c.installato && el('div.azioni', {}, el('button.primario', { onclick: () => nelTerminale('accedi') }, t('Accedi con l’abbonamento')), bottone(t('Accedi con la Console'), () => nelTerminale('accediConsole')),
        bottone(t('Ho una chiave API'), () => { conChiave = !conChiave; disegna(); }))),
    conChiave && c.installato && campoChiave(),
    attesa > 0 && el('p.attesa', {}, icona('claude'), t('Aspetto che tu finisca nel Terminale…')),
  ];
  return [
    riga(t('Usa Claude'), interruttore(acceso, v => cambia({ claude: v }), t('Usa Claude')), t('Spento, Leggio non mostra più i tasti di Claude e non gli manda niente.')),
    ...(!acceso ? [] : [stato, accedi, rigaModello(disegna),
      el('p.nota-sezione', {}, t('Opus spiega meglio. Sonnet e Haiku consumano meno il limite del tuo piano.')), rigaRisposte(),
      rigaContesto(),
      el('p.nota-sezione', {}, t('A Claude arrivano solo il passaggio scelto e questa parte degli appunti, quando glielo chiedi. Può proporre di cambiarli, ma decidi sempre tu con un tasto. Non può aprire file né toccare altro sul Mac.'))]),
  ].flat();
}
const rigaContesto = () => riga(t('Con una frase legge anche'), menu(MISURE(), P.contesto ?? 'sezione', v => { P.contesto = v; salvaPreferenze(); schede(); }, t('Con una frase legge anche')), t('Si parte da qui. Ogni volta puoi cambiarlo nella barretta sul testo selezionato, o in fondo alle note.'));
const rigaRisposte = () => riga(t('Risponde in'), menu([['app', t('Lingua dell’app ({0})', nomeLingua(lingua))], ...['it', 'en', 'fr', 'de', 'es', 'pt'].map(c => [c, maiuscola(nomeLingua(c))])], I.risposte, v => cambia({ risposte: v }), t('Risponde in')));

/** L'accesso è uno solo per tutto il Mac: prima di uscire lo si dice. */
const conferma = () => el('div.conferma', {}, el('p', {}, t('Claude Code esce dall’account su questo Mac, anche nel Terminale. Appunti e note restano. Per fermare solo Leggio basta spegnere «Usa Claude».')),
  el('div.azioni', {}, el('button.primario', { disabled: uscire === 'esce', onclick: scollega }, uscire === 'esce' ? t('Esco…') : t('Sì, scollega')), bottone(t('Annulla|chiudi'), () => { uscire = ''; disegna(); })));

async function scollega() {
  uscire = 'esce';
  disegna();
  let guasto = '';
  try { await chiama('claudeEsci'); } catch (e) { guasto = e.message; }
  uscire = '';
  try { app.claude = await chiama('claudeStato'); } catch { app.claude = null; }
  // Una chiave scritta nelle impostazioni di Claude Code o nel Terminale non se ne va uscendo.
  avvisa(guasto || (app.claude?.dentro ? t('Claude Code è ancora collegato: usa una chiave scritta nelle sue impostazioni.') : t('Claude è scollegato.')));
  if (aperte()) disegna();
}

function campoChiave() {
  const campo = el('input', { type: 'password', placeholder: 'sk-ant-…', autocomplete: 'off', spellcheck: 'false', 'aria-label': t('Chiave API') }), guasto = el('p.guasto', { role: 'alert' });
  return el('form.chiave', { onsubmit: async e => {
    e.preventDefault();
    try { await chiama('claudeChiave', { chiave: campo.value }); campo.value = ''; conChiave = false; app.claude = null; disegna(); controlla(); } catch (x) { guasto.textContent = x.message; }
  } }, el('p', {}, t('La chiave resta nel Portachiavi di questo Mac e serve solo ad avviare Claude Code.')), el('div.azioni', {}, campo, el('button.primario', { type: 'submit' }, t('Salva'))), guasto);
}

quando('impostazioni', async ({ impostazioni, lingua: nuova }) => {
  Object.assign(I, impostazioni);
  if (nuova !== lingua) { await window.Leggio.salvaTutto(); return location.reload(); }
  suCambio();
  if (aperte()) disegna();
});
/** Dopo un cambio di lingua si torna dov'eri. */
export function riprendi() {
  const s = sessionStorage.getItem('leggio-impostazioni');
  sessionStorage.removeItem('leggio-impostazioni');
  if (s) apri(s);
}
