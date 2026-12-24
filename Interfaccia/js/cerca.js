// Cerca in tutti gli appunti, partendo dalla pagina aperta.
import { $, el, chiama } from './ponte.js';
import { t } from './lingua.js';
import { app, trova, foglio } from './stato.js';
import { mappa, intervallo, avvolgi, scarta } from './ancora.js';
import { vaiA } from './lettore.js';
import * as slide from './slide.js';
import { lettere } from './confronto.js';

const C = $('#cerca'), T = $('#testo');
let testi = null, scelto = 0, voci = [], vaiAPagina = () => {};
export const quandoApre = f => { vaiAPagina = f; };
export const aperta = () => !C.hidden;
export const chiudi = () => { C.hidden = true; };

const spoglia = md => md
  .replace(/^# .*\n/, '')
  .replace(/!\[[^\]]*\]\([^\n]*\)/g, ' ')
  .replace(/^.*(\\?\[formula block\\?\]|📎).*$/gm, ' ')
  .replace(/\[([^\]]*)\]\((?:[^()\n]|\([^()\n]*\))*\)/g, '$1')
  .replace(/^\s*\|?[\s:|-]+\|\s*$/gm, ' ')
  .replace(/<\/?[a-z][^>\n]*>/gi, ' ')
  .replace(/^\s*(?:>\s*)+/gm, ' ')
  .replace(/^\s*\|.*\|\s*$/gm, riga => riga.replace(/(^\s*|\s)\|(?=\s|$)(?![^()]*\))/g, ' '))   // non le barre di P(A | B)
  .replace(/^\s*(#{1,4}|[-*]|\d+\.)\s+/gm, ' ')
  .replace(/\*\*|`|(?<!\w)[*_]|[*_](?!\w)/g, '')
  .replace(/\\([^\w\s])/g, '$1')
  .replace(/\s+/g, ' ');

export async function apri() {
  const campo = el('input', { type: 'text', placeholder: t('Cerca negli appunti'), 'aria-label': t('Cerca negli appunti'), spellcheck: 'false' });
  campo.addEventListener('input', () => cerca(campo.value));
  campo.addEventListener('keydown', e => {
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); scegli(scelto + (e.key === 'ArrowDown' ? 1 : -1)); }
    if (e.key === 'Enter') { e.preventDefault(); voci[scelto]?.vai(); }
  });
  C.replaceChildren(el('div.pannello', {}, campo, el('div', { id: 'risultati' })));
  C.hidden = false;
  campo.focus();
  const { note, slide: pdf } = await chiama('testi');
  testi = Object.entries(note).map(([id, md]) => ({ id, testo: spoglia(md) }));
  for (const [id, fogli] of Object.entries(pdf)) testi.push(...fogli.map((f, i) => ({ id, slide: i + 1, testo: f.replace(/\s+/g, ' ') })));
  testi.sort((a, b) => (b.id === app.pagina?.id) - (a.id === app.pagina?.id));
  cerca(campo.value);
}
C.addEventListener('mousedown', e => { if (e.target === C) chiudi(); });

function scegli(n) {
  scelto = Math.max(0, Math.min(voci.length - 1, n));
  voci.forEach((v, i) => v.nodo.classList.toggle('scelto', i === scelto));
  voci[scelto]?.nodo.scrollIntoView({ block: 'nearest' });
}

function cerca(cosa) {
  const q = cosa.trim().toLowerCase(), R = $('#risultati');
  voci = [];
  if (q.length < 2 || !testi) return R.replaceChildren();
  const fuori = [];
  let ultimo = null, quante = 0;
  for (const p of testi) {
    const basso = p.testo.toLowerCase();
    let n = 0;
    for (let i = basso.indexOf(q); i >= 0; i = basso.indexOf(q, i + q.length), n++) {
      quante++;
      if (n >= 12 || voci.length >= 90) continue;
      if (ultimo !== p.id) { ultimo = p.id; fuori.push(el('h5', {}, trova(p.id)?.titolo ?? '')); }
      const da = Math.max(0, i - 48), posto = n;
      const vai = () => { chiudi(); arriva(p, q, posto); };
      const nodo = el('button', { onclick: vai }, p.slide ? `${foglio(p.slide, trova(p.id))}: ` : '', da ? '…' : '', p.testo.slice(da, i), el('b', {}, p.testo.slice(i, i + q.length)), p.testo.slice(i + q.length, i + q.length + 90), '…');
      voci.push({ nodo, vai });
      fuori.push(nodo);
    }
  }
  R.replaceChildren(...(fuori.length ? fuori : [el('p', {}, t('Nessun risultato per «{0}».', cosa.trim()))]));
  if (quante > voci.length) R.append(el('p', {}, t('Mostro {0} risultati su {1}. Aggiungi una parola per restringere.', voci.length, quante)));
  scegli(0);
}

export function pulisci() {
  T.querySelectorAll('mark.trovato').forEach(scarta);
  T.querySelectorAll('.mate.trovato').forEach(n => n.classList.remove('trovato'));
}

/** Porta a una pagina del PDF aperto e accende la frase, anche se nel PDF è scritta con spazi e trattini diversi. */
export async function mostraPasso(n, passo) {
  pulisci();
  const f = T.querySelector(`.foglio[data-n="${n}"]`);
  if (!f) return;
  vaiA(f, { forza: true, subito: true });
  if (!passo) return;
  await slide.disegna(f);
  const strato = f.querySelector('.strato');
  if (!strato) return;
  const { testo } = mappa(strato), posti = [];
  let solo = '';
  // Ogni lettera che conta, con il suo posto nel testo vero.
  [...testo].reduce((i, c) => { const s = lettere(c); for (let k = 0; k < s.length; k++) posti.push(i); solo += s; return i + c.length; }, 0);
  const q = lettere(passo);
  let da = solo.indexOf(q), lungo = q.length;
  if (da < 0 && q.length > 60) { da = solo.indexOf(q.slice(0, 45)); lungo = 45; if (da < 0) da = solo.indexOf(q.slice(-45)); }
  if (da < 0) return;
  avvolgi(strato, posti[da], posti[da + lungo - 1] + 1, () => el('mark.trovato'), x => x.classList.add('trovato'));
  const m = strato.querySelector('.trovato');
  if (m) vaiA(m, { subito: true });
}

async function arriva(p, q, n) {
  if (app.pagina?.id !== p.id) await vaiAPagina(p.id);
  pulisci();
  let radice = T;
  if (p.slide) {
    const f = T.querySelector(`.foglio[data-n="${p.slide}"]`);
    if (!f) return;
    vaiA(f, { forza: true });
    await slide.disegna(f);
    radice = f.querySelector('.strato');
    if (!radice) return;
  }
  const testo = mappa(radice).testo.toLowerCase().replaceAll('\n', ' ');
  let i = -1;
  for (let k = 0; k <= n; k++) { const j = testo.indexOf(q, i + 1); if (j < 0) break; i = j; }
  if (i < 0) return;
  avvolgi(radice, i, i + q.length, () => el('mark.trovato'), n => n.classList.add('trovato'));
  if (!p.slide) vaiA(T.querySelector('.trovato') ?? intervallo(T, i, i + q.length));
}
