// Dal Markdown esportato da Notion alla pagina da leggere.
import { el, icona } from './ponte.js';
import { formuleIn, inTex } from './scritte.js';
import { t as tr } from './lingua.js';
import { eDisegno, finito, inDati, sostituisci } from './disegno.js';

const md = window.markdownit({ html: false, linkify: true, breaks: true });
md.linkify.set({ fuzzyLink: false, fuzzyEmail: false });
const sicuro = md.utils.escapeHtml;

// Le formule arrivano scritte in tanti modi: $…$, $$…$$, \(…\), \[…\], come codice con o senza dollari, dentro un titolo.
const TEX = /\\[a-zA-Z]{2,}/;
const COME_FORMULA = /^\s*\$[^]*\$[\s\\]*$/;

/** Toglie tutto quello che può avvolgere una formula: apici da codice, dollari, parentesi di LaTeX. */
function nuda(tex) {
  let t = tex.trim();
  for (let prima = null; prima !== t;) {
    prima = t;
    t = t.replace(/^(`+)([^]*)\1$/, '$2').replace(/^(\$[^]*\$)[\s\\]+$/, '$1').replace(/^(\${1,2})([^$][^]*)\1$/, '$2').replace(/^\\\[([^]*)\\\]$/, '$1').replace(/^\\\(([^]*)\\\)$/, '$1').trim();
  }
  return t;
}

/** La formula composta, o null se non è LaTeX che si riesce a leggere. */
function componi(tex, blocco, pronta) {
  let t = nuda(tex);
  // Convertita su Notion ma scritta senza comandi, come "max_y f_•y": si legge come il resto del testo.
  if (!pronta && !t.includes('\\')) t = inTex(t) ?? t;
  try {
    // In mezzo a una frase una formula lunga può andare a capo anche dopo una virgola.
    const dentro = window.katex.renderToString(blocco ? t : t.replaceAll(',\\,', ',\\allowbreak\\,'), { displayMode: blocco, throwOnError: true, output: 'html', strict: 'ignore' });
    return `<span class="mate${blocco ? ' blocco' : ''}" data-tex="${sicuro(t)}">${dentro}</span>`;
  } catch { return null; }
}

/** Perché una formula non si compone, o null se va bene. */
export function difetto(tex) {
  if (!nuda(tex)) return tr('La formula è vuota.');
  try { window.katex.renderToString(nuda(tex), { displayMode: true, throwOnError: true, strict: 'ignore' }); return null; } catch (e) { return e.message.replace(/^KaTeX parse error: /, ''); }
}
export { nuda };

/** Un pezzo di codice è una formula se sta tra dollari e contiene LaTeX, anche sbagliato: così si può aggiustare. */
const eFormula = codice => COME_FORMULA.test(codice) && TEX.test(codice);
/** Senza una delle due cose lo è soltanto se si compone. */
const componibile = codice => (COME_FORMULA.test(codice) || TEX.test(codice)) && !!componi(codice, false);

export const formula = (tex, blocco) => componi(tex, blocco)
  ?? `<span class="mate${blocco ? ' blocco' : ''}" data-tex="${sicuro(nuda(tex))}"><span class="errore">${sicuro(nuda(tex))}</span></span>`;

// $…$ e $$…$$ dentro una riga. Come in Pandoc, "$5 e $10" resta testo.
md.inline.ruler.after('escape', 'mate', (stato, muto) => {
  const s = stato.src, p = stato.pos;
  if (s[p] !== '$') return false;
  const segno = s[p + 1] === '$' ? '$$' : '$';
  const inizio = p + segno.length;
  let fine = s.indexOf(segno, inizio);
  while (fine > 0 && s[fine - 1] === '\\') fine = s.indexOf(segno, fine + 1);
  if (fine <= inizio) return false;
  let tex = s.slice(inizio, fine);
  if (segno === '$' && (/^\s|\s$/.test(tex) || /\d/.test(s[fine + 1] ?? ''))) return false;
  if (!muto) {
    tex = tex.replace(/^`([^]*)`$/, '$1').trim();
    const t = stato.push('mate', '', 0);
    t.content = tex;
    t.meta = segno === '$$';
  }
  stato.pos = fine + segno.length;
  return true;
});
md.renderer.rules.mate = (t, i) => formula(t[i].content, t[i].meta);

// \(…\) dentro una riga. Notion scrive così anche le parentesi normali: vale solo se dentro c'è davvero una formula.
md.inline.ruler.before('escape', 'mate_tonde', (stato, muto) => {
  if (!stato.src.startsWith('\\(', stato.pos)) return false;
  const fine = stato.src.indexOf('\\)', stato.pos + 2), tex = stato.src.slice(stato.pos + 2, fine);
  if (fine < 0 || !/\\[a-zA-Z]{2,}|[_^=]/.test(tex) || !componi(tex, false)) return false;
  if (!muto) {
    const t = stato.push('mate', '', 0);
    t.content = tex;
    t.meta = false;
  }
  stato.pos = fine + 2;
  return true;
});

// `$…$` o `\frac{…}` scritti come codice in mezzo a una frase.
md.renderer.rules.code_inline = (t, i) => {
  const testo = t[i].content;
  return eFormula(testo) || componibile(testo) ? formula(testo, false) : `<code>${sicuro(testo)}</code>`;
};

// $$ su righe proprie.
md.block.ruler.before('fence', 'mate_blocco', (stato, da, a, muto) => {
  const riga = n => stato.src.slice(stato.bMarks[n] + stato.tShift[n], stato.eMarks[n]);
  if (!riga(da).startsWith('$$')) return false;
  let n = da, testo = riga(da).slice(2);
  if (testo.trimEnd().endsWith('$$')) testo = testo.trimEnd().slice(0, -2);
  else {
    for (n = da + 1; n < a && !riga(n).trimEnd().endsWith('$$'); n++) testo += '\n' + riga(n);
    if (n >= a) return false;
    testo += '\n' + riga(n).trimEnd().slice(0, -2);
  }
  if (muto) return true;
  const t = stato.push('mate_blocco', '', 0);
  t.content = testo.trim();
  t.block = true;
  t.map = [da, n + 1];
  stato.line = n + 1;
  return true;
}, { alt: ['paragraph', 'blockquote', 'list'] });
md.renderer.rules.mate_blocco = (t, i) => formula(t[i].content, true);

// I callout di Notion escono come <aside>…</aside>: diventano riquadri.
md.block.ruler.before('html_block', 'aside', (stato, da, a, muto) => {
  const riga = n => stato.src.slice(stato.bMarks[n] + stato.tShift[n], stato.eMarks[n]).trim();
  if (!riga(da).startsWith('<aside>')) return false;
  let fine = da;
  while (fine < a && !riga(fine).endsWith('</aside>')) fine++;
  if (fine >= a) return false;
  if (muto) return true;
  stato.push('blockquote_open', 'blockquote', 1).map = [da, fine + 1];
  const interno = stato.getLines(da, fine + 1, stato.blkIndent, false).replace(/^\s*<aside>/, '').replace(/<\/aside>\s*$/, '');
  stato.md.block.parse(interno.trim(), stato.md, stato.env, stato.tokens);
  stato.push('blockquote_close', 'blockquote', -1);
  stato.line = fine + 1;
  return true;
}, { alt: ['paragraph'] });

// Dei tag HTML che Notion lascia nel testo si tengono solo quelli innocui, senza attributi.
md.inline.ruler.before('autolink', 'tag', (stato, muto) => {
  const m = /^<(\/?)(br|u|sub|sup|span|mark|small)\b[^<>]*>/i.exec(stato.src.slice(stato.pos, stato.pos + 200));
  if (!m) return false;
  if (!muto) {
    const nome = m[2].toLowerCase();
    if (nome === 'br') stato.push('hardbreak', 'br', 0);
    else if (nome === 'u' || nome === 'sub' || nome === 'sup') stato.push('tag', '', 0).content = `<${m[1]}${nome}>`;
  }
  stato.pos += m[0].length;
  return true;
});
md.renderer.rules.tag = (t, i) => t[i].content;

// Un disegno di Claude dentro una risposta. Finché arriva la risposta si ricompone di continuo: quelli già pronti non si rifanno.
const pronti = new Map();
function figuraDisegnata(codice) {
  if (!codice.includes('</svg>')) return `<p class="disegno-a-meta">${sicuro(tr('Disegno a metà'))}</p>`;
  if (!pronti.has(codice)) {
    const d = finito(codice);
    pronti.set(codice, d ? `<figure class="disegnato"><img class="disegno" draggable="false" alt="${sicuro(d.didascalia)}" src="${inDati(d.codice)}">${d.didascalia ? `<figcaption>${sicuro(d.didascalia)}</figcaption>` : ''}</figure>` : `<pre><code>${sicuro(codice)}</code></pre>`);
    if (pronti.size > 60) pronti.delete(pronti.keys().next().value);
  }
  return pronti.get(codice);
}

const LINGUE = { py: 'python', cql: 'sql', 'plain text': '', txt: '', scala: 'java' };
md.renderer.rules.fence = md.renderer.rules.code_block = (t, i) => {
  const testo = t[i].content.replace(/\n$/, '');
  const nome = (t[i].info || '').trim().toLowerCase();
  if (/^(tex|latex|math|katex|equation)$/.test(nome) || eFormula(testo)) return formula(testo, true);
  if (nome === 'svg') return figuraDisegnata(testo);
  const lingua = LINGUE[nome] ?? nome;
  const colorato = lingua && window.hljs.getLanguage(lingua) ? window.hljs.highlight(testo, { language: lingua }).value : sicuro(testo);
  return `<pre${testo.split('\n').length <= 14 ? ' class="corto"' : ''}><code>${colorato}</code></pre>`;
};

// Una riga che contiene solo codice, magari in un titolo, in grassetto o in un riquadro: (inizio)(apici)(codice)
const SOLO_CODICE = /^(\s*(?:>\s*)*)(?:#{1,6}\s+)?(?:\*\*|__)?(`+)([^`]+)\2(?:\*\*|__)?\s*$/;

/**
 * Le righe di una tabella con dentro |r| o P(A|B): quelle barre non dividono le colonne.
 * Notion mette sempre uno spazio intorno ai divisori, e un divisore non sta mai dentro una parentesi: se contando così
 * le colonne tornano, le altre barre fanno parte del testo.
 */
const aperte = t => t.replace(/[^([{]/g, '').length > t.replace(/[^)\]}]/g, '').length;
const DIVISORE = /^\s*\|(?:\s*:?-+:?\s*\|)+\s*$/;
function tabelle(righe) {
  for (let i = 1; i < righe.length; i++) {
    if (!DIVISORE.test(righe[i]) || !/^\s*\|/.test(righe[i - 1])) continue;
    const colonne = righe[i].split('|').length - 2;
    for (let n = i - 1; n < righe.length && /^\s*\|.*\|\s*$/.test(righe[n]); n++) {
      if (n === i || righe[n].split(/(?<!\\)\|/).length - 2 === colonne) continue;
      const celle = [];
      for (const pezzo of righe[n].trim().replace(/^\|\s?/, '').replace(/\s?\|$/, '').split(/\s\|\s/)) {
        if (celle.length && aperte(celle.at(-1))) celle.push(`${celle.pop()} | ${pezzo}`);
        else celle.push(pezzo);
      }
      if (celle.length === colonne) righe[n] = `| ${celle.map(c => c.replace(/(?<!\\)\|/g, '\\|')).join(' | ')} |`;
    }
  }
}

/**
 * Porta a `$$…$$` le formule che stanno da sole su una riga. Quelle incollate da una chat arrivano dopo l'etichetta "[formula block]".
 * `da[i]` e `a[i]` dicono da quali righe del testo di partenza viene la riga i: servono per cambiare gli appunti.
 */
function conRighe(testo) {
  const fuori = [], da = [], a = [];
  let etichettata = 0;
  const metti = (riga, i, fine = i) => { fuori.push(riga); da.push(i); a.push(fine + 1); };
  let codice = false, etichetta = false;
  const righe = testo.replace(/\r\n?/g, '\n').split('\n');
  tabelle(righe);
  for (let i = 0; i < righe.length; i++) {
    const riga = righe[i];
    if (/^\s*(```|~~~)/.test(riga)) codice = !codice;
    if (!codice) {
      if (/^[\s>#]*(\*\*)?\\?\[formula block\\?\](\*\*)?\s*$/i.test(riga)) { etichetta = true; etichettata = i; continue; }
      if (/[^\s>]/.test(riga)) {
        const m = SOLO_CODICE.exec(riga);
        if (m && (etichetta || eFormula(m[3]) || componibile(m[3]))) {
          metti(`${m[1]}$$${nuda(m[3])}$$`, etichetta ? etichettata : i, i);
          etichetta = false;
          continue;
        }
        etichetta = false;
        // \[ … \] su una o più righe
        const q = /^(\s*(?:>\s*)*)\\\[/.exec(riga);
        const fine = q ? righe.findIndex((r, n) => n >= i && n < i + 40 && /\\\]\s*$/.test(r)) : -1;
        if (fine >= 0) {
          const tex = nuda(righe.slice(i, fine + 1).map(r => r.replace(/^\s*(?:>\s*)*/, '')).join(' '));
          if (/\\[a-zA-Z]{2,}|[_^=]/.test(tex) && componi(tex, true)) {
            metti(`${q[1]}$$${tex}$$`, i, fine);
            i = fine;
            continue;
          }
        }
      }
    }
    metti(riga, i);
  }
  return { testo: fuori.join('\n'), da, a };
}
const sistema = testo => conRighe(testo).testo;

/** Mette al posto di `vecchio` un altro elemento, che viene dalle stesse righe. `anche` è un vicino assorbito. */
function alPostoDi(vecchio, nuovo, anche) {
  if (vecchio.dataset.da) Object.assign(nuovo.dataset, { da: anche?.dataset.da ?? vecchio.dataset.da, a: vecchio.dataset.a });
  vecchio.replaceWith(nuovo);
}

/** Risposte di Claude e note scritte a mano. */
export function rendi(testo) {
  // Claude a volte dimentica gli apici intorno a un disegno.
  const d = el('div', { html: md.render(sistema(sostituisci(testo, c => `\n\n\`\`\`svg\n${c}\n\`\`\`\n\n`))) });
  for (const a of d.querySelectorAll('a')) a.dataset.fuori = a.getAttribute('href');
  return d.childNodes;
}

const EMO = /^\s*((?:\p{Extended_Pictographic}|\p{Regional_Indicator}{2})(?:\uFE0F|\u200D\p{Extended_Pictographic}|\p{Emoji_Modifier})*)\s*/u;

function staccaEmoji(nodo) {
  const w = document.createTreeWalker(nodo, NodeFilter.SHOW_TEXT);
  let t;
  while ((t = w.nextNode()) && !t.data.trim());
  const m = t && EMO.exec(t.data);
  if (!m) return null;
  t.data = t.data.slice(m[0].length);
  return m[1];
}

/**
 * "X_{j+1}", "VS_{H,D}", "r_xy" scritti nel testo si leggono come pedici. I segni _ { } restano nel documento,
 * solo nascosti: copiando il testo, o mandandolo a Claude, si ritrova quello che c'era scritto.
 */
const PEDICE = /(?<![\w\\])((?:[A-Z]{1,2}|[a-z\u0370-\u03ff])[²³]?)_(?:\{([^{}\n]{1,24})\}|([A-Za-z0-9](?:[A-Za-z0-9.,]{0,4}[A-Za-z0-9])?))(?![\w(])/g;
function pedici(radice) {
  const w = document.createTreeWalker(radice, NodeFilter.SHOW_TEXT), nodi = [];
  while (w.nextNode()) if (w.currentNode.data.includes('_') && !w.currentNode.parentElement.closest('code, pre, a, .mate')) nodi.push(w.currentNode);
  const via = t => el('span.via', {}, t);
  // La j a pedice manca quasi ovunque: si disegna con una j normale.
  const w2 = document.createTreeWalker(radice, NodeFilter.SHOW_TEXT), conJ = [];
  while (w2.nextNode()) if (w2.currentNode.data.includes('ⱼ')) conJ.push(w2.currentNode);
  for (const n of conJ) n.replaceWith(...n.data.split(/(ⱼ)/).map(t => t === 'ⱼ' ? el('sub', { 'data-t': 'j' }, via(t)) : t));
  for (const n of nodi) {
    const pezzi = [];
    let da = 0;
    for (const m of n.data.matchAll(PEDICE)) {
      pezzi.push(n.data.slice(da, m.index), m[1], ...(m[2] ? [via('_{'), el('sub', {}, m[2]), via('}')] : [via('_'), el('sub', {}, m[3])]));
      da = m.index + m[0].length;
    }
    if (da) n.replaceWith(...pezzi, n.data.slice(da));
  }
}

/**
 * Compone le formule scritte come testo. `data-testo` tiene quello che c'era scritto: note, ricerca, copia e traduzione
 * continuano a vedere quello, come se la pagina non fosse cambiata.
 */
function componiScritte(radice) {
  const w = document.createTreeWalker(radice, NodeFilter.SHOW_TEXT), nodi = [];
  while (w.nextNode()) if (!w.currentNode.parentElement.closest('code, pre, a, h1, h2, h3, h4, .mate, .promemoria, .rif')) nodi.push(w.currentNode);
  for (const n of nodi) {
    const pezzi = [];
    let da = 0;
    for (const { ini, fine, tex } of formuleIn(n.data)) {
      const scritto = n.data.slice(ini, fine), sola = n.parentNode.matches('p') && n.parentNode.childNodes.length === 1 && !n.data.slice(0, ini).trim() && /^[\s.,;:]*$/.test(n.data.slice(fine));
      const html = componi(tex, sola, true);
      if (!html) continue;
      const m = el('div', { html }).firstElementChild;
      m.dataset.testo = scritto;
      let prima = n.data.slice(da, ini);
      da = fine;
      if (!sola && scritto.length <= 18) {
        // Una formula corta non si spezza e non si stacca dalla punteggiatura che la tocca.
        const apre = /[(["'“«]*$/.exec(prima)[0], chiude = /^[)\]"'”».,;:!?]*/.exec(n.data.slice(fine))[0];
        prima = prima.slice(0, prima.length - apre.length);
        da = fine + chiude.length;
        pezzi.push(prima, el('span.unito', {}, apre, m, chiude));
      } else pezzi.push(prima, m);
    }
    if (da) n.replaceWith(...pezzi, n.data.slice(da));
  }
}

const soloQuesto = (nodo, figlio) => [...nodo.childNodes].every(n => n === figlio || (n.nodeType === 3 && /^[\s.,;:]*$/.test(n.data)) || n.nodeName === 'BR');

/**
 * Disegna una pagina di appunti dentro `radice`.
 * `pagina` = {id, md, legami, mancanti}; `trova(id)` dà la pagina della libreria con quell'id.
 * Un file che non è ancora nella libreria sta nel suo legame, in `dati`.
 */
export function impagina(radice, pagina, trova) {
  const titolo = /^\s*# .*\n?/.exec(pagina.md)?.[0] ?? '', sopra = titolo.split('\n').length - 1;
  const { testo, da, a } = conRighe(pagina.md.slice(titolo.length)), pezzi = md.parse(testo, {});
  radice.innerHTML = md.renderer.render(pezzi, md.options, {});
  // Ogni blocco ricorda da quali righe viene.
  let livello = 0, n = 0;
  for (const p of pezzi) {
    if (livello === 0 && p.nesting >= 0) {
      const nodo = radice.children[n++];
      if (nodo && p.map) Object.assign(nodo.dataset, { da: da[p.map[0]] + sopra, a: a[p.map[1] - 1] + sopra });
    }
    livello += p.nesting;
  }
  radice.lang = (testo.match(/\b(the|of|and|is|with)\b/gi)?.length ?? 0) >= (testo.match(/\b(di|che|il|per|una)\b/gi)?.length ?? 0) ? 'en' : 'it';

  const legame = href => {
    let chiaro = href;
    try { chiaro = decodeURIComponent(href); } catch { /* resta com'è */ }
    return pagina.legami[chiaro.normalize('NFC')];
  };

  // Formule da sole su una riga, anche se scritte in un titolo per farle più grandi: vanno al centro.
  for (const m of radice.querySelectorAll(':is(p, h1, h2, h3, h4) > .mate:not(.blocco)')) {
    if (soloQuesto(m.parentNode, m)) alPostoDi(m.parentNode, el('div', { html: formula(m.dataset.tex, true) }).firstElementChild);
  }

  for (const img of radice.querySelectorAll('img')) {
    const src = img.getAttribute('src'), l = legame(src);
    img.draggable = false;
    if (eDisegno(src)) img.className = 'disegno';
    if (l?.file) img.src = l.dati ?? `/pagine/${pagina.id}/${encodeURIComponent(l.file)}`;
    else if (!/^(https|data):/.test(src)) img.replaceWith(el('div.figura-mancante', {}, tr('Qui c’è una figura che non era nell’export')));
  }
  // Nota e figura: "📎 Inserisci qui l'immagine (descrizione)" diventa la didascalia dell'immagine che segue.
  for (const p of [...radice.querySelectorAll('p')]) {
    const figure = [...p.querySelectorAll('img, .figura-mancante')];
    if (!figure.length || p.textContent.replace(figure.map(f => f.textContent).join(''), '').trim()) continue;
    const f = el('figure', {}, figure), suo = figure.length === 1 && figure[0].matches('.disegno') && figure[0];
    if (suo) { f.className = 'disegnato'; if (suo.alt.trim()) f.append(el('figcaption', {}, suo.alt.trim())); }
    const prima = p.previousElementSibling;
    let assorbita = null;
    if (!suo && prima?.matches('p') && /^\s*📎/u.test(prima.textContent)) {
      const slide = /slides?\s+([\d–-]+)/i.exec(prima.textContent.split('(')[0])?.[1];
      const cosa = /\(([^]*)\)\s*$/.exec(prima.textContent)?.[1];
      const didascalia = [slide && `Slide ${slide}`, cosa && cosa[0].toUpperCase() + cosa.slice(1)].filter(Boolean).join('. ');
      if (didascalia) f.append(el('figcaption', {}, didascalia));
      assorbita = prima;
    }
    alPostoDi(p, f, assorbita);
    assorbita?.remove();
  }
  for (const p of radice.querySelectorAll('p')) {
    if (/^\s*📎/u.test(p.textContent)) p.classList.add('promemoria');
    else if (p.children.length === 1 && p.firstElementChild.matches('em') && /^\s*slides?\s+[\d\s–,-]+(e|and)?[\d\s–,-]*$/i.test(p.textContent)) p.className = 'rif';
  }

  for (const h of radice.querySelectorAll('h2, h3, h4')) {
    const e = staccaEmoji(h);
    if (e) h.prepend(el('span.emo', {}, e));
  }
  for (const q of radice.querySelectorAll('blockquote')) {
    const e = staccaEmoji(q);
    if (!e) continue;
    q.dataset.emo = e;
    q.classList.add(e.startsWith('🎯') ? 'esame' : e.startsWith('⚠') ? 'attento' : 'idea');
  }
  for (const hr of radice.querySelectorAll('hr')) {
    const dopo = hr.nextElementSibling;
    if (!dopo || dopo.matches('h1, h2, hr')) hr.remove();
  }
  for (const t of radice.querySelectorAll('table')) {
    const colonne = t.rows[0]?.cells.length ?? 0;
    const involucro = el(`div.tabella${t.rows.length <= 9 ? '.corta' : ''}${colonne > 4 ? '.stretta' : ''}`);
    alPostoDi(t, involucro);
    involucro.append(t);
    if (![...(t.tHead?.rows[0]?.cells ?? [])].some(c => c.textContent.trim())) t.tHead?.remove();
  }

  for (const a of [...radice.querySelectorAll('a')]) {
    const href = a.getAttribute('href'), l = legame(href);
    const notion = /^https?:\/\/(?:[\w-]+\.)*notion\.(?:com|so|site)\/.*?([0-9a-f]{32})(?=$|[?#/])/.exec(decodeURI(href))?.[1];
    const meta = trova(l?.pagina ?? notion);
    const daSolo = a.parentNode.matches('p') && a.parentNode.parentNode === radice && soloQuesto(a.parentNode, a);
    if (meta) {
      a.dataset.pagina = meta.id;
      if (daSolo) alPostoDi(a.parentNode, el('button.sottopagina', { 'data-pagina': meta.id }, icona(meta.tipo === 'pdf' ? 'pdf' : 'pagina'), el('span', {}, meta.titolo), icona('avanti')));
    } else if (l?.file) a.dataset.file = l.file;
    else if (notion && daSolo) alPostoDi(a.parentNode, el('div.sottopagina.assente', {}, el('span', {}, a.textContent), el('small', {}, tr('solo su Notion'))));
    else a.dataset.fuori = href;
  }

  componiScritte(radice);
  pedici(radice);   // quello che resta, per esempio nei titoli

  // A ogni blocco il suo numero e la sua sezione: servono per il punto di lettura e per il contesto dato a Claude.
  let sezione = 0;
  [...radice.children].forEach((b, i) => {
    if (b.matches('h2')) sezione++;
    b.dataset.b = i;
    b.dataset.sez = sezione;
  });
}
