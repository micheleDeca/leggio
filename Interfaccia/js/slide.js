// I PDF: slide affiancate, con il testo selezionabile come negli appunti.
import { $, el, sulTablet } from './ponte.js';
import { t } from './lingua.js';
import { app, foglio, inPagine } from './stato.js';
import { mostraSlide } from './segni.js';

const T = $('#testo'), L = $('#lettore');
let libreria, doc = null, osserva = null, suNumero = () => {};
export const quandoSiChiede = f => { suNumero = f; };

async function carica() {
  if (libreria) return libreria;
  // Nella finestra del Mac i worker non partono: il lavoro si fa qui.
  const [pdfjs, lavoro] = await Promise.all([import('../lib/pdf/pdf.min.mjs'), sulTablet ? null : import('../lib/pdf/pdf.worker.min.mjs')]);
  if (lavoro) globalThis.pdfjsWorker = lavoro;
  pdfjs.GlobalWorkerOptions.workerSrc = '/lib/pdf/pdf.worker.min.mjs';
  return libreria = pdfjs;
}

export function chiudi() {
  osserva?.disconnect();
  doc?.loadingTask.destroy();
  doc = osserva = null;
}

export async function apri(pagina) {
  const pdfjs = await carica();
  const r = await fetch(`/pagine/${pagina.id}/${encodeURIComponent(pagina.file)}`);
  if (!r.ok) throw new Error(t('Il file PDF non è più nella libreria. Importalo di nuovo.'));
  const nuovo = await pdfjs.getDocument({ data: new Uint8Array(await r.arrayBuffer()), cMapUrl: '/lib/pdf/cmaps/', cMapPacked: true,
    standardFontDataUrl: '/lib/pdf/standard_fonts/', wasmUrl: '/lib/pdf/wasm/' }).promise;
  const prima = (await nuovo.getPage(1)).getViewport({ scale: 1 });
  if (app.pagina !== pagina) { nuovo.loadingTask.destroy(); return; }
  pagina.verticale = prima.height > prima.width;
  doc = nuovo;
  T.lang = 'en';
  T.replaceChildren(...Array.from({ length: doc.numPages }, (_, i) => el('div.foglio', {
    'data-n': i + 1, 'data-b': i, 'data-nome': foglio(i + 1), style: `aspect-ratio: ${prima.width} / ${prima.height}`,
  }, el('button.numero', { title: inPagine(pagina) ? t('Chiedi a Claude di spiegare questa pagina') : t('Chiedi a Claude di spiegare questa slide'), onclick: () => suNumero(i + 1) }, `${i + 1}`))));
  osserva = new IntersectionObserver(visti => visti.forEach(v => v.isIntersecting ? disegna(v.target) : libera(v.target)), { root: L, rootMargin: '900px 0px' });
  for (const f of T.children) osserva.observe(f);
}

function libera(f) {
  const c = f.querySelector('canvas');
  if (c) { c.width = 0; c.remove(); }
  delete f.dataset.fatto;
}

/** Chi chiede una slide già in lavorazione aspetta che sia finita. */
const lavori = new WeakMap();
export function disegna(f) {
  const larga = Math.round(f.clientWidth);
  if (!doc || !larga) return Promise.resolve();
  if (f.dataset.fatto !== String(larga)) {
    f.dataset.fatto = larga;
    const mio = doc;
    // Se nel frattempo si è aperto altro, il disegno interrotto non è un errore.
    lavori.set(f, dipingi(f, larga, mio).catch(e => { if (doc === mio) throw e; }));
  }
  return lavori.get(f);
}

async function dipingi(f, larga, mio) {
  const pagina = await mio.getPage(+f.dataset.n);
  const scala = larga / pagina.getViewport({ scale: 1 }).width;
  const vista = pagina.getViewport({ scale: scala });
  f.style.aspectRatio = `${vista.width} / ${vista.height}`;
  f.style.setProperty('--total-scale-factor', scala);
  f.style.setProperty('--scale-factor', scala);
  const denso = Math.min(devicePixelRatio || 1, 2);
  const tela = el('canvas', { width: Math.floor(vista.width * denso), height: Math.floor(vista.height * denso) });
  await pagina.render({ canvas: tela, canvasContext: tela.getContext('2d'), viewport: vista, transform: denso === 1 ? null : [denso, 0, 0, denso, 0, 0] }).promise;
  if (doc !== mio || f.dataset.fatto !== String(larga)) return;
  f.querySelector('canvas')?.remove();
  f.prepend(tela);
  if (f.querySelector('.strato')) return;
  const strato = el('div.strato');
  f.append(strato);
  await new libreria.TextLayer({ textContentSource: pagina.streamTextContent(), container: strato, viewport: vista }).render();
  if (doc === mio) mostraSlide(+f.dataset.n);
}

/** Dopo un cambio di larghezza si ridisegnano solo le slide già pronte. */
export function ridimensiona() {
  for (const f of T.querySelectorAll('.foglio[data-fatto]')) disegna(f);
}

export async function testo(n) {
  if (!doc) return '';
  const { items } = await (await doc.getPage(n)).getTextContent();
  return items.map(i => i.str + (i.hasEOL ? '\n' : '')).join('').trim();
}
export const quante = () => doc?.numPages ?? 0;

export async function immagine(n) {
  const f = T.querySelector(`.foglio[data-n="${n}"]`);
  if (!f) return null;
  await disegna(f);
  return f.querySelector('canvas');
}

export function inVista() {
  const q = L.getBoundingClientRect(), meta = q.top + q.height * .4;
  return +([...T.querySelectorAll('.foglio')].find(f => f.getBoundingClientRect().bottom > meta)?.dataset.n ?? 1);
}
