// Leggio nel browser di un tablet: richieste e avvisi passano dal server acceso sul Mac (Sorgenti/Server.swift).
import { $, el, idNuovo, ricevi } from './ponte.js';
import { t } from './lingua.js';

const cliente = idNuovo();
let codiceInAttesa = null;

/** Quello che il browser sa fare da solo. */
const qui = {
  copia({ testo }) {
    // In http navigator.clipboard non c'è: si copia da un campo invisibile.
    const campo = el('textarea', { style: 'position:fixed;opacity:0', readonly: true });
    campo.value = testo;
    document.body.append(campo);
    campo.select();
    document.execCommand('copy');
    campo.remove();
  },
  schermoIntero: () => document.fullscreenElement ? document.exitFullscreen() : document.documentElement.requestFullscreen?.(),
  apriLink: ({ url }) => { if (/^(https?|mailto):/i.test(url)) window.open(url, '_blank', 'noopener'); },
  apriFile: ({ id, file }) => { window.open(`/pagine/${id}/${encodeURIComponent(file)}`, '_blank', 'noopener'); },
  trascinaFinestra() {}, ingrandisciFinestra() {},
};

export async function chiama(azione, dati) {
  if (qui[azione]) return qui[azione](dati);
  const corpo = JSON.stringify({ ...dati, azione, cliente });
  for (;;) {
    let r;
    // keepalive: una nota scritta un attimo prima di chiudere la scheda parte lo stesso.
    try { r = await fetch('/ponte', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: corpo, keepalive: corpo.length < 50000 }); } catch {
      throw Object.assign(new Error(t('il Mac non risponde. Controlla che sia acceso, con Leggio aperto e l’accesso dal tablet attivo.')), { lontano: true });
    }
    if (r.status === 401) { await entra(); continue; }
    const { valore, errore } = await r.json().catch(() => ({ errore: t('il Mac ha risposto in modo strano ({0}).', r.status) }));
    if (errore) throw new Error(errore);
    collega();
    return valore;
  }
}

// ── Il codice ───────────────────────────────────────────────

async function prova(codice) {
  const r = await fetch('/accedi', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ codice }) });
  if (!r.ok) throw new Error((await r.json().catch(() => ({}))).errore ?? t('Non riesco a entrare. Riprova.'));
}

/** Il QR porta il codice dopo #: si legge una volta e si toglie dall'indirizzo. */
const dalQR = new URLSearchParams(location.hash.slice(1)).get('codice');
if (dalQR) history.replaceState(null, '', location.pathname);

const entra = () => codiceInAttesa ??= (async () => {
  if (dalQR && !entra.usato) {
    entra.usato = true;
    try { return await prova(dalQR); } catch { /* codice vecchio: lo si chiede */ }
  }
  const A = $('#accesso');
  await new Promise(fatto => {
    const campo = el('input', { type: 'text', autocomplete: 'off', autocapitalize: 'characters', autocorrect: 'off', spellcheck: 'false', maxlength: '12', placeholder: 'XXXX-XXXX', 'aria-label': t('Codice') });
    const guasto = el('p.guasto', { role: 'alert' });
    A.replaceChildren(el('form', { onsubmit: async e => {
      e.preventDefault();
      guasto.textContent = '';
      try { await prova(campo.value); A.hidden = true; fatto(); } catch (x) { guasto.textContent = x.message; campo.select(); }
    } }, el('h1', {}, 'Leggio'), el('p', {}, t('Scrivi il codice che vedi sul Mac, in File → Leggi dal tablet.')), campo, el('button.primario', { type: 'submit' }, t('Entra')), guasto));
    A.hidden = false;
    campo.focus();
  });
})().finally(() => { codiceInAttesa = null; });

// ── Gli avvisi dal Mac ──────────────────────────────────────

let flusso = null, istanza = null, ultimo = 0, riprova;

function collega() {
  if (flusso && flusso.readyState !== EventSource.CLOSED) return;
  clearTimeout(riprova);
  flusso = new EventSource(`/eventi?cliente=${cliente}&da=${ultimo}`);
  flusso.onmessage = m => {
    if (m.lastEventId) ultimo = +m.lastEventId;
    const { evento, dati } = JSON.parse(m.data);
    if (evento === 'benvenuto') {
      // Leggio sul Mac è ripartito: quello che stava facendo per noi è perso, si ricomincia da capo.
      const altra = istanza && istanza !== dati;
      istanza = dati;
      ricevi('collegato', altra);
    } else ricevi(evento, dati);
  };
  flusso.onerror = () => {
    ricevi('scollegato-rete');
    if (flusso.readyState === EventSource.CLOSED) riprova = setTimeout(collega, 4000);
  };
}
document.addEventListener('visibilitychange', () => { if (!document.hidden && flusso) collega(); });
