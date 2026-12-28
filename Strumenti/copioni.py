"""Che cosa fare prima di ogni schermata. Uso: copioni.py <en|it> <cartella>: scrive un copione per ogni gruppo."""
import json
import pathlib
import sys

lingua, cartella = sys.argv[1], pathlib.Path(sys.argv[2])
IT = lingua == 'it'

AIUTI = r"""
window.pausa = ms => new Promise(r => setTimeout(r, ms));
window.finche = async (c, ms = 150000) => { const t = Date.now(); while (!c()) { if (Date.now() - t > ms) throw new Error('mai: ' + c); await pausa(100); } };
window.tema = come => { Leggio.app.preferenze.tema = come; document.documentElement.dataset.tema = come; document.documentElement.classList.toggle('scuro', come === 'scuro'); };
window.apri = titolo => Leggio.apri(Leggio.app.indice.find(p => p.titolo.startsWith(titolo)).id);
window.comando = nome => document.querySelector(`[data-comando="${nome}"]`).click();
window.barra = si => { if (document.body.classList.contains('con-barra') !== si) comando('barra'); };
window.scheda = async n => { const c = () => document.querySelectorAll('#cartella .scelta button')[n]; await finche(c, 5000); c().click(); };
window.scegli = testo => {
  const w = document.createTreeWalker(document.querySelector('#testo'), NodeFilter.SHOW_TEXT);
  while (w.nextNode()) {
    const i = w.currentNode.data.indexOf(testo);
    if (i < 0) continue;
    const r = document.createRange();
    r.setStart(w.currentNode, i); r.setEnd(w.currentNode, i + testo.length);
    getSelection().removeAllRanges(); getSelection().addRange(r);
    Leggio.bolla.apriSelezione();
    return;
  }
  throw new Error('non c’è: ' + testo);
};
window.clicca = testo => {
  const w = document.createTreeWalker(document.querySelector('#testo'), NodeFilter.SHOW_TEXT);
  while (w.nextNode()) {
    const i = w.currentNode.data.indexOf(testo);
    if (i < 0) continue;
    const r = document.createRange();
    r.setStart(w.currentNode, i); r.setEnd(w.currentNode, i + 3);
    const q = r.getClientRects()[0];
    return w.currentNode.parentElement.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, clientX: q.left + 3, clientY: q.top + q.height / 2 }));
  }
  throw new Error('non c’è: ' + testo);
};
window.blocco = testo => [...document.querySelectorAll('#testo > [data-da]')].find(b => b.textContent.includes(testo));
window.sopra = async b => { const r = b.getClientRects()[0]; for (let i = 0; i < 3; i++) { b.dispatchEvent(new PointerEvent('pointermove', { bubbles: true, pointerType: 'mouse', clientX: r.left + 60 + i, clientY: r.top + 8 })); await pausa(30); } await pausa(450); };
window.cartella = async (nome, quante) => {
  await Leggio.apri('casa'); Leggio.cartelle.nuova(); await pausa(100);
  document.querySelector('#scrivi input').value = nome;
  [...document.querySelectorAll('.da-mettere input')].slice(0, quante).forEach(x => x.click());
  document.querySelector('#scrivi form').requestSubmit();
  await finche(() => document.querySelector('#cartella h1')?.textContent === nome);
};
// Porta un blocco a `su` punti dal bordo in alto.
window.vai = async (testo, su = 20) => { const L = document.querySelector('#lettore'); L.scrollTop += blocco(testo).getBoundingClientRect().top - L.getBoundingClientRect().top - su; await pausa(400); };
window.colora = async coppie => { for (const [testo, n] of coppie) { scegli(testo); Leggio.bolla.azioni.colore(n); await pausa(60); } Leggio.bolla.chiudi(); getSelection().removeAllRanges(); };
// Una colonna sola e una finestra piccola: su GitHub le immagini si rimpiccioliscono, e il testo deve restare leggibile.
Object.assign(Leggio.app.preferenze, { colonne: '1', corpo: 17, carattere: 'serif' });
"""
CORSO = 'Algoritmi' if IT else 'Algorithms'
PREPARA = AIUTI + f"tema('chiaro'); await cartella('{CORSO}', 2); barra(false);"


def di(it, en):
    return json.dumps(it if IT else en, ensure_ascii=False)


COLORI = """await colora([['not the one with the fewest edges', 0], ['optimal substructure', 1], ['The first time it reaches a node, it has found the shortest way there.', 0], ['a path with more edges can be cheaper than a direct one', 2]]);"""
SCRITTO = "await pausa(600); await finche(() => !document.querySelector('#scrivi').classList.contains('al-lavoro')); await pausa(300);"
FINESTRA, SCHERMO = 'finestra', 'schermo'   # la finestra del Mac, oppure un tablet o un telefono


def chiedi(it, en):
    return f"const c = document.querySelector('#scrivi .a-claude input, #scrivi form input'); c.value = {di(it, en)}; c.form.requestSubmit(); " + SCRITTO



def domanda(it, en):
    """Nella nota aperta, a destra."""
    return f"{{ const c = document.querySelector('#chiedi textarea'); c.value = {di(it, en)}; c.form.requestSubmit(); await pausa(600); await finche(() => !Leggio.segni.occupato()); await pausa(500); }} "


gruppi = {
    'inizio': [
        ('start', AIUTI + "tema('chiaro'); await pausa(400);"),
        ('settings', "comando('impostazioni'); await pausa(500);", FINESTRA, '1000x760'),
    ],
    'appunti': [
        (None, PREPARA),
        ('reading', "barra(true); await apri('Shortest'); await pausa(500);" + COLORI, FINESTRA, '1100x720'),
        ('select', "barra(false); await vai('Every part of', 250); scegli('Every part of a shortest path is itself a shortest path.'); await pausa(300);", FINESTRA, '1000x560'),
        ('translate', "Leggio.bolla.azioni.traduci(); await finche(() => document.querySelector('.traduzione .corpo')?.textContent.trim().length > 10, 20000); await pausa(500);"),
        ('explain', """Leggio.bolla.chiudi(); getSelection().removeAllRanges(); Leggio.segni.vista('una'); await vai('If all the edges', 70);
            scegli('The first time it reaches a node, it has found the shortest way there.'); Leggio.bolla.azioni.spiega(); await pausa(500); await finche(() => !Leggio.segni.occupato()); await pausa(500);""", FINESTRA, '1160x720'),
        ('export', "Leggio.esporta.apri(); await pausa(400);", FINESTRA, '1000x620'),
    ],
    'margine': [
        (None, PREPARA + "await apri('Shortest'); await pausa(500); Leggio.segni.vista('una'); await vai('It takes', 60); scegli('a path with more edges can be cheaper than a direct one'); Leggio.bolla.azioni.spiega(); await pausa(500); await finche(() => !Leggio.segni.occupato());" + domanda('Fammi vedere con un disegno piccolo: tre nodi, l’arco diretto costa 10, la strada con due archi costa 5', 'Show me with a small drawing: three nodes, the direct edge costs 10, the path with two edges costs 5')),
        ('propose', domanda('Metti il disegno nei miei appunti, sotto l’avviso', 'Put the drawing in my notes, below the warning') + "document.querySelector('#schede').scrollTop = 1e6; await pausa(400);", FINESTRA, '1160x760'),
        ('proposed', "[...document.querySelectorAll('.proposta .primario')].at(-1).click(); await finche(() => document.querySelector('#testo .disegnato img')?.naturalWidth); await pausa(1200); await vai('With different weights', 40); document.querySelector('#schede').scrollTop = 1e6; await pausa(400);", FINESTRA, '1160x760'),
        ('context', "comando('contesto'); await pausa(400);", FINESTRA, '1160x760'),
    ],
    'scrivere': [
        (None, PREPARA),
        ('choose', "await apri('Shortest'); await pausa(400); comando('ripasso'); await pausa(200); comando('scegliRipasso'); await pausa(200); await vai('Every part of', 60); for (const x of ['Breadth-first', 'This property', 'The first time']) clicca(x); await pausa(400);", FINESTRA, '1000x620'),
        ('review', "document.querySelector('#scegli .pieno').click(); await pausa(400); await finche(() => document.querySelector('#ripasso .fonte') && !document.querySelector('#ripasso .attende')); document.querySelector('#avviso').hidden = true;", FINESTRA, '1000x760'),
        ('paragraph', "Leggio.ripasso.chiudi(); await apri('Bayes'); await pausa(400); await vai('Less than', 230); await sopra(blocco('Less than'));", FINESTRA, '1000x560'),
        ('add', "comando('claudeSotto'); await pausa(300);" + chiedi('Rifai il conto con 1000 persone, in tre righe, in inglese come gli appunti', 'Redo the calculation with 1000 people, in three lines'), FINESTRA, '1000x620'),
        ('draw', "Leggio.scrivi.chiudi(); await pausa(200); await sopra(blocco('Less than')); comando('disegnaSotto'); await pausa(300);" + chiedi('Un albero: 100.000 persone, malate e sane, e quante risultano positive. Scritte in inglese', 'A tree: 100,000 people, sick and healthy, and how many test positive'), FINESTRA, '1000x720'),
        ('drawing', "[...document.querySelectorAll('#scrivi .primario')].at(-1).click(); await finche(() => document.querySelector('#testo .disegnato img')?.naturalWidth); await pausa(1500); document.querySelector('#avviso').hidden = true; await vai('Less than', 30);", FINESTRA, '1000x720'),
        ('formula', "const f = document.querySelector('#testo .mate.rotta, #testo .rotta, #testo .mate[data-errore]') ?? [...document.querySelectorAll('#testo *')].find(x => /rott|guast|errore/.test(x.className)); Leggio.lettore.vaiA(f, { subito: true }); await pausa(300); f.click(); await pausa(800); await finche(() => !document.querySelector('#lente').classList.contains('al-lavoro')); await pausa(500);", FINESTRA, '1000x560'),
    ],
    'mappa': [
        (None, AIUTI + "tema('chiaro'); barra(false); await apri('Operating'); await pausa(500); comando('mappa'); await pausa(300); document.querySelector('#capitolo .azioni .primario').click(); await pausa(500); await finche(() => !document.querySelector('#capitolo .avanza')); Leggio.mappa.chiudi();"),
        ('map', "const x = Leggio.mappa.titoli().find(x => x.nome === 'Deadlock'); Leggio.lettore.vaiA(x.nodo, { subito: true, forza: true }); await pausa(500); Leggio.mappa.apri(x.chiave); await pausa(900); document.querySelector('#avviso').hidden = true;", FINESTRA, '1160x760'),
    ],
    'tablet': [
        (None, PREPARA + "await apri('Shortest'); await pausa(500);" + COLORI + """
            scegli('The first time it reaches a node, it has found the shortest way there.'); Leggio.bolla.azioni.spiega(); await pausa(500); await finche(() => !Leggio.segni.occupato()); await pausa(1000);"""),
        ('tablet', AIUTI + "tema('chiaro'); await apri('Shortest'); await pausa(600); document.querySelector('#testo .con-claude').click(); await pausa(600);", SCHERMO, '1180x820'),
        ('phone', AIUTI + "tema('chiaro'); await apri('Shortest'); await pausa(800);", SCHERMO, '390x844'),
        ('phone-note', "document.querySelector('#testo .con-claude').click(); await pausa(700);"),
    ],
    'paper': [
        (None, PREPARA + "await cartella('RAG', 0);"),
        ('search', "Leggio.paper.apri(); const c = document.querySelector('#paper input'); c.value = 'retrieval augmented generation evaluation'; c.dispatchEvent(new Event('input')); c.form.requestSubmit(); await finche(() => document.querySelector('.trovato-paper'), 30000); await pausa(300);", FINESTRA, '1000x720'),
        (None, "const c = document.querySelector('#paper input'); c.value = '2005.11401 2305.06983 2309.15217 2310.11511'; c.dispatchEvent(new Event('input')); c.form.requestSubmit(); await finche(() => document.querySelector('.tutti button'), 40000); document.querySelector('.tutti button').click(); await finche(() => Object.keys(Leggio.app.fonti).length === 4, 60000); await pausa(400); Leggio.paper.chiudi();"),
        ('comparison', "Leggio.app.preferenze.modello = 'sonnet'; await scheda(1); await pausa(200); document.querySelector('.invito-tabella .primario').click(); await pausa(800); await finche(() => !document.querySelector('.sotto-tabella .attende')); await pausa(400); return document.querySelectorAll('.confronto .fonte-paper').length + ' rimandi, da controllare ' + document.querySelectorAll('.confronto .dubbio').length + ', caselle vuote ' + document.querySelectorAll('.confronto .manca').length;", FINESTRA, '1100x720'),
        ('source', "[...document.querySelectorAll('.confronto tr')].find(r => r.textContent.includes('Lewis')).querySelector('td:not(.dubbio):nth-of-type(n+2) .fonte-paper').click(); await finche(() => document.querySelector('mark.trovato'), 15000); await pausa(1500);", FINESTRA, '1000x680'),
        ('synthesis', "document.querySelector('#avviso button').click(); await pausa(1500); await scheda(2); await pausa(200); document.querySelector('.invito-tabella .primario').click(); await pausa(800); await finche(() => document.querySelector('.sintesi') && !document.querySelector('.sotto-tabella .attende')); await pausa(300);", FINESTRA, '1000x720'),
        ('folder', f"Leggio.cartelle.nuova(); await pausa(200); const d = document.querySelector('#scrivi .dove select'); d.value = ''; d.dispatchEvent(new Event('change')); document.querySelector('#scrivi input').value = {di('Secondo semestre', 'Second semester')}; await pausa(200);"),
        ('home', "Leggio.scrivi.chiudi(); barra(true); await apri('Self-RAG'); await pausa(800); for (let i = 0; i < 4; i++) { Leggio.lettore.sfoglia(1); await pausa(300); } await pausa(1200); await Leggio.apri('casa'); await pausa(300);", FINESTRA, '1100x660'),
    ],
}
for nome, passi in gruppi.items():
    (cartella / f'{nome}.json').write_text(json.dumps([{'js': js, **({'foto': foto} if foto else {}), **({s[0]: s[1]} if s else {})} for foto, js, *s in passi], ensure_ascii=False))
