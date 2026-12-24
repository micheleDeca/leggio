// Da una pagina impaginata a un documento Word (.docx): titoli, elenchi, tabelle, figure e formule vere, modificabili.
import { inPNG } from './disegno.js';

const W = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"';
const TESTA = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
const x = s => s.replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]/g, '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

// ── Formule: dal MathML di KaTeX a quello di Word (OMML) ────

const VARIANTI = { 'double-struck': '<m:scr m:val="double-struck"/>', script: '<m:scr m:val="script"/>', fraktur: '<m:scr m:val="fraktur"/>', 'sans-serif': '<m:scr m:val="sans-serif"/>', monospace: '<m:scr m:val="monospace"/>' };
const corsa = (testo, stile = '') => testo ? `<m:r>${stile ? `<m:rPr>${stile}</m:rPr>` : ''}<w:rPr><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math"/></w:rPr><m:t xml:space="preserve">${x(testo)}</m:t></m:r>` : '';
const APRE = '([{⟨⌊⌈|‖∣∥.', CHIUDE = ')]}⟩⌋⌉|‖∣∥.';

function omml(n) {
  if (!n || n.nodeType !== 1) return '';
  const f = [...n.children], tutto = () => gruppo(f), e = (nome, i) => `<m:${nome}>${omml(f[i])}</m:${nome}>`;
  switch (n.localName) {
    case 'semantics': return omml(f[0]);
    case 'annotation': case 'mspace': case 'mphantom': return '';
    case 'mi': {
      const v = n.getAttribute('mathvariant') ?? '', parola = n.textContent.length > 1;
      return corsa(n.textContent, (VARIANTI[v] ?? '') + (v.includes('bold') ? `<m:sty m:val="${v.includes('italic') ? 'bi' : 'b'}"/>` : v === 'normal' || parola ? '<m:sty m:val="p"/>' : ''));
    }
    case 'mn': return corsa(n.textContent, n.getAttribute('mathvariant')?.includes('bold') ? '<m:sty m:val="b"/>' : '');
    case 'mo': return corsa(n.textContent.replace(/[\u2061-\u2064]/g, ''));
    case 'mtext': case 'ms': return corsa(n.textContent, '<m:nor/>');
    case 'mfrac': return `<m:f>${/^0/.test(n.getAttribute('linethickness') ?? '') ? '<m:fPr><m:type m:val="noBar"/></m:fPr>' : ''}${e('num', 0)}${e('den', 1)}</m:f>`;
    case 'msup': return `<m:sSup>${e('e', 0)}${e('sup', 1)}</m:sSup>`;
    case 'msub': return `<m:sSub>${e('e', 0)}${e('sub', 1)}</m:sSub>`;
    case 'msubsup': return `<m:sSubSup>${e('e', 0)}${e('sub', 1)}${e('sup', 2)}</m:sSubSup>`;
    case 'msqrt': return `<m:rad><m:radPr><m:degHide m:val="1"/></m:radPr><m:deg/><m:e>${tutto()}</m:e></m:rad>`;
    case 'mroot': return `<m:rad>${e('deg', 1)}${e('e', 0)}</m:rad>`;
    case 'mover': {
      const segno = f[1]?.textContent ?? '', acc = { '^': '\u0302', 'ˆ': '\u0302', '~': '\u0303', '˜': '\u0303', '˙': '\u0307', '¨': '\u0308', '⃗': '\u20D7', '→': '\u20D7', 'ˇ': '\u030C' }[segno];
      if (n.getAttribute('accent') === 'true' && acc) return `<m:acc><m:accPr><m:chr m:val="${acc}"/></m:accPr>${e('e', 0)}</m:acc>`;
      if (/^[ˉ‾¯―_]$/.test(segno)) return `<m:bar><m:barPr><m:pos m:val="top"/></m:barPr>${e('e', 0)}</m:bar>`;
      return `<m:limUpp>${e('e', 0)}${e('lim', 1)}</m:limUpp>`;
    }
    case 'munder': return `<m:limLow>${e('e', 0)}${e('lim', 1)}</m:limLow>`;
    case 'munderover': return `<m:limUpp><m:e><m:limLow>${e('e', 0)}${e('lim', 1)}</m:limLow></m:e>${e('lim', 2)}</m:limUpp>`;
    case 'mtable': return `<m:m><m:mPr><m:mcs><m:mc><m:mcPr><m:count m:val="${Math.max(1, ...f.map(r => r.children.length))}"/><m:mcJc m:val="center"/></m:mcPr></m:mc></m:mcs></m:mPr>${f.map(r => `<m:mr>${[...r.children].map(c => `<m:e>${omml(c)}</m:e>`).join('')}</m:mr>`).join('')}</m:m>`;
    default: return tutto();
  }
}

/** Una fila di pezzi. Le parentesi che KaTeX segna come una coppia diventano delimitatori che crescono col contenuto. */
function gruppo(f) {
  const primo = f[0], ultimo = f.at(-1), paio = f.length > 2 && primo.localName === 'mo' && ultimo.localName === 'mo' && primo.getAttribute('fence') === 'true' && ultimo.getAttribute('fence') === 'true'
    && APRE.includes(primo.textContent) && CHIUDE.includes(ultimo.textContent);
  if (paio) return `<m:d><m:dPr><m:begChr m:val="${x(primo.textContent)}"/><m:endChr m:val="${x(ultimo.textContent)}"/></m:dPr><m:e>${f.slice(1, -1).map(omml).join('')}</m:e></m:d>`;
  return f.map(omml).join('');
}

export function formulaWord(tex) {
  try {
    const h = window.katex.renderToString(tex, { output: 'mathml', throwOnError: true, strict: 'ignore' });
    const m = new DOMParser().parseFromString(h, 'text/html').querySelector('math');
    // La barra di «non» sta per conto suo prima del segno: in Word deve farne parte.
    const foglie = [...m.querySelectorAll('mi, mo, mn, mtext')];
    foglie.forEach((n, i) => { if (n.textContent === '\u0338' && foglie[i + 1]) { foglie[i + 1].textContent = (foglie[i + 1].textContent + '\u0338').normalize('NFC'); n.remove(); } });
    const dentro = omml(m);
    return dentro ? `<m:oMath>${dentro}</m:oMath>` : null;
  } catch { return null; }
}

// ── Il documento ────────────────────────────────────────────

const LETTE_DA_WORD = /^\/pagine\/.*\.(png|jpe?g|gif)$/i;
const COLORI = { 'c-giallo': 'FFE873', 'c-verde': 'CDF094', 'c-rosa': 'FFC4D6', 'c-azzurro': 'B5E0FF' };

class Documento {
  legami = []; media = []; elenchi = 0; numeri = []; corpo = ''; ancore = 0;

  corse(nodo, stile = {}) {
    let s = '';
    for (const n of nodo.childNodes) {
      if (n.nodeType === 3) { s += this.scritta(n.data.replace(/\s+/g, ' '), stile); continue; }
      if (n.nodeType !== 1) continue;
      if (n.matches('.mate')) { s += formulaWord(n.dataset.tex) ?? this.scritta(n.dataset.tex, { ...stile, codice: true }); continue; }
      const nuovo = { ...stile };
      const colore = Object.keys(COLORI).find(c => n.classList.contains(c));
      if (colore) nuovo.fondo = COLORI[colore];
      if (n.matches('strong, b')) nuovo.b = true;
      if (n.matches('em, i')) nuovo.i = true;
      if (n.matches('s, del')) nuovo.s = true;
      if (n.matches('u')) nuovo.u = true;
      if (n.matches('code')) nuovo.codice = true;
      if (n.matches('sub, sup')) nuovo.alto = n.localName === 'sub' ? 'subscript' : 'superscript';
      if (n.matches('br')) s += '<w:r><w:br/></w:r>';
      else if (n.matches('img')) s += this.figura(n);
      else if (n.matches('a[href^="http"], a[href^="mailto"]')) s += `<w:hyperlink r:id="${this.lega(n.getAttribute('href'), 'hyperlink', true)}">${this.corse(n, { ...nuovo, legame: true })}</w:hyperlink>`;
      else s += this.corse(n, nuovo);
    }
    return s;
  }

  scritta(testo, { b, i, s, u, codice, alto, fondo, legame }) {
    if (!testo) return '';
    const p = [codice && '<w:rFonts w:ascii="Menlo" w:hAnsi="Menlo" w:cs="Menlo"/>', b && '<w:b/>', i && '<w:i/>', s && '<w:strike/>', legame && '<w:color w:val="1C5F50"/>', codice && '<w:sz w:val="19"/>',
      (u || legame) && '<w:u w:val="single"/>', fondo && `<w:shd w:val="clear" w:color="auto" w:fill="${fondo}"/>`, alto && `<w:vertAlign w:val="${alto}"/>`].filter(Boolean).join('');
    return `<w:r>${p ? `<w:rPr>${p}</w:rPr>` : ''}<w:t xml:space="preserve">${x(testo)}</w:t></w:r>`;
  }

  lega(dove, tipo, fuori) {
    const id = `rId${this.legami.length + 10}`;
    this.legami.push(`<Relationship Id="${id}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/${tipo}" Target="${x(dove)}"${fuori ? ' TargetMode="External"' : ''}/>`);
    return id;
  }

  figura(img) {
    const src = img.getAttribute('src'), est = img.dati ? 'png' : LETTE_DA_WORD.exec(src)?.[1].toLowerCase();
    if (!est || !img.misura) return '';
    const n = this.media.length + 1, [l, h] = img.misura, k = Math.min(1, 600 / l, 760 / h), cx = Math.round(l * k * 9525), cy = Math.round(h * k * 9525);
    const nome = `figura${n}.${est}`;
    this.media.push({ nome: `word/media/${nome}`, ...(img.dati ? { dati: img.dati } : { da: decodeURIComponent(src) }) });
    const id = this.lega(`media/${nome}`, 'image');
    return `<w:r><w:drawing><wp:inline><wp:extent cx="${cx}" cy="${cy}"/><wp:docPr id="${n}" name="${x(nome)}"/><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic><pic:nvPicPr><pic:cNvPr id="${n}" name="${x(nome)}"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="${id}"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="${cx}" cy="${cy}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>`;
  }

  paragrafo(corse, stile, altro = '') { return corse ? `<w:p><w:pPr>${stile ? `<w:pStyle w:val="${stile}"/>` : ''}${altro}</w:pPr>${corse}</w:p>` : ''; }

  blocchi(nodo, stile) { return [...nodo.childNodes].map(n => this.blocco(n, stile)).join(''); }

  blocco(n, stile) {
    if (n.nodeType === 3) return n.data.trim() ? this.paragrafo(this.scritta(n.data.trim(), {}), stile) : '';
    if (n.nodeType !== 1) return '';
    const h = /^h([1-4])$/.exec(n.localName);
    if (h) return this.paragrafo(this.corse(n), `Heading${h[1]}`);
    if (n.matches('ul, ol')) return this.elenco(n, 0, stile);
    if (n.matches('blockquote, .innesto')) {
      const s = n.matches('.innesto:not(.di-nota)') ? 'Spiegazione' : 'Riquadro', emo = n.dataset.emo ? this.paragrafo(this.scritta(n.dataset.emo, {}), s) : '';
      // Senza una riga sottile in mezzo, Word unirebbe due riquadri vicini.
      return `${emo}${this.blocchi(n, s)}<w:p><w:pPr><w:spacing w:before="0" w:after="0" w:line="120" w:lineRule="exact"/></w:pPr></w:p>`;
    }
    if (n.matches('pre')) return this.paragrafo(n.textContent.replace(/\n$/, '').split('\n').map((r, i) => `${i ? '<w:r><w:br/></w:r>' : ''}<w:r><w:t xml:space="preserve">${x(r)}</w:t></w:r>`).join(''), 'Codice');
    if (n.matches('.tabella')) return this.blocchi(n, stile);
    if (n.matches('table')) return this.tabella(n);
    if (n.matches('hr')) return '<w:p><w:pPr><w:pBdr><w:bottom w:val="single" w:sz="4" w:space="1" w:color="DDE1DB"/></w:pBdr></w:pPr></w:p>';
    if (n.matches('.mate.blocco')) { const f = formulaWord(n.dataset.tex); return f ? `<w:p>${stile ? `<w:pPr><w:pStyle w:val="${stile}"/></w:pPr>` : ''}<m:oMathPara>${f}</m:oMathPara></w:p>` : this.paragrafo(this.scritta(n.dataset.tex, { codice: true }), stile); }
    if (n.matches('figure')) return [...n.children].map(c => c.matches('figcaption') ? this.paragrafo(this.corse(c), 'Caption', '<w:jc w:val="center"/>') : this.paragrafo(c.matches('img') ? this.figura(c) : this.corse(c), '', '<w:keepNext/><w:jc w:val="center"/>')).join('');
    if (n.matches('.capo')) return this.paragrafo(this.corse(n, { b: true }), stile);
    // Un contenitore qualsiasi: se dentro ci sono blocchi si scende, altrimenti è un paragrafo.
    if (n.matches('div, article, section') && n.querySelector('p, ul, ol, table, pre, h1, h2, h3, h4, blockquote')) return this.blocchi(n, stile);
    return this.paragrafo(this.corse(n), stile);
  }

  elenco(lista, livello, stile) {
    // Ogni elenco numerato ricomincia da capo: gli serve una numerazione sua.
    let num = 1;
    if (lista.localName === 'ol') { num = 2 + this.numeri.length; this.numeri.push(+(lista.getAttribute('start') ?? 1)); }
    return [...lista.children].map(li => {
      let s = '', primo = true;
      const riga = document.createElement('span');
      const scarica = () => {
        if (!riga.childNodes.length) return;
        const corse = this.corse(riga);
        riga.replaceChildren();
        if (!corse) return;
        s += this.paragrafo(corse, stile || 'ListParagraph', primo ? `<w:numPr><w:ilvl w:val="${Math.min(livello, 8)}"/><w:numId w:val="${num}"/></w:numPr>` : `<w:ind w:left="${(livello + 1) * 480}"/>`);
        primo = false;
      };
      for (const c of [...li.childNodes]) {
        if (c.nodeType === 1 && c.matches('ul, ol')) { scarica(); s += this.elenco(c, livello + 1, stile); }
        else if (c.nodeType === 1 && c.matches('p')) { scarica(); riga.append(...c.cloneNode(true).childNodes); this.misure(c, riga); scarica(); }
        else if (c.nodeType === 1 && c.matches('pre, .tabella, table, blockquote, figure, .innesto, .mate.blocco')) { scarica(); s += this.blocco(c); }
        else { const k = c.cloneNode(true); riga.append(k); if (c.nodeType === 1) this.misure(c, k); }
      }
      scarica();
      return s;
    }).join('');
  }

  /** Copiando un nodo si perdono le misure delle immagini: si riportano. */
  misure(da, a) {
    const uno = [...(da.matches('img') ? [da] : da.querySelectorAll('img'))], due = [...(a.matches?.('img') ? [a] : a.querySelectorAll?.('img') ?? [])];
    due.forEach((i, n) => { i.misura = uno[n]?.misura; i.dati = uno[n]?.dati; });
  }

  tabella(tab) {
    const righe = [...tab.rows], colonne = Math.max(1, ...righe.map(r => r.cells.length)), larga = Math.floor(9300 / colonne);
    return `<w:tbl><w:tblPr><w:tblStyle w:val="Tabella"/><w:tblW w:w="5000" w:type="pct"/></w:tblPr><w:tblGrid>${`<w:gridCol w:w="${larga}"/>`.repeat(colonne)}</w:tblGrid>${righe.map(r => `<w:tr><w:trPr><w:cantSplit/>${r.querySelector('th') ? '<w:tblHeader/>' : ''}</w:trPr>${Array.from({ length: colonne }, (_, i) => {
      const c = r.cells[i], testa = c?.localName === 'th';
      return `<w:tc><w:tcPr><w:tcW w:w="${larga}" w:type="dxa"/>${testa ? '<w:shd w:val="clear" w:color="auto" w:fill="F1F3EF"/>' : ''}</w:tcPr>${(c && this.paragrafo(this.corse(c, testa ? { b: true } : {}), 'Cella')) || '<w:p/>'}</w:tc>`;
    }).join('')}</w:tr>`).join('')}</w:tbl><w:p><w:pPr><w:spacing w:after="0"/></w:pPr></w:p>`;
  }
}

const stile = (id, nome, p, r, base = 'Normal') => `<w:style w:type="paragraph" w:styleId="${id}"><w:name w:val="${nome}"/>${base ? `<w:basedOn w:val="${base}"/>` : ''}<w:qFormat/><w:pPr>${p}</w:pPr><w:rPr>${r}</w:rPr></w:style>`;
const riquadro = (colore, bordo) => `<w:pBdr><w:left w:val="single" w:sz="18" w:space="8" w:color="${bordo}"/></w:pBdr><w:shd w:val="clear" w:color="auto" w:fill="${colore}"/><w:spacing w:before="60" w:after="60"/><w:ind w:left="240" w:right="120"/>`;
const STILI = `${TESTA}<w:styles ${W}><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Calibri" w:eastAsia="Calibri"/><w:sz w:val="22"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="140" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>
<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>
${[[44, 0], [30, 360], [25, 260], [22, 200]].map(([g, sopra], i) => stile(`Heading${i + 1}`, `heading ${i + 1}`, `<w:keepNext/><w:spacing w:before="${sopra}" w:after="100"/><w:outlineLvl w:val="${i}"/>`, `<w:b/><w:sz w:val="${g}"/>`)).join('')}
${stile('ListParagraph', 'List Paragraph', '<w:spacing w:after="60"/>', '')}${stile('Caption', 'caption', '', '<w:color w:val="5F6A66"/><w:sz w:val="18"/>')}${stile('Cella', 'Leggio Cella', '<w:spacing w:before="40" w:after="40" w:line="252" w:lineRule="auto"/>', '<w:sz w:val="19"/>')}
${stile('Codice', 'Leggio Codice', '<w:shd w:val="clear" w:color="auto" w:fill="F3F5F1"/><w:spacing w:line="252" w:lineRule="auto"/>', '<w:rFonts w:ascii="Menlo" w:hAnsi="Menlo" w:cs="Menlo"/><w:sz w:val="18"/>')}
${stile('Riquadro', 'Leggio Riquadro', riquadro('F1F4F2', '1C5F50'), '<w:sz w:val="21"/>')}${stile('Spiegazione', 'Leggio Spiegazione', riquadro('FAEEE8', 'B4532F'), '<w:sz w:val="21"/>')}
<w:style w:type="table" w:styleId="Tabella"><w:name w:val="Leggio Tabella"/><w:tblPr><w:tblBorders>${['top', 'left', 'bottom', 'right', 'insideH', 'insideV'].map(l => `<w:${l} w:val="single" w:sz="4" w:space="0" w:color="CDD3CE"/>`).join('')}</w:tblBorders></w:tblPr></w:style></w:styles>`;

const livelli = tipo => Array.from({ length: 9 }, (_, i) => `<w:lvl w:ilvl="${i}"><w:start w:val="1"/><w:numFmt w:val="${tipo}"/><w:lvlText w:val="${tipo === 'bullet' ? '•◦▪'[i % 3] : `%${i + 1}.`}"/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="${(i + 1) * 480}" w:hanging="300"/></w:pPr></w:lvl>`).join('');

/** Un documento con uno o più `articoli`, come li prepara esporta.js. Restituisce i file da comprimere. */
export async function documentoWord(articoli) {
  const d = new Documento();
  // Le figure devono essere caricate: a Word servono le loro misure. I disegni e i formati che non legge diventano PNG.
  await Promise.all(articoli.flatMap(a => [...a.querySelectorAll('img')]).map(async i => {
    const src = i.getAttribute('src');
    if (!/^(\/pagine\/|data:image\/)/.test(src)) return;
    if (!LETTE_DA_WORD.test(src)) return Object.assign(i, await inPNG(src).catch(() => ({})));
    const c = new Image();
    c.src = src;
    await c.decode().catch(() => {});
    if (c.naturalWidth) i.misura = [c.naturalWidth, c.naturalHeight];
  }));
  const corpo = articoli.map((a, i) => (i ? '<w:p><w:r><w:br w:type="page"/></w:r></w:p>' : '') + d.blocchi(a)).join('');
  const tipi = [...new Set(d.media.map(m => m.nome.split('.').pop()))].map(e => `<Default Extension="${e}" ContentType="image/${e === 'jpg' ? 'jpeg' : e}"/>`).join('');
  return [
    { nome: '[Content_Types].xml', testo: `${TESTA}<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>${tipi}<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/><Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/></Types>` },
    { nome: '_rels/.rels', testo: `${TESTA}<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>` },
    { nome: 'word/document.xml', testo: `${TESTA}<w:document ${W}><w:body>${corpo}<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1200" w:right="1250" w:bottom="1200" w:left="1250" w:header="600" w:footer="600" w:gutter="0"/></w:sectPr></w:body></w:document>` },
    { nome: 'word/_rels/document.xml.rels', testo: `${TESTA}<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>${d.legami.join('')}</Relationships>` },
    { nome: 'word/styles.xml', testo: STILI },
    { nome: 'word/numbering.xml', testo: `${TESTA}<w:numbering ${W}><w:abstractNum w:abstractNumId="0"><w:multiLevelType w:val="hybridMultilevel"/>${livelli('bullet')}</w:abstractNum><w:abstractNum w:abstractNumId="1"><w:multiLevelType w:val="hybridMultilevel"/>${livelli('decimal')}</w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>${d.numeri.map((da, i) => `<w:num w:numId="${i + 2}"><w:abstractNumId w:val="1"/>${Array.from({ length: 9 }, (_, l) => `<w:lvlOverride w:ilvl="${l}"><w:startOverride w:val="${l ? 1 : da}"/></w:lvlOverride>`).join('')}</w:num>`).join('')}</w:numbering>` },
    ...d.media,
  ];
}
