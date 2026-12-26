// La lente: figure, tabelle e formule in grande, e il banco dove si aggiusta una formula, a mano o con Claude.
import { $, el, icona, avvisa, sulTablet } from './ponte.js';
import { t } from './lingua.js';
import { app } from './stato.js';
import { formula, difetto, nuda } from './testo.js';
import { daNodo } from './ancora.js';
import { bloccoDi } from './lettore.js';
import { segno, nuovo, mostra, chiediSu, tieniFormula, rimettiFormula } from './segni.js';
import { sistemaFormula, pronto } from './claude.js';
import { contestoDi } from './contesto.js';
import { modifica } from './scrivi.js';

const Z = $('#lente'), T = $('#testo'), M = $('#aggiusta');
let ferma = null;

export const aperta = () => !Z.hidden;
export function chiudi() {
  ferma?.();
  ferma = null;
  Z.hidden = true;
  Z.replaceChildren();
}
Z.addEventListener('click', e => { if (!e.target.closest('.tabella, .mate, button') && !Z.querySelector('.banco')) chiudi(); });

const segnoDi = nodo => { const n = nodo.closest('[data-segno]'); return n && segno(n.dataset.segno); };
const rotta = nodo => !!nodo.querySelector('.errore');
/** Le formule nelle spiegazioni inserite nel testo non sono negli appunti: si ingrandiscono e basta. */
const negliAppunti = nodo => T.contains(nodo) && !nodo.closest('.innesto');

/** La formula riempie lo spazio che ha, senza diventare enorme quando è corta. */
function ingrandisci(dove) {
  const m = dove.querySelector('.mate');
  if (!m) return;
  m.style.fontSize = '16px';
  m.style.fontSize = `${Math.min(44, 16 * dove.clientWidth * .94 / m.scrollWidth, 16 * dove.clientHeight * .92 / m.scrollHeight)}px`;
}

export function apri(nodo) {
  const cosa = nodo.matches('img') ? 'figura' : nodo.matches('.mate') ? 'formula' : null;
  const sua = negliAppunti(nodo);
  if (cosa === 'formula' && sua && rotta(nodo)) return aggiusta({ nodo }, true);
  const didascalia = nodo.closest('figure')?.querySelector('figcaption')?.textContent ?? '';
  const oggetto = el('div.oggetto', cosa === 'formula' ? { html: formula(nodo.dataset.tex, true) } : {}, cosa === 'formula' ? [] : nodo.cloneNode(true));
  Z.replaceChildren(oggetto, el('div.riga', {}, didascalia && el('span', {}, didascalia),
    cosa && sua && app.haClaude && el('button', { onclick: () => {
      if (!pronto()) return chiudi();
      const s = segnoDi(nodo) ?? nuovo({ ancora: daNodo(T, nodo) });
      chiudi();
      s.dialogo.length ? mostra(s) : chiediSu(s, cosa === 'figura' ? t('Spiegami questa figura.') : t('Spiegami questa formula.'));
    } }, icona('claude'), cosa === 'figura' ? t('Spiega la figura') : t('Spiega la formula')),
    cosa === 'formula' && sua && el('button', { onclick: () => aggiusta({ nodo }) }, icona('formula'), t('Aggiusta')),
    nodo.matches('.disegnato > .disegno') && sua && el('button', { onclick: () => { chiudi(); modifica({ blocco: bloccoDi(nodo) }); } }, icona('disegna'), t('Cambia il disegno'))));
  Z.hidden = false;
  ingrandisci(oggetto);
}

/**
 * Apre il banco su una formula già composta ({nodo}) o su un pezzo di testo selezionato ({ancora, testo, blocco, grande}).
 * Con `subito` parte Claude senza aspettare.
 */
export function aggiusta({ nodo, ancora, testo, blocco, grande }, subito) {
  chiudi();
  const s = nodo && segnoDi(nodo), prima = nodo ? nodo.dataset.tex : testo, contesto = contestoDi(blocco ?? bloccoDi(nodo));
  const dove = s ? { segno: s } : { ancora: ancora ?? daNodo(T, nodo), grande };
  const pagina = app.pagina;

  const vista = el('div.oggetto'), stato = el('p.stato', { role: 'status' });
  const campo = el('textarea', { rows: 2, spellcheck: 'false', autocapitalize: 'off', autocorrect: 'off', 'aria-label': t('Formula in LaTeX') });
  campo.value = prima;
  const usa = el('button.primario', { onclick: () => {
    const tex = nuda(campo.value);
    chiudi();
    if (app.pagina === pagina) tieniFormula(dove, tex);
  } }, t('Usa questa'));
  const chiedi = app.haClaude && el('button.pillola.con-claude', { onclick: () => ferma ? smetti() : conClaude() });

  const anteprima = () => {
    const guasto = difetto(campo.value);
    usa.disabled = !!guasto || (nuda(campo.value) === prima && !!nodo);
    vista.classList.toggle('vecchia', !!guasto);
    if (!guasto) { vista.innerHTML = formula(campo.value, true); ingrandisci(vista); } else if (!vista.childNodes.length) vista.append(el('code', {}, prima));
    return guasto;
  };
  const di = (frase, tipo = '') => { stato.textContent = frase; stato.className = `stato ${tipo}`; };
  const aspetta = si => {
    campo.readOnly = si;
    chiedi?.replaceChildren(icona(si ? 'ferma' : 'claude'), si ? t('Ferma') : t('Aggiusta con Claude'));
    Z.classList.toggle('al-lavoro', si);
  };
  const smetti = () => { const f = ferma; ferma = null; f?.(); aspetta(false); di(''); };

  function conClaude(riprova) {
    if (!pronto()) return chiudi();
    aspetta(true);
    usa.disabled = true;
    di(riprova ? t('Ancora non si compone: Claude ci riprova') : t('Claude la sta sistemando'), 'attende');
    const questa = ferma = sistemaFormula({ tex: campo.value, contesto, difetto: difetto(campo.value) }, (errore, risposta) => {
      if (ferma !== questa) return;   // chiuso o fermato nel frattempo
      ferma = null;
      aspetta(false);
      const nuova = nuda(risposta.replace(/^\s*```\w*\n?|\n?```\s*$/g, ''));
      if (!nuova) { anteprima(); return di(errore ?? t('Claude non ha risposto. Riprova.'), 'guasto'); }
      const uguale = nuova === nuda(campo.value);
      campo.value = nuova;
      const guasto = anteprima();
      if (guasto && !riprova) return conClaude(true);
      if (guasto) di(t('Claude non ci è riuscito. Puoi correggerla qui a mano: {0}', guasto), 'guasto');
      else di(uguale ? t('Per Claude è già scritta bene. Se vedi un errore, correggila qui a mano.') : t('Ecco come l’ha sistemata. Controllala, poi usala.'));
    });
  }

  campo.addEventListener('input', () => { const guasto = anteprima(); di(guasto ? t('Così non si compone: {0}', guasto) : '', 'guasto'); });
  campo.addEventListener('keydown', e => { if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) { e.preventDefault(); if (!usa.disabled) usa.click(); } });

  Z.replaceChildren(vista, el('div.banco', {}, campo, stato, el('div.azioni', {}, chiedi,
    s?.formula && el('button.pillola', { title: t('Torna alla formula che c’è negli appunti'), onclick: () => { chiudi(); rimettiFormula(s); } }, t('Rimetti com’era')),
    el('span.spinta'), el('button.pillola', { onclick: chiudi }, t('Annulla|chiudi')), usa)));
  Z.hidden = false;
  aspetta(false);
  const guasto = anteprima();
  if (subito && app.haClaude && (!app.claude || app.claude.dentro)) conClaude();
  else {
    if (guasto) di(t('Adesso non si compone: {0}', guasto), 'guasto');
    if (!sulTablet) campo.focus();   // sul tablet si aprirebbe la tastiera sopra la formula
  }
}

// ── Il tasto che compare passando sopra una formula ─────────

let sotto = null;
const togli = () => { sotto = null; M.hidden = true; };
M.addEventListener('click', () => { const n = sotto; togli(); if (n?.isConnected) aggiusta({ nodo: n }); });
$('#lettore').addEventListener('scroll', togli, { passive: true });
document.addEventListener('pointerdown', e => { if (!M.contains(e.target)) togli(); });
// Vale per il mouse e per la penna tenuta sospesa, non per il dito.
document.addEventListener('pointerover', e => {
  if (M.contains(e.target)) return;
  const n = e.target.closest?.('#testo .mate.blocco');
  if (n === sotto) return;
  if (!n || rotta(n) || !negliAppunti(n) || e.buttons || e.pointerType === 'touch') return togli();
  sotto = n;
  M.hidden = false;
  const r = n.getBoundingClientRect();
  M.style.left = `${r.right - M.offsetWidth - 6}px`;
  M.style.top = `${r.top - M.offsetHeight / 2}px`;
});
