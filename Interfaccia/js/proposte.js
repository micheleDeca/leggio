// Le modifiche agli appunti che Claude propone dentro una risposta. Nel testo sono scritte così: <modifica dopo="12">…</modifica>.
// Se per rispondere gli serve una parte della pagina che non vede, in fondo scrive <allarga></allarga>.
// Qui si leggono e basta: a mostrarle e a metterle negli appunti, dopo un sì, ci pensa metti.js.
//
// Una risposta con proposte ha due voci in più: `posti` = {numero del blocco: come riconoscerlo}, perché i numeri cambiano appena
// si tocca la pagina, e `fatte` = [quali proposte sono già negli appunti].
import { haDisegni, sostituisci } from './disegno.js';

const TAG = /<modifica\s([^<>]*?)(?:\/>|>([\s\S]*?)(?:<\/modifica>|(?=<modifica\s)|$))/g;
// Mentre la risposta arriva, in fondo può esserci mezzo tag: non si deve vedere.
const A_META = /<(?:m(?:o(?:d(?:i(?:f(?:i(?:c(?:a(?:\s[^>]*)?)?)?)?)?)?)?)?|a(?:l(?:l(?:a(?:r(?:g(?:a)?)?)?)?)?)?|\/[a-z]*)?$/;
const ALLARGA = /<allarga\s*(?:\/>|>(?:\s*<\/allarga>)?)/g;
const NEL_CODICE = /```\w*[ \t]*\n(\s*<modifica\s[\s\S]*?<\/modifica>)\s*\n```/g;

export const haProposte = testo => testo.includes('<modifica ');
/** Claude ha detto che gli serve vedere il resto della pagina. */
export const vuoleAltro = testo => testo.search(ALLARGA) >= 0;

/** Una risposta a pezzi: {testo} oppure {tipo: 'dopo' | 'prima' | 'cambia' | 'togli', da, a, con, contenuto, i}. */
export function spezza(testo, arriva) {
  testo = testo.replace(ALLARGA, '');
  if (arriva) testo = testo.replace(A_META, '');
  if (!haProposte(testo)) return testo.trim() ? [{ testo }] : [];
  testo = testo.replace(NEL_CODICE, '$1');
  const pezzi = [];
  let fine = 0, i = 0;
  const scritto = t => { if (t.trim()) pezzi.push({ testo: t }); };
  for (const m of testo.matchAll(TAG)) {
    scritto(testo.slice(fine, m.index));
    fine = m.index + m[0].length;
    const dove = /\b(dopo|prima|cambia|togli)\s*=\s*["']?\s*§?(\d+)(?:\s*[-–]\s*§?(\d+))?/.exec(m[1]), con = /\bcon\s*=\s*["']?(disegno|risposta)/.exec(m[1])?.[1];
    // Se ricopia anche il numero del blocco, negli appunti non ci deve finire.
    const contenuto = (m[2] ?? '').replace(/^[ \t]*\[§\d+\][ \t]*\n?/gm, '').replace(/^\s*\n|\s+$/g, '');
    if (!dove) { scritto(contenuto); continue; }
    const da = +dove[2], a = Math.max(da, +(dove[3] ?? da));
    pezzi.push({ tipo: dove[1], da, a, con, contenuto: dove[1] === 'togli' ? '' : contenuto, i: i++ });
  }
  scritto(testo.slice(fine));
  return pezzi;
}

/** Solo i disegni di una risposta, uno sotto l'altro. */
export function soloDisegni(testo) {
  const suoi = [];
  if (haDisegni(testo)) sostituisci(testo, (codice, _, intero) => { if (intero) suoi.push(`\`\`\`svg\n${codice}\n\`\`\``); return ''; });
  return suoi.join('\n\n');
}
export const senzaDisegni = testo => haDisegni(testo) ? sostituisci(testo, () => '\n\n').replace(/\n{3,}/g, '\n\n').trim() : testo.trim();

/** Una risposta come testo e basta, da rileggere o portare fuori: quello che è già negli appunti non si ripete. */
export function testoDi(d) {
  if (!haProposte(d.testo)) return d.testo.replace(ALLARGA, '').trim();
  return spezza(d.testo).map(p => p.testo ?? (d.fatte?.includes(p.i) ? '' : p.contenuto)).map(x => x.trim()).filter(Boolean).join('\n\n');
}

/** Quello che una proposta mette negli appunti. Può rimandare a un disegno o a una risposta di prima, invece di riscriverli. */
export function contenutoDi(p, dialogo, j) {
  if (!p.con) return p.contenuto;
  const prima = dialogo.slice(0, j).filter(d => d.ruolo === 'claude').map(testoDi);
  if (p.con === 'risposta') return prima.at(-1) ?? p.contenuto;
  // L'ultimo che aveva disegnato, e solo il suo ultimo disegno.
  const suoi = soloDisegni(prima.findLast(haDisegni) ?? '');
  return suoi ? suoi.slice(suoi.lastIndexOf('```svg')) : p.contenuto;
}

const COSA = { dopo: 'aggiungere', prima: 'aggiungere', cambia: 'riscrivere un pezzo così', togli: 'togliere un pezzo' };
/** Una risposta di prima come la rilegge Claude: i numeri di allora non valgono più, conta che cosa aveva proposto e com'è andata. */
export function raccontata(d) {
  if (d.ruolo === 'tu') return d.testo;
  if (!haProposte(d.testo)) return testoDi(d);
  return spezza(d.testo).map(p => p.testo?.trim() ?? `(Qui hai proposto di ${COSA[p.tipo]} negli appunti${p.con ? `, usando ${p.con === 'disegno' ? 'il tuo disegno' : 'la tua risposta'} di prima` : ''}. ${d.fatte?.includes(p.i) ? 'La persona ha accettato: è già negli appunti.' : 'Per ora la persona non ha accettato.'})${p.contenuto ? `\n${p.contenuto}` : ''}`).join('\n\n');
}

/** Dei blocchi mandati a Claude si ricordano solo quelli che nomina, e i loro vicini. */
export function postiCitati(testo, segnali) {
  const suoi = {};
  for (const p of spezza(testo)) if (p.tipo && p.a - p.da < 500) for (let n = p.da - 1; n <= p.a + 1; n++) if (segnali[n]) suoi[n] = segnali[n];
  return suoi;
}
