// Le formule scritte come testo semplice: "μₙ = μₙ₋₁ + (xₙ − μₙ₋₁)/n", "P(h | D)", "σ_XY ≈ 0".
// Un piccolo lettore di espressioni le riconosce in mezzo alle parole e le traduce in LaTeX.
// Nel dubbio lascia il testo com'è: "I/O", "k-means", "5 GB", "sum_ratings" non sono formule.
//
// Ogni pezzo letto è {fine, tex, forza, mate}. `forza`: quanti indizi dicono che è una formula, ne basta uno.
// `mate`: contiene almeno una variabile, e non solo numeri o sigle.

const coppie = (da, a) => Object.fromEntries([...da].map((c, i) => [c, a[i]]));
const SU = { ...coppie('⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁼⁽⁾ⁿⁱᵀᵏᵐᵈˣʲᵗᵇᵃᶜᵖᴺᴹᴬᴮᴰᴷ', '0123456789+-=()niTkmdxjtbacpNMABDK') };
const GIU = { ...coppie('₀₁₂₃₄₅₆₇₈₉₊₋₌₍₎ₐₑₕᵢⱼₖₗₘₙₒₚᵣₛₜᵤᵥₓ', '0123456789+-=()aehijklmnoprstuvx') };
const LETTERE = {
  α: 'alpha', β: 'beta', γ: 'gamma', δ: 'delta', ε: 'varepsilon', ϵ: 'epsilon', ζ: 'zeta', η: 'eta', θ: 'theta', ι: 'iota', κ: 'kappa', λ: 'lambda', μ: 'mu', ν: 'nu', ξ: 'xi',
  π: 'pi', ρ: 'rho', σ: 'sigma', τ: 'tau', φ: 'varphi', ϕ: 'phi', χ: 'chi', ψ: 'psi', ω: 'omega', Γ: 'Gamma', Δ: 'Delta', Θ: 'Theta', Λ: 'Lambda', Ξ: 'Xi', Φ: 'Phi', Ψ: 'Psi', Ω: 'Omega',
  '∞': 'infty', '∅': 'emptyset', 'ℓ': 'ell', 'ℝ': 'mathbb{R}', 'ℕ': 'mathbb{N}', 'ℤ': 'mathbb{Z}', 'ℒ': 'mathcal{L}', '∂': 'partial', '∇': 'nabla',
};
const FRAZIONI = { '½': '\\tfrac12', '⅓': '\\tfrac13', '⅔': '\\tfrac23', '¼': '\\tfrac14', '¾': '\\tfrac34' };
const GRANDI = { Σ: 'sum', '∑': 'sum', Π: 'prod', '∏': 'prod', '∫': 'int' };
const PRIMA = { '∀': '\\forall ', '∃': '\\exists ', '¬': '\\neg ' };
const RELAZIONI = {
  '=': '=', '≠': '\\neq', '≤': '\\le', '≥': '\\ge', '<': '<', '>': '>', '≈': '\\approx', '≅': '\\cong', '≃': '\\simeq', '≡': '\\equiv', '∝': '\\propto', '∼': '\\sim', '≪': '\\ll', '≫': '\\gg',
  '≱': '\\not\\ge', '≰': '\\not\\le', '∈': '\\in', '∉': '\\notin', '⊆': '\\subseteq', '⊂': '\\subset', '⊇': '\\supseteq', '⊃': '\\supset', '⊥': '\\perp',
  '→': '\\to', '←': '\\leftarrow', '↔': '\\leftrightarrow', '⇒': '\\Rightarrow', '⟹': '\\Rightarrow', '⇔': '\\Leftrightarrow', '⟺': '\\iff', '↦': '\\mapsto',
};
const FRECCE = '→←↔⇒⟹⇔⟺↦';
const OPERAZIONI = { '+': '+', '−': '-', '-': '-', '±': '\\pm', '×': '\\times', '·': '\\cdot', '⋅': '\\cdot', '*': '\\ast', '/': '/', '÷': '\\div', '∪': '\\cup', '∩': '\\cap', '∖': '\\setminus', '∧': '\\wedge', '∨': '\\vee', '∘': '\\circ' };
const DI_TEX = { log: '\\log', ln: '\\ln', exp: '\\exp', max: '\\max', min: '\\min', argmax: '\\operatorname{arg\\,max}', argmin: '\\operatorname{arg\\,min}', Pr: '\\Pr', sin: '\\sin', cos: '\\cos' };
const ACCENTI = { '\u0302': 'hat', '\u0304': 'bar', '\u0305': 'bar', '\u0303': 'tilde', '\u0307': 'dot', '\u20d7': 'vec' };
const CON_PAROLE = /^(P|p|E|H|Pr|Var|Cov|conf|confidence|sup|support|s|c|h)$/;
/** "n_min" e "h_MAP" sono pedici, "n_jobs" e "max_depth" nomi di parametri. */
const PEDICE_LUNGO = /^(?:[A-Z]{3,}|min|max|avg|new|old|leaf|obs|tot|read|write|reading|writing|weiting|total|noise|train|test)$/;
const MISURE = /^(GB|MB|KB|TB|PB|Hz|AM|PM)$/;
const ARTICOLO = /^[aAIeoi]$/;

const LETTERA = '[A-Za-z\\u00c0-\\u024f\\u1e00-\\u1eff]\\p{M}*';
const PAROLA = new RegExp(`(?:${LETTERA})+`, 'uy');
const NUMERO = /\d+(?:\.\d+)?e[-−]\d+|\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:[.,]\d+)?/y;
const PEDICI = new RegExp(`[${Object.keys(GIU).join('')}]+(?:[.,][${Object.keys(GIU).join('')}]+)*`, 'y');
const APICI = new RegExp(`[${Object.keys(SU).join('')}]+`, 'y');
const PUNTINI = /…|\.\.\.|⋯/y;
const DI_PAROLA = /[\p{L}\p{N}_]/u;

const alla = (re, s, i) => { re.lastIndex = i; return re.exec(s)?.[0]; };
const testuale = t => `\\text{${t.replace(/[\\{}$&#^_%~]/g, c => c === '\\' ? '\\backslash ' : c === '^' || c === '~' ? '' : `\\${c}`)}}`;
const somma = (...p) => ({ forza: p.reduce((n, x) => n + x.forza, 0), mate: p.some(x => x.mate) });

function lettore(s) {
  const oltre = i => { while (s[i] === ' ' || s[i] === '\u00a0' || s[i] === '\u202f') i++; return i; };

  /** Pedici, esponenti, apostrofi dopo una variabile, una parentesi o un numero. */
  function code(p, { sigla = false, numero = false } = {}) {
    let { fine, tex, forza, mate } = p, giu = '', su = '';
    for (;;) {
      const c = s[fine];
      let t;
      if (!numero && !giu && (t = alla(PEDICI, s, fine))) { giu = [...t].map(x => GIU[x] ?? x).join(''); fine += t.length; forza++; mate = true; continue; }
      if (!su && (t = alla(APICI, s, fine))) { su += [...t].map(x => SU[x] ?? x).join(''); fine += t.length; forza++; mate ||= !numero; continue; }
      if (!numero && !giu && !sigla && c === '_') {
        const graffe = /_\{([^{}\n]{1,24})\}/y, nudo = /_([A-Za-z0-9•](?:[A-Za-z0-9.,•]{0,6}[A-Za-z0-9])?(?!\w)|[a-z0-9](?=[A-Z][_₀-ₜᵢⱼ])|[α-ω])/y;
        const m = (graffe.lastIndex = fine, graffe.exec(s)) ?? (nudo.lastIndex = fine, nudo.exec(s));
        if (!m || (/[a-z]{3}|[A-Z]{3}/.test(m[1]) && m[0][1] !== '{' && !PEDICE_LUNGO.test(m[1]))) return null;
        const e = tutta(m[1]);
        giu = PEDICE_LUNGO.test(m[1]) || /^[a-z]{4,}$/i.test(m[1]) ? testuale(m[1]) : (e ?? m[1]).replaceAll('•', '\\bullet ');
        fine += m[0].length; forza++; mate = true;
        continue;
      }
      if (!su && c === '^') {
        const m = /\^(?:\{([^{}\n]{1,24})\}|\(([^()\n]{1,24})\)|([A-Z]{1,3}(?![a-z])|\d+|[a-z*+−-]))/y;
        m.lastIndex = fine;
        const r = m.exec(s);
        if (!r) return null;
        const e = r[1] ?? r[2] ?? r[3];
        su = tutta(e) ?? e.replace('−', '-'); fine += r[0].length; forza++; mate ||= !numero;
        continue;
      }
      if (!numero && (c === '′' || c === '″' || (c === "'" && !DI_PAROLA.test(s[fine + 1] ?? '')))) { su = `${c === '″' ? '\\prime\\prime' : '\\prime'} ${su}`; fine++; forza += c === "'" ? 0 : 1; continue; }
      if (!numero && !su && !sigla && c === '*' && !/[\w(*]/.test(s[fine + 1] ?? '')) { su = '*'; fine++; forza++; continue; }
      break;
    }
    return { ...p, fine, tex: tex + (giu && `_{${giu}}`) + (su && `^{${su}}`), forza, mate, coda: !!(giu || su) };
  }

  /** Una voce dentro parentesi: un'espressione, un segno da solo o, dove ha senso, qualche parola ("P(Play = yes | …)"). */
  function voce(i, parole) {
    const chiusa = f => /[),;:|‖\]}⟩]/.test(s[oltre(f)] ?? '');
    const e = espressione(i);
    if (e && chiusa(e.fine)) return e;
    if (/[+−?·-]/.test(s[i]) && chiusa(i + 1)) return { fine: i + 1, tex: s[i] === '−' ? '-' : s[i] === '·' ? '\\cdot ' : s[i], forza: 0, mate: false };
    if (!parole) return null;
    const p = alla(/[\p{L}\d][\p{L}\d'’_-]*(?: [\p{L}\d][\p{L}\d'’-]*){0,4}/uy, s, i);
    if (!p) return null;
    // "P(XuY)" è un'unione scritta alla svelta; "error_Gibbs" un nome con il suo pedice.
    const unione = /^([A-Z])[uU]([A-Z])$/.exec(p), nome = /^([A-Za-z]+)_([A-Za-z]+)$/.exec(p);
    const qui = { fine: i + p.length, tex: unione ? `${unione[1]} \\cup ${unione[2]}` : nome ? `\\mathit{${nome[1]}}_{\\mathit{${nome[2]}}}` : testuale(p), forza: 0, mate: false }, j = oltre(qui.fine), r = RELAZIONI[s[j]];
    if (chiusa(qui.fine)) return qui;
    if (!r || FRECCE.includes(s[j])) return null;
    const dopo = voce(oltre(j + 1), true);
    return dopo && { fine: dopo.fine, tex: `${qui.tex} ${r} ${dopo.tex}`, ...somma(qui, dopo), confronto: true };
  }

  /** Quello che sta fra due parentesi, a partire da quella aperta. */
  function gruppo(i, { parole = false, barra = false } = {}) {
    const apre = s[i], chiude = { '(': ')', '[': ']', '{': '}', '⟨': '⟩' }[apre];
    let j = oltre(i + 1), tex = '', tutto = { forza: 0, mate: false }, voci = 0, confronto = false;
    for (;;) {
      const v = voce(j, parole || apre === '⟨' || apre === '{');
      if (!v) return null;
      voci++;
      tex += v.tex;
      tutto = somma(tutto, v);
      confronto ||= !!v.confronto;
      j = oltre(v.fine);
      const c = s[j];
      if (c === chiude || (voci === 2 && '()[]'.includes(c) && '])'.includes(c) && '(['.includes(apre))) {
        const [a, b] = [apre, c].map(x => ({ '{': '\\{', '}': '\\}', '⟨': '\\langle ', '⟩': '\\rangle ' })[x] ?? x);
        return { fine: j + 1, tex: `${a}${tex}${b}`, dentro: tex, voci, confronto, ...tutto, forza: tutto.forza + (apre === '⟨' ? 1 : 0) };
      }
      if (c === '|' && (barra || apre === '{')) tex += ' \\mid ';
      else if (c === '‖' && barra) tex += ' \\,\\|\\, ';
      else if (c === ':' && apre === '{') tex += ' : ';
      else if (c === ',' || c === ';') tex += `${c}\\,`;
      else return null;
      j = oltre(j + 1);
    }
  }

  /** Dopo un nome: gli argomenti fra tonde o l'indice fra quadre, attaccati. */
  function argomenti(p, nome) {
    const c = s[p.fine];
    if (c !== '(' && c !== '[') return p;
    const g = gruppo(p.fine, { parole: CON_PAROLE.test(nome), barra: true });
    if (!g) return p;
    return code({ fine: g.fine, tex: p.tex + g.tex, forza: p.forza + g.forza + 1, mate: true, chiama: true });
  }

  function parola(i) {
    const t = alla(PAROLA, s, i);
    if (!t) return null;
    const lettere = t.normalize('NFD').match(/[A-Za-z]\p{M}*|[^]/gu);
    if (lettere.some(l => !/^[A-Za-z]/.test(l) || l.length > 2 || (l[1] && !ACCENTI[l[1]]))) return null;
    const nome = lettere.map(l => l[0]).join(''), fine = i + t.length;
    const disegna = l => l[1] ? `\\${ACCENTI[l[1]]}{${l[0]}}` : l[0];
    if (lettere.length === 1) {
      const p = code({ fine, tex: disegna(lettere[0]), forza: lettere[0][1] ? 1 : 0, mate: true, sola: nome });
      return p && argomenti(p, nome);
    }
    if (nome === 'arg' && /^ (max|min)\b/.test(s.slice(fine, fine + 5))) return funzione(fine + 4, `\\operatorname{arg\\,${s.slice(fine + 1, fine + 4)}}`, 1);
    if (DI_TEX[nome]) return funzione(fine, DI_TEX[nome], 0, nome);
    const due = /^[A-Z]{2}$/.test(nome) && !MISURE.test(nome);
    const corsivo = due ? lettere.map(disegna).join('') : `\\mathit{${lettere.map(disegna).join('')}}`;
    if (s[fine] === '(') {
      if (/^\((s|i|e|es|er|a|o|\d*)\)/.test(s.slice(fine, fine + 5)) && !/^[A-Z]/.test(nome)) return null;
      const p = argomenti({ fine, tex: corsivo, forza: 0, mate: false }, nome);
      return p.chiama ? { ...p, forza: p.forza - (/^(Var|Cov|Corr|corr|Gini|Gain|Consistent|support|confidence|error|IG|KL)$/.test(nome) ? 0 : 1) } : null;
    }
    const p = code({ fine, tex: corsivo, forza: 0, mate: false }, { sigla: !due });
    return p && (p.coda || due) ? argomenti(p, nome) : null;
  }

  /** log, max, Σ…: prima gli indici, poi quello a cui si applicano. */
  function funzione(fine, tex, forza, nome) {
    const p = code({ fine, tex, forza, mate: false });
    if (!p) return null;
    const j = oltre(p.fine);
    if (s[j] === '(' || s[j] === '[' || s[j] === '{') {
      const g = j === p.fine || forza ? gruppo(j, { parole: false, barra: true }) : null;
      const q = g && code({ ...g });
      if (q) return { fine: q.fine, tex: `${p.tex}${q.tex}`, forza: p.forza + q.forza + (q.mate || nome === 'log' ? 1 : 0), mate: true, chiama: true };
    }
    const dentro = !RELAZIONI[s[j]] && !OPERAZIONI[s[j]] && atomo(j);
    if (dentro && !(dentro.sola && !dentro.coda && ARTICOLO.test(dentro.sola)) && (p.forza || dentro.mate)) return { fine: dentro.fine, tex: `${p.tex} ${dentro.tex}`, forza: p.forza + dentro.forza, mate: true, chiama: true, applicata: true };
    return p.coda || forza > 0 && p.coda ? { ...p, mate: true } : null;
  }

  function atomo(i) {
    const c = s[i];
    if (c === undefined) return null;
    let t;
    if ((t = alla(PUNTINI, s, i))) return { fine: i + t.length, tex: '\\dots ', forza: 0, mate: false, puntini: true };
    if (FRAZIONI[c]) return { fine: i + 1, tex: FRAZIONI[c], forza: 0, mate: false, numero: true };
    if ((t = alla(NUMERO, s, i))) {
      let fine = i + t.length;
      const tex = t.replaceAll(',', '{,}').replace(/e[-−]/, '\\mathrm{e}{-}');
      if (s[fine] === '%') return { fine: fine + 1, tex: `${tex}\\%`, forza: 0, mate: false, numero: true };
      const p = code({ fine, tex, forza: 0, mate: false, numero: true }, { numero: true });
      if (!p) return null;
      // "2n", "2XY", ma non "3rd", "5GB", "10ms"
      const w = alla(PAROLA, s, p.fine);
      if (w && !p.coda) {
        if (w.normalize('NFD').replace(/\p{M}/gu, '').length > 2 || MISURE.test(w) || /^[a-z]{2}$/.test(w) || (/^[A-MO-Z]$/.test(w) && !/[₀-ₜ(²′[]/.test(s[p.fine + 1] ?? ''))) return null;
        const v = parola(p.fine);
        return v && { ...v, tex: `${p.tex}${v.tex}` };
      }
      return w ? null : p;
    }
    if (GRANDI[c]) return s[i + 1] === undefined ? null : funzione(i + 1, `\\${GRANDI[c]}`, 1);
    if (LETTERE[c]) {
      const p = code({ fine: i + 1, tex: `\\${LETTERE[c]} `, forza: 1, mate: true });
      return p && argomenti(p, c);
    }
    if (c === '√') {
      const g = s[i + 1] === '(' ? gruppo(i + 1) : atomo(i + 1);
      return g && { fine: g.fine, tex: `\\sqrt{${g.dentro ?? g.tex}}`, forza: g.forza + 1, mate: true };
    }
    if (PRIMA[c]) { const a = atomo(oltre(i + 1)); return a && { ...a, tex: PRIMA[c] + a.tex, forza: a.forza + 1 }; }
    if (/[−+±-]/.test(c) && s[i + 1] !== ' ') { const a = atomo(i + 1); return a && !a.puntini ? { ...a, tex: (c === '−' ? '-' : c === '±' ? '\\pm ' : c) + a.tex, segno: true, sola: null } : null; }
    if ('([{⟨'.includes(c)) { const g = gruppo(i); return g && code({ ...g, gruppo: c }); }
    if (c === '|' || c === '‖') {
      if (s[i + 1] === ' ') return null;
      const e = espressione(i + 1);
      if (!e || s[e.fine] !== c || !(e.mate || e.numero)) return null;
      const b = c === '|' ? '|' : '\\|';
      return code({ fine: e.fine + 1, tex: `${c === '|' ? '\\lvert ' : '\\lVert '}${e.tex}${c === '|' ? '\\rvert ' : '\\rVert '}`, forza: e.forza + 1, mate: true, chiama: true, b });
    }
    return parola(i);
  }

  const LETTERA_NON_ASSE = /^[a-zNKMTDL]$/;
  function indizio(c, a, b, stretto) {
    if (c === '=') return a.mate || b.mate || a.conto || b.conto ? 1 : 0;
    if (FRECCE.includes(c)) return (a.mate || a.gruppo) && (b.mate || b.gruppo) ? 1 : 0;
    if (c === '<' || c === '>') return a.mate || b.mate ? 1 : 0;
    if (RELAZIONI[c]) return 1;
    if (c === '/') return (a.numero && b.mate) || (b.numero && a.mate) || a.gruppo || b.gruppo ? 1 : 0;
    if (c === '-') return !stretto ? (a.mate && (b.mate || b.numero) ? 1 : 0) : (a.sola && LETTERA_NON_ASSE.test(a.sola) && b.numero ? 1 : 0);
    if (c === '×' || c === '·' || c === '⋅') return a.puntini || b.puntini ? 0 : 1;
    if ('∪∩∧∨∘∖±'.includes(c)) return 1;
    return a.mate || b.mate ? 1 : 0;
  }

  /** Un'espressione intera, lunga il più possibile. */
  function espressione(i) {
    let p = atomo(i);
    if (!p) return null;
    let ultimo = p;                       // l'ultimo termine letto
    let primaDellaRelazione = null;       // dove tornare se dopo un segno arriva una parola
    const unisci = (b, tex, forza, altro = {}) => ({ fine: b.fine, tex, forza: p.forza + b.forza + forza, mate: p.mate || b.mate, numero: p.numero && b.numero, conto: p.conto, confronto: p.confronto, composta: true, ...altro });
    for (;;) {
      const j = oltre(p.fine), c = s[j], attaccato = j === p.fine;
      if (c === undefined || c === '\n') break;

      // "h : X → {0, 1}"
      if (c === ':' && p.sola && /^:\s*[^\s→]+\s*→/.test(s.slice(j, j + 24))) {
        const b = espressione(oltre(j + 1));
        if (b?.confronto) { p = unisci(b, `${p.tex} : ${b.tex}`, 0, { confronto: true }); break; }
      }
      // "X₁, …, Xₙ" e "x₁, x₂, …, xₙ"
      if (c === ',') {
        const serie = continua(j);
        if (!serie) break;
        p = unisci(serie, `${p.tex}${serie.tex}`, 0);
        ultimo = serie;
        continue;
      }
      if (s.startsWith('mod ', j) && !attaccato) {
        const b = atomo(oltre(j + 4));
        if (!b || !(p.mate || b.mate)) break;
        p = unisci(b, `${p.tex} \\bmod ${b.tex}`, 1, { conto: true });
        ultimo = b;
        continue;
      }
      const relazione = RELAZIONI[c], operazione = OPERAZIONI[c];
      if (relazione || operazione) {
        let k = j + 1, tex = relazione ?? operazione;
        // "≥g": l'ordine "più generale di"
        if (/[≥>≱]/.test(c) && /^g\b/.test(s.slice(k, k + 2))) { tex += '_g'; k++; }
        const dopo = oltre(k), spazio = dopo > k;
        if (spazio === attaccato && /[-/*<>+]/.test(c) && !(c === '>' && p.forza && !attaccato)) break;         // "a -b", "C++ e"
        if (c === '*' && attaccato) break;
        const b = atomo(dopo);
        if (!b) { if (operazione && !/[-/*]/.test(c) || (operazione && spazio)) return primaDellaRelazione ?? (p.composta ? null : p); break; }
        if (relazione) primaDellaRelazione = p;
        const f = indizio(c, ultimo, b, attaccato && !spazio);
        p = unisci(b, `${p.tex} ${tex} ${b.tex}`, f, relazione ? { confronto: true } : { conto: true });
        ultimo = b;
        continue;
      }
      // Due pezzi uno accanto all'altro si moltiplicano: "xᵢyᵢ", "2(n + 1)", "P(D | h) P(h)", "n log n".
      if (attaccato ? /[\p{L}([{√‖∞∇∂∑∏]/u.test(c) && (ultimo.coda || ultimo.chiama || ultimo.gruppo || ultimo.numero || LETTERE[c] || GRANDI[c] || ultimo.tex.startsWith('\\')) : /[\p{L}√([{|‖∑∏]/u.test(c)) {
        const b = atomo(j);
        if (!b || b.puntini) break;
        const libera = ultimo.sola && !ultimo.coda && ARTICOLO.test(ultimo.sola);
        const forte = x => x.coda || x.chiama;
        const va = attaccato || (b.applicata || GRANDI[c] || c === '√' ? !libera : (forte(ultimo) || ultimo.numero && b.chiama || ultimo.gruppo && p.forza) && (b.chiama || b.coda && b.mate));
        if (!va) break;
        p = unisci(b, `${p.tex}${attaccato ? '' : '\\,'} ${b.tex}`, 0);
        ultimo = b;
        continue;
      }
      break;
    }
    return p;
  }

  /** ", …" con quello che segue, anche dopo qualche altro termine. */
  function continua(j, giri = 0) {
    if (s[j] !== ',' || giri > 3) return null;
    const a = atomo(oltre(j + 1));
    if (!a) return null;
    if (a.puntini) {
      const k = oltre(a.fine), b = s[k] === ',' ? atomo(oltre(k + 1)) : null;
      return b ? { ...b, tex: `,\\dots,${b.tex}` } : { ...a, tex: ',\\dots' };
    }
    const resto = continua(oltre(a.fine), giri + 1);
    return resto && { ...resto, tex: `,${a.tex}${resto.tex}`, forza: a.forza + resto.forza, mate: a.mate || resto.mate };
  }

  /** Una stringa intera letta come formula, o null. */
  function tutta(t) {
    const l = lettore(t.trim()), e = l.espressione(0);
    return e && e.fine === t.trim().length ? e.tex : null;
  }
  return { espressione, oltre, tutta };
}

const ORDINE = /[≥≱]g(?!\w)/y;

/** Le formule dentro un testo: [{ini, fine, tex}]. */
export function formuleIn(s) {
  const fuori = [], { espressione, oltre } = lettore(s);
  for (let i = 0; i < s.length;) {
    const prima = s[i - 1] ?? ' ';
    if (/\s/.test(s[i])) { i++; continue; }
    const staccato = !DI_PAROLA.test(prima) && !/[$€£#@\\]/.test(prima) && !(/[-/.'’]/.test(prima) && DI_PAROLA.test(s[i - 2] ?? ' '));
    let e = staccato ? espressione(i) : null;
    if (staccato && alla(ORDINE, s, i)) e = { fine: i + 2, tex: `${RELAZIONI[s[i]]}_g`, forza: 1, mate: true };
    // Le tonde di una frase restano fuori: "(μ = 0)", "(i > k)".
    if ((e?.gruppo === '(' && !e.coda && (e.voci === 1 || e.confronto || !e.forza)) || /^\([A-Za-z]\) /.test(s.slice(i, i + 4))) e = null;
    if (e && !e.puntini && e.forza >= 1 && !(DI_PAROLA.test(s[e.fine] ?? ' ') || /^[([]\S/.test(s.slice(e.fine, e.fine + 2)))) {
      // Un conto di soli numeri attaccato a una parola ("precision × 3 · 2") resta testo tutto intero; dopo un uguale va bene.
      if (e.mate || !/[≤≥<>+−×·*/)]/.test(s.slice(0, i).trimEnd().at(-1) ?? '')) fuori.push({ ini: i, fine: e.fine, tex: e.tex.trim() });
      i = e.fine;
      continue;
    }
    // Avanti di una parola.
    const w = alla(/[\p{L}\p{M}\p{N}_]+/uy, s, i);
    i += w ? w.length : 1;
  }
  return fuori;
}

/** LaTeX da una formula scritta senza comandi, per esempio "max_y f_•y". Null se non si legge tutta. */
export function inTex(t) {
  const m = /^([^]*?)\s*([:;,.]?)$/.exec(t.trim()), tex = m[1] && lettore(m[1]).tutta(m[1]);
  return tex ? tex + m[2] : null;
}
