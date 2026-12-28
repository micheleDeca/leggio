// Collegamento con la parte Mac dell'app: Sorgenti/Ponte.swift nella finestra, Sorgenti/Server.swift dal browser di un tablet.
import * as rete from './rete.js';

const finestra = window.webkit?.messageHandlers?.leggio;
export const sulTablet = !finestra;

/**
 * Una copia in cui ogni elenco è solo di chi lo contiene. Per il Mac tutti gli elenchi vuoti sono lo stesso oggetto, e WebKit li consegna così:
 * senza questa copia, quello che si aggiunge al dialogo di una nota comparirebbe in tutte quelle che l'avevano vuoto.
 */
const separati = v => Array.isArray(v) ? v.map(separati)
  : Object.prototype.toString.call(v) === '[object Object]' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, separati(x)])) : v;

export const chiama = (azione, dati = {}) => sulTablet ? rete.chiama(azione, dati)
  : finestra.postMessage({ azione, ...dati }).then(separati, e => { throw new Error(e?.message ?? String(e)); });

/** Un identificativo a caso. crypto.randomUUID non c'è quando la pagina arriva in http. */
export function idNuovo() { return [...crypto.getRandomValues(new Uint8Array(16))].map(b => b.toString(16).padStart(2, '0')).join(''); }

const ascoltatori = {};
export const quando = (evento, fai) => { ascoltatori[evento] = fai; };
export const ricevi = (evento, dati) => ascoltatori[evento]?.(separati(dati));

export const $ = s => document.querySelector(s);

/** Crea un elemento: el('button.pillola', {title: '…', onclick}, figli…) */
export function el(tipo, attributi = {}, ...figli) {
  const [nome, ...classi] = tipo.split('.');
  const e = document.createElement(nome || 'div');
  if (classi.length) e.className = classi.join(' ');
  for (const [k, v] of Object.entries(attributi)) {
    if (v == null || v === false) continue;
    if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
    else if (k === 'html') e.innerHTML = v;
    else if (k in e && typeof v !== 'string') e[k] = v;
    else e.setAttribute(k, v === true ? '' : v);
  }
  e.append(...figli.flat().filter(f => f != null && f !== false));
  return e;
}

export function icona(nome) {
  const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  const u = document.createElementNS('http://www.w3.org/2000/svg', 'use');
  u.setAttribute('href', `#i-${nome}`);
  s.append(u);
  return s;
}

let spegni;
export function avvisa(testo, azione) {
  clearTimeout(spegni);
  const a = $('#avviso');
  a.replaceChildren(testo, ...(azione ? [el('button', { onclick: () => { a.hidden = true; azione.fai(); } }, azione.nome)] : []));
  a.hidden = false;
  spegni = setTimeout(() => { a.hidden = true; }, azione ? 8000 : 4500 + testo.length * 25);
}
