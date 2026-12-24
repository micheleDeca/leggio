import { chiama, avvisa, sulTablet } from './ponte.js';
import { t, lingua } from './lingua.js';

/** Quello che l'app sta mostrando. */
export const app = {
  indice: [],            // tutte le pagine della libreria
  pagina: null,          // {id, titolo, tipo, md, legami, mancanti, …}
  segni: [],             // evidenziazioni, note e spiegazioni della pagina aperta
  cartella: null,        // l'id della cartella aperta, quando al posto di una pagina se ne guarda una
  casa: false,           // si sta guardando la Home: tutto quello che sta fuori dalle cartelle, e le cartelle
  fonti: {},             // id della pagina → autori, anno, DOI… dei paper
  ripassi: new Set(),    // le pagine che hanno già il foglio di ripasso
  letture: {},           // id della pagina → {qui, segnalibro, aperta}: dove si è arrivati e quando si è aperta
  haClaude: true,        // si vuole usare Claude
  claude: null,          // {installato, dentro, …}, o null finché non si sa
  impostazioni: { lingua: 'sistema', riapri: 'qui', tempo: true, traduciIn: 'app', altraLingua: 'en', risposte: 'app', claude: true },   // uguali su tutti gli schermi
  // Queste valgono per il Mac o per i tablet: dipendono dallo schermo.
  preferenze: { colonne: 'auto', corpo: 17, carattere: 'serif', tema: 'auto', modello: 'opus', barra: true, margine: false, vista: 'una', ritmo: {}, ultima: null, posti: {}, chiusi: [] },
};

/** Al posto dell'id di una pagina: apre la Home. */
export const CASA = 'casa';
export const trova = id => app.indice.find(p => p.id === id);
export const figli = id => app.indice.filter(p => (p.genitore ?? null) === id && p.id !== id)
  .sort((a, b) => (b.tipo === 'cartella') - (a.tipo === 'cartella') || a.ordine - b.ordine || a.titolo.localeCompare(b.titolo, 'it', { numeric: true }));
/** La pagina più in alto che contiene questa, senza contare le cartelle. */
export function corsoDi(id) {
  let p = trova(id);
  for (let i = 0; p?.genitore && trova(p.genitore) && trova(p.genitore).tipo !== 'cartella' && i < 50; i++) p = trova(p.genitore);
  return p;
}
export const cartellaDi = id => trova(corsoDi(id)?.genitore);
/** Quello che sta in cima alla libreria: prima le cartelle. */
export const cime = () => app.indice.filter(p => !p.genitore || !trova(p.genitore)).sort((a, b) => (b.tipo === 'cartella') - (a.tipo === 'cartella') || a.titolo.localeCompare(b.titolo, lingua, { numeric: true }));
/** «Uni › Primo semestre» */
export function percorso(p) {
  const nomi = [];
  for (let c = p, i = 0; c && i < 50; c = trova(c.genitore), i++) nomi.unshift(c.titolo.trim());
  return nomi.join(' › ');
}
/** Un PDF in verticale è un documento con le pagine, uno in orizzontale sono slide. */
export const inPagine = p => !!p && (p.verticale || !!app.fonti[p.id]);
export const foglio = (n, p = app.pagina) => inPagine(p) ? t('Pagina {0}', n) : t('Slide {0}', n);

const attese = new Map();
export function fraPoco(chiave, fai, ms) {
  clearTimeout(attese.get(chiave)?.timer);
  const esegui = () => {
    attese.delete(chiave);
    return fai().catch(e => avvisa(t('Non riesco a salvare: {0}', e.message)));
  };
  attese.set(chiave, { timer: setTimeout(esegui, ms), esegui });
}

export const salvaPreferenze = () => fraPoco('stato', () => chiama('salvaStato', { stato: app.preferenze }).catch(e => { if (!e.lontano) throw e; }), 600);
export const cambiaImpostazioni = nuove => { Object.assign(app.impostazioni, nuove); return chiama('salvaImpostazioni', { impostazioni: nuove }); };

// ── Salvare le note ─────────────────────────────────────────
// Mac e tablet possono annotare la stessa pagina: si manda solo quello che è cambiato dall'ultima volta.

/** Il contenuto di una nota come testo, sempre con le voci nello stesso ordine: due note uguali danno lo stesso testo. */
export const impronta = s => JSON.stringify(s, (_, v) => v && typeof v === 'object' && !Array.isArray(v)
  ? Object.fromEntries(Object.entries(v).sort(([a], [b]) => a < b ? -1 : 1)) : v);
/** Ricorda com'erano le note quando il Mac le ha mandate o salvate. */
export function fotografa(pagina) { pagina.salvati = new Map(pagina.segni.map(s => [s.id, impronta(s)])); }

export function salvaSegni(pagina = app.pagina) {
  // La pagina si fissa subito: l'utente può cambiarla prima che scatti il salvataggio.
  fraPoco('segni-' + pagina.id, () => mandaSegni(pagina), 350);
}

async function mandaSegni(pagina) {
  const ora = new Map(pagina.segni.map(s => [s.id, impronta(s)]));
  const cambiati = [...ora].filter(([id, i]) => pagina.salvati.get(id) !== i).map(([, i]) => JSON.parse(i));
  const tolti = [...pagina.salvati.keys()].filter(id => !ora.has(id));
  if (!cambiati.length && !tolti.length) return;
  try {
    await mandaSospesi();
    await chiama('salvaSegni', { id: pagina.id, cambiati, tolti });
  } catch (e) {
    if (!sulTablet || !e.lontano) throw e;
    sospendi(pagina.id, cambiati, tolti);
  }
  pagina.salvati = ora;
}

// Sul tablet, se il Mac non risponde, le modifiche restano qui e partono appena torna.
const SOSPESI = 'leggio-da-salvare';
const leggiSospesi = () => { try { return JSON.parse(localStorage.getItem(SOSPESI)) ?? {}; } catch { return {}; } };

function sospendi(id, cambiati, tolti) {
  const tutti = leggiSospesi(), suoi = tutti[id] ?? { cambiati: [], tolti: [] };
  const nuovi = new Set([...cambiati.map(s => s.id), ...tolti]);
  tutti[id] = { cambiati: [...suoi.cambiati.filter(s => !nuovi.has(s.id)), ...cambiati], tolti: [...new Set([...suoi.tolti.filter(t => !cambiati.some(s => s.id === t)), ...tolti])] };
  localStorage.setItem(SOSPESI, JSON.stringify(tutti));
  avvisa(t('Il Mac non risponde. Le modifiche restano sul tablet e partono appena torna.'));
}

export async function mandaSospesi() {
  if (!sulTablet) return;
  for (const [id, { cambiati, tolti }] of Object.entries(leggiSospesi())) {
    try { await chiama('salvaSegni', { id, cambiati, tolti }); } catch (e) {
      if (e.lontano) throw e;
      avvisa(t('Alcune note non si possono salvare: {0}', e.message));
    }
    const resto = leggiSospesi();
    delete resto[id];
    localStorage.setItem(SOSPESI, JSON.stringify(resto));
  }
}

export const salvaTutto = () => Promise.all([...attese.values()].map(a => { clearTimeout(a.timer); return a.esegui(); }));
document.addEventListener('visibilitychange', () => { if (document.hidden) salvaTutto(); });
