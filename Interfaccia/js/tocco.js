// Dita: sul tablet e sul telefono si scorre in verticale e si seleziona tenendo premuto. La penna è in penna.js.
import { $, sulTablet } from './ponte.js';
import * as bolla from './bolla.js';
import * as cerca from './cerca.js';
import * as penna from './penna.js';

const L = $('#lettore');
let conDito = sulTablet;     // l'ultimo tocco non era del mouse
export const colDito = () => conDito;
bolla.colDito(conDito);

document.addEventListener('pointerdown', e => {
  conDito = e.pointerType !== 'mouse';
  // Le maniglie della selezione ci sono solo col dito: con la penna la bolla può stare più vicina.
  bolla.colDito(e.pointerType === 'touch');
  if (!conDito) return;
  if (!e.target.closest('#bolla')) bolla.chiudi();
  if (!e.target.closest('#aspetto, [data-comando=aspetto]')) $('#aspetto').hidden = true;
  if (L.contains(e.target)) cerca.pulisci();
});

// Con le dita non c'è un momento in cui "si lascia il mouse": la bolla compare quando la selezione si ferma.
let attesa;
document.addEventListener('selectionchange', () => {
  if (!conDito) return;
  clearTimeout(attesa);
  attesa = setTimeout(() => { if (!penna.alLavoro() && !getSelection().isCollapsed) bolla.apriSelezione(true); }, 350);
});
