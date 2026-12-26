// La colonna delle note: quanto è larga, e quanto è grande il testo dentro. Dipende dallo schermo, come il resto dell'aspetto.
import { $, el, sulTablet } from './ponte.js';
import { t } from './lingua.js';
import { app, salvaPreferenze } from './stato.js';
import * as bolla from './bolla.js';

const M = $('#margine'), bordo = $('#tira-note'), Q = $('#aspetto-note'), P = app.preferenze;
const STRETTA = 280, TESTO = 380, BARRA = 272, CORPO = 14;   // punti: la colonna più stretta, il posto che resta al testo, la barra laterale, il corpo solito
const CARATTERI = { sans: '', serif: 'Pedici, ui-serif, "New York", Georgia, serif', charter: 'Pedici, Charter, "Iowan Old Style", Georgia, serif' };

/** Mette in pratica le preferenze. I limiti li tiene il foglio di stile: la finestra può restringersi dopo. */
export function applica() {
  const s = document.documentElement.style, metti = (nome, v) => v ? s.setProperty(nome, v) : s.removeProperty(nome);
  metti('--note', P.noteLarghe && `${P.noteLarghe}px`);
  metti('--scala-note', P.noteCorpo && P.noteCorpo !== CORPO && P.noteCorpo / CORPO);
  metti('--carattere-note', CARATTERI[P.noteCarattere]);
}
function cambia(cosa) {
  Object.assign(P, cosa);
  applica();
  document.querySelectorAll('#schede textarea').forEach(c => { if (c.style.height) { c.style.height = 'auto'; c.style.height = `${c.scrollHeight}px`; } });
  salvaPreferenze();
}

// ── Il bordo da trascinare ──────────────────────────────────

const massima = () => innerWidth <= 900 ? innerWidth * .92 : Math.max(372, innerWidth - TESTO - (document.body.classList.contains('con-barra') ? BARRA : 0));
const giusta = n => Math.round(Math.max(STRETTA, Math.min(massima(), n)));
const larga = n => cambia({ noteLarghe: giusta(n) });

bordo.addEventListener('pointerdown', e => {
  if (e.button) return;
  e.preventDefault();
  bolla.chiudi();
  bordo.setPointerCapture(e.pointerId);
  const da = e.clientX, prima = M.offsetWidth;
  let ora = 0;
  // Mentre si trascina si muove solo la colonna: reimpaginare una pagina lunga a ogni passo andrebbe a scatti.
  const muovi = x => {
    if (!ora && Math.abs(x.clientX - da) < 3) return;
    ora = giusta(prima + da - x.clientX);
    M.style.setProperty('--larghe', `${ora}px`);
    M.style.marginLeft = `${prima - ora}px`;
  };
  const lascia = () => {
    document.body.classList.remove('tira');
    bordo.removeEventListener('pointermove', muovi);
    M.style.removeProperty('--larghe');
    M.style.marginLeft = '';
    if (ora) larga(ora);
  };
  document.body.classList.add('tira');
  bordo.addEventListener('pointermove', muovi);
  bordo.addEventListener('lostpointercapture', lascia, { once: true });
});
bordo.addEventListener('dblclick', () => cambia({ noteLarghe: null }));
bordo.addEventListener('keydown', e => {
  const passo = { ArrowLeft: 24, ArrowRight: -24 }[e.key];
  if (!passo) return;
  e.preventDefault();
  e.stopPropagation();   // altrimenti le frecce sfogliano la pagina
  larga(M.offsetWidth + passo);
});

// ── Il riquadro Aa ──────────────────────────────────────────

export const aperto = () => !Q.hidden;
export function chiudi() { Q.hidden = true; $('[data-comando=aspettoNote]').setAttribute('aria-expanded', 'false'); }
export function aspetto(resta) {
  if (aperto() && !resta) return chiudi();
  const corpo = P.noteCorpo ?? CORPO, carattere = P.noteCarattere ?? 'sans', poi = cosa => { cambia(cosa); aspetto(true); };
  const riga = (nome, comando) => el('div.r', {}, el('div.di', {}, nome), comando);
  const passo = (n, nome, segno) => el('button.icona', { 'aria-label': nome, disabled: corpo + n < 11 || corpo + n > 24, onclick: () => poi({ noteCorpo: corpo + n }) }, segno);
  Q.replaceChildren(...[
    riga(t('Dimensione'), el('div.passo', {}, passo(-1, t('Più piccolo'), 'A−'), `${corpo}`, passo(1, t('Più grande'), 'A+'))),
    riga(t('Carattere'), el('div.scelta', { role: 'group', 'aria-label': t('Carattere') }, (sulTablet ? [['sans', t('Senza')], ['serif', t('Con grazie')]] : [['sans', 'SF'], ['serif', 'New York'], ['charter', 'Charter']])
      .map(([v, n]) => el('button', { 'aria-pressed': String(v === carattere), onclick: () => poi({ noteCarattere: v }) }, n)))),
    el('p', {}, t('Vale solo per le note. Per allargarle trascina il bordo della colonna.')),
    (P.noteLarghe || corpo !== CORPO || carattere !== 'sans') && el('button.lega', { onclick: () => poi({ noteLarghe: null, noteCorpo: null, noteCarattere: null }) }, t('Rimetti le misure di partenza'))].filter(Boolean));
  Q.hidden = false;
  const b = $('[data-comando=aspettoNote]'), q = b.getBoundingClientRect();
  b.setAttribute('aria-expanded', 'true');
  Q.style.top = `${q.bottom + 6}px`;
  Q.style.left = `${Math.max(10, q.right - Q.offsetWidth)}px`;
}
