// Dal margine agli appunti: quanto legge Claude, le modifiche che propone, e una risposta messa dove si vuole.

import AppKit
import WebKit

extension Prove {
    static let appuntiChat = """
    # Archivi distribuiti

    ## 🧱 Il modello

    Ogni riga ha una chiave di partizione, che decide su quale nodo va.

    - La chiave di ordinamento decide l'ordine.

    ## 🗄️ Copie e replica

    Un keyspace contiene le tabelle e dice quante copie esistono di ogni riga.

    Con tre copie un nodo si può spegnere senza perdere niente.

    ## 🎚️ Coerenza

    Il quorum è la metà più uno delle copie.

    ## 🧹 Compattazione

    Le scritture finiscono in file che poi si fondono.
    """

    static func chat() async throws {
        let finto = base.appendingPathComponent("finto-chat"), cartella = base.appendingPathComponent("chat")
        setenv("LEGGIO_CLAUDE", try claudeFinto(finto).path, 1)
        let lib = try Libreria(base: cartella)
        _ = try lib.cambiaImpostazioni(["lingua": "it"])
        Lingua.scegli("it")
        let id = try lib.nuovaPagina("Archivi distribuiti", in: nil)
        try lib.modifica(id, testo: appuntiChat, prima: lib.markdown(id))
        let frasi = try lib.nuovaPagina("Quattro frasi", in: nil), pezzi = ["Il primo punto parla di nodi.", "Il secondo parla di copie.", "Il terzo parla di file.", "Il quarto parla di chiavi."]
        try lib.modifica(frasi, testo: pezzi.joined(separator: "\n\n"), prima: lib.markdown(frasi))
        let ponte = Ponte(libreria: lib, interfaccia: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Interfaccia"))
        let finestra = NSWindow(contentRect: NSRect(x: -6000, y: 0, width: 1200, height: 760), styleMask: [.borderless], backing: .buffered, defer: false)
        finestra.contentView = ponte.vista
        finestra.orderBack(nil)
        func js(_ codice: String) async -> Any? { await esegui(codice, in: ponte.vista) }
        func testo(_ codice: String) async -> String { await js("return String(\(codice))") as? String ?? "(niente)" }
        /// Quello che Claude risponderà alla prossima domanda.
        func risponde(_ t: String) throws {
            let riga = try JSONSerialization.data(withJSONObject: ["type": "stream_event", "event": ["delta": ["type": "text_delta", "text": t]]])
            try (String(decoding: riga, as: UTF8.self) + "\n{\"type\":\"result\",\"is_error\":false,\"result\":\"\"}\n").write(to: finto.appendingPathComponent("risposta"), atomically: true, encoding: .utf8)
        }
        /// La domanda come l'ha ricevuta Claude, senza le barre del JSON.
        func ricevuta() -> String {
            let d = (try? Data(contentsOf: finto.appendingPathComponent("domanda"))) ?? Data()
            let m = (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["message"] as? [String: Any]
            return ((m?["content"] as? [[String: Any]])?.last?["text"] as? String) ?? String(decoding: d, as: UTF8.self)
        }
        func chiedi(_ domanda: String) async {
            _ = await js("const s = Leggio.app.segni[0], n = s?.dialogo.length ?? 0; document.querySelector('#chiedi textarea').value = `\(domanda)`; document.querySelector('#chiedi').requestSubmit(); await finche(() => Leggio.app.segni[0]?.dialogo.length >= n + 2 && !document.querySelector('.risposta.viva')); await pausa(80)")
        }
        func md() async -> String { await testo("Leggio.app.pagina.md") }
        for _ in 0..<160 { if (try? await ponte.vista.evaluateJavaScript("document.body.classList.contains('pronta')")) as? Bool == true { break }; try? await Task.sleep(for: .milliseconds(50)) }
        _ = await js("await Leggio.apri('\(id)'); await pausa(150)")

        // Quanto legge
        try risponde("Vuol dire che i dati stanno su più nodi.")
        _ = await js("scegli('dice quante copie esistono'); Leggio.bolla.apriSelezione(); await pausa(80); document.body.dispatchEvent(new KeyboardEvent('keydown', { key: 's', bubbles: true })); await finche(() => Leggio.app.segni[0]?.dialogo.length === 2); await pausa(80)")
        var d = ricevuta()
        vero(d.contains("[§3] ## 🗄️ Copie e replica\n\n[§4] Un keyspace") && !d.contains("quorum") && !d.contains("partizione"), "su una frase Claude riceve la sua sezione, con i blocchi numerati")
        vero(d.contains("da §6 a §7: Coerenza") && d.contains("da §0 a §2: Il modello"), "e i titoli delle altre, per sapere dove aggiungere")
        uguale(await testo("document.querySelector('#chiedi .legge').textContent"), "Claude legge: questa sezione", "sotto le note si vede quanto legge")
        _ = await js("document.querySelector('[data-comando=contesto]').click(); await pausa(50); window.voci = document.querySelectorAll('.voce-contesto').length; document.querySelectorAll('.voce-contesto')[1].click(); Leggio.contesto.chiudi()")
        uguale(await testo("voci"), "4", "si sceglie fra quattro misure")
        await chiedi("E poi?")
        d = ricevuta()
        vero(d.contains("quorum") && d.contains("partizione") && !d.contains("si fondono"), "con una sezione prima e una dopo legge anche quelle")
        uguale(await testo("Leggio.contesto.misura(Leggio.app.segni[0]) + Leggio.contesto.misura({ id: 'altra', ancora: {} })"), "unasezione", "la scelta vale per questa nota, le prossime ripartono dalla solita")
        _ = await js("Leggio.contesto.apri(); await pausa(50); const c = n => document.querySelectorAll('.elenco-sezioni input')[n].click(); c(3); c(0); c(2); Leggio.contesto.chiudi()")
        await chiedi("E adesso?")
        d = ricevuta()
        vero(d.contains("si fondono") && d.contains("Un keyspace") && !d.contains("quorum è") && !d.contains("partizione"), "le sezioni si scelgono anche una per una")
        uguale(await testo("document.querySelector('#chiedi .legge').textContent"), "Claude legge: 2 sezioni scelte", "e si vede quante sono")

        // La stessa scelta nella barretta, mentre si chiede
        _ = await js("window.riga = () => [...document.querySelectorAll('#bolla .misure button')]; window.sulTesto = frase => { scegli(frase); Leggio.bolla.apriSelezione(); }; sulTesto('metà più uno'); await pausa(80)")
        uguale(await testo("riga().map(b => b.textContent + (b.ariaPressed === 'true' ? '*' : '')).join('|')"), "Questa sezione*|1 prima e dopo|2 prima e dopo|Tutta la pagina|Scegli…", "nella barretta si vede e si sceglie quanto legge")
        uguale(await testo("(() => { const q = document.querySelector('#bolla').getBoundingClientRect(); return [...document.querySelectorAll('#bolla button')].filter(b => { const r = b.getBoundingClientRect(); return r.right > q.right - 3 || r.left < q.left + 3 || r.bottom > q.bottom - 3; }).length; })()"), "0", "nessun tasto esce dalla barretta")
        _ = await js("riga()[3].click(); const prima = Leggio.app.segni.length; Leggio.bolla.azioni.spiega(); await finche(() => Leggio.app.segni.length > prima && Leggio.app.segni.at(-1).dialogo.length === 2); await pausa(80)")
        d = ricevuta()
        vero(d.contains("si fondono") && d.contains("partizione") && d.contains("quorum"), "e Spiega legge quello che si è scelto lì")
        uguale(await testo("document.querySelector('#chiedi .legge').textContent"), "Claude legge: tutta la pagina", "la nota se lo ricorda")
        _ = await js("Leggio.segni.elimina(Leggio.app.segni.at(-1)); sulTesto('metà più uno'); await pausa(50); riga()[4].click(); await pausa(30); const c = document.querySelectorAll('#bolla .elenco-sezioni input'); c[0].click(); await pausa(80)")
        uguale(await testo("riga().at(-1).textContent + document.querySelectorAll('#bolla .elenco-sezioni input:checked').length + getSelection().toString()"), "2 sezioni scelte2metà più uno", "le sezioni si spuntano lì, e il testo resta selezionato")
        _ = await js("sulTesto('si fondono'); await pausa(50)")
        uguale(await testo("riga().find(b => b.ariaPressed === 'true').textContent"), "Questa sezione", "a una frase nuova si riparte dalla misura solita")
        _ = await js("Leggio.bolla.chiudi(); getSelection().removeAllRanges(); Leggio.segni.mostra(Leggio.app.segni[0]); await pausa(50); Leggio.contesto.apri(); document.querySelectorAll('.voce-contesto')[3].click(); await pausa(30); document.querySelector('#contesto .vale .lega').click(); await pausa(30)")
        uguale(await testo("Leggio.app.preferenze.contesto + document.querySelectorAll('#contesto .vale .lega').length"), "tutto0", "e la misura solita si cambia da lì")
        _ = await js("Leggio.app.preferenze.contesto = 'sezione'; const s = Leggio.app.segni[0]; Leggio.segni.schede(); Leggio.contesto.chiudi()")

        // E nel pannello per aggiungere e cambiare
        try risponde("Una riga.")
        _ = await js("window.nelPannello = () => [...document.querySelectorAll('#scrivi .misure button')]; window.scelto = () => nelPannello().find(b => b.ariaPressed === 'true')?.textContent; window.manda = async () => { document.querySelector('.a-claude .riga input').value = 'Un esempio'; document.querySelector('.a-claude').requestSubmit(); await finche(() => !document.querySelector('#scrivi').classList.contains('al-lavoro')); await pausa(60); }; window.capoverso = inizio => [...document.querySelectorAll('#testo > p')].find(p => p.textContent.startsWith(inizio)); Leggio.scrivi.modifica({ blocco: capoverso('Un keyspace'), sotto: true }); await pausa(60)")
        uguale(await testo("nelPannello().map(b => b.textContent + (b.ariaPressed === 'true' ? '*' : '')).join('|')"), "Questa sezione*|1 prima e dopo|2 prima e dopo|Tutta la pagina|Scegli…", "anche aggiungendo testo si vede e si sceglie quanto legge")
        _ = await js("await manda()")
        d = ricevuta()
        vero(d.contains("Con tre copie") && !d.contains("quorum è") && !d.contains("partizione"), "di base legge la sezione")
        _ = await js("nelPannello()[3].click(); await manda()")
        d = ricevuta()
        vero(d.contains("si fondono") && d.contains("partizione") && d.contains("quorum è") && !d.contains("[§"), "con «Tutta la pagina» legge tutto")
        _ = await js("[...document.querySelectorAll('#scrivi .capo .scelta button')].at(-1).click(); await pausa(40)")
        uguale(await testo("scelto()"), "Tutta la pagina", "passando al disegno la scelta resta")
        _ = await js("nelPannello()[4].click(); await pausa(30); document.querySelectorAll('#scrivi .elenco-sezioni input')[0].click(); await pausa(30); document.querySelectorAll('#scrivi .elenco-sezioni input')[1].click(); await pausa(30)")
        uguale(await testo("nelPannello().at(-1).textContent + document.querySelectorAll('#scrivi .elenco-sezioni input:checked').length"), "2 sezioni scelte2", "e le sezioni si spuntano una per una")
        _ = await js("Leggio.scrivi.chiudi(); Leggio.scrivi.modifica({ blocco: capoverso('Un keyspace') }); await pausa(60)")
        uguale(await testo("scelto()"), "Questa sezione", "la volta dopo si riparte dalla misura solita")
        _ = await js("Leggio.scrivi.chiudi(); sulTesto('metà più uno'); await pausa(50); riga()[1].click(); Leggio.bolla.azioni.modifica(); await pausa(60)")
        uguale(await testo("scelto()"), "1 prima e dopo", "«Modifica» tiene quello che si è scelto nella barretta")
        _ = await js("Leggio.scrivi.chiudi(); Leggio.scrivi.modifica({ blocco: document.querySelector('#testo > h1'), sotto: true }); await pausa(60); nelPannello().find(b => b.textContent === 'Tutta la pagina').click(); await manda()")
        d = ricevuta()
        vero(d.contains("partizione") && d.contains("si fondono") && d.contains("L’inizio della pagina: "), "anche sotto il titolo legge la pagina, e sa di essere all'inizio")
        _ = await js("Leggio.scrivi.chiudi(); getSelection().removeAllRanges(); Leggio.segni.mostra(Leggio.app.segni[0]); await pausa(50)")

        // Le versioni: ogni risultato resta, e si torna a quello che piaceva di più
        let fogli = { (titolo: String) in "```svg\n<svg viewBox=\"0 0 640 300\"><title>\(titolo)</title><rect x=\"40\" y=\"40\" width=\"160\" height=\"60\" fill=\"#E3EFEA\"/></svg>\n```" }
        try risponde("Prima versione.")
        _ = await js("window.fai = async che => { document.querySelector('.a-claude .riga input').value = che; document.querySelector('.a-claude').requestSubmit(); await finche(() => !document.querySelector('#scrivi').classList.contains('al-lavoro')); await pausa(60); }; window.giro = () => { const g = document.querySelector('.versioni'), [i, a] = g.querySelectorAll('button'); return g.hidden ? 'niente' : `${i.disabled ? '' : '<'}${g.textContent}${a.disabled ? '' : '>'}`; }; window.passo = async n => { document.querySelectorAll('.versioni button')[n < 0 ? 0 : 1].click(); await pausa(40); }; window.scritto = () => document.querySelector('#scrivi textarea').value; Leggio.scrivi.modifica({ blocco: capoverso('Un keyspace'), sotto: true }); await pausa(60); await fai('Un esempio')")
        uguale(await testo("giro() + scritto()"), "nientePrima versione.", "con un risultato solo non c'è niente da sfogliare")
        try risponde("Seconda versione.")
        _ = await js("await fai('Più corto')")
        try risponde("Terza versione.")
        _ = await js("await fai('Più lungo')")
        uguale(await testo("giro()"), "<Versione 3 di 3", "ogni richiesta fa una versione")
        _ = await js("await passo(-1); await passo(-1)")
        uguale(await testo("giro() + scritto() + document.querySelector('#scrivi .stato').textContent"), "Versione 1 di 3>Prima versione.Avevi chiesto: «Un esempio»", "si torna indietro fino alla prima, e si vede che cosa si era chiesto")
        _ = await js("const a = document.querySelector('#scrivi textarea'); a.value = 'Prima versione, corretta.'; a.dispatchEvent(new Event('input')); await passo(1); await passo(-1)")
        uguale(await testo("scritto()"), "Prima versione, corretta.", "le correzioni a mano restano nella loro versione")
        try risponde("Quarta versione.")
        _ = await js("await fai('Con un numero')")
        vero(ricevuta().contains("Prima versione, corretta.") && !ricevuta().contains("Terza versione"), "un cambiamento parte dalla versione che si guarda")
        uguale(await testo("giro()"), "<Versione 4 di 4", "e non cancella quelle dopo")
        _ = await js("await passo(-1); await passo(-1); Leggio.scrivi.lascia(); await pausa(40)")
        uguale(await testo("Leggio.scrivi.aperto() + scritto()"), "trueSeconda versione.", "Esc non butta via le versioni senza chiedere")
        _ = await js("[...document.querySelectorAll('#scrivi .primario')].at(-1).click(); await finche(() => !Leggio.scrivi.aperto()); await pausa(120)")
        let scelta = await md()
        vero(scelta.contains("Seconda versione.") && !scelta.contains("Quarta versione"), "negli appunti va quella che si sta guardando")
        _ = await js("Leggio.scrivi.modifica({ blocco: capoverso('Seconda versione') }); await pausa(60)")
        uguale(await testo("giro()"), "<Versione 2 di 4>", "riaprendo quel pezzo si ritrovano tutte")
        _ = await js("Leggio.scrivi.chiudi(); document.querySelector('#avviso button').click(); await finche(() => !Leggio.app.pagina.md.includes('Seconda versione')); await pausa(100)")
        uguale(await md(), appuntiChat, "e Annulla rimette tutto com'era")

        // Lo stesso con un disegno già negli appunti
        try risponde(fogli("Uno"))
        _ = await js("Leggio.scrivi.modifica({ blocco: capoverso('Un keyspace'), sotto: true, disegno: true }); await pausa(60); await fai('Un disegno'); [...document.querySelectorAll('#scrivi .primario')].at(-1).click(); await finche(() => document.querySelector('#testo .disegnato')); await pausa(120)")
        try risponde(fogli("Due"))
        _ = await js("window.foglio = () => document.querySelector('#scrivi .lati > input').value + document.querySelectorAll('#scrivi .bozza img').length; Leggio.scrivi.modifica({ blocco: document.querySelector('#testo .disegnato') }); await pausa(80); [...document.querySelectorAll('#scrivi .stili button')][1].click(); await finche(() => document.querySelector('#scrivi').classList.contains('al-lavoro')); await finche(() => !document.querySelector('#scrivi').classList.contains('al-lavoro')); await pausa(60)")
        uguale(await testo("giro() + foglio()"), "<Versione 2 di 2Due1", "rifacendo un disegno la versione di prima resta")
        _ = await js("await passo(-1)")
        uguale(await testo("giro() + foglio() + document.querySelector('#scrivi .stato').textContent"), "Versione 1 di 2>Uno1Com’è adesso negli appunti.", "si rivede il disegno che c'è negli appunti")
        _ = await js("await passo(1); [...document.querySelectorAll('#scrivi .primario')].at(-1).click(); await finche(() => /Due/.test(Leggio.app.pagina.md)); await pausa(150); Leggio.scrivi.modifica({ blocco: document.querySelector('#testo .disegnato') }); await pausa(80); await passo(-1); [...document.querySelectorAll('#scrivi .primario')].at(-1).click(); await finche(() => /Uno/.test(Leggio.app.pagina.md)); await finche(() => document.querySelector('#testo .disegnato img')?.naturalWidth); await pausa(100)")
        let rimesso = await md()
        vero(rimesso.contains("![Uno](disegno-") && !rimesso.contains("![Due]"), "anche dopo averlo sostituito si può rimettere quello vecchio")
        vero(await js("return document.querySelector('#testo .disegnato img').naturalWidth > 0") as? Bool == true, "e si vede")
        _ = await js("Leggio.app.preferenze.disegno = 'schema'; Leggio.scrivi.modifica({ blocco: document.querySelector('#testo .disegnato') }); await pausa(80); [...document.querySelectorAll('#scrivi .azioni .pillola')].find(b => b.textContent === 'Togli dagli appunti').click(); await finche(() => !document.querySelector('#testo .disegnato')); await pausa(120)")
        uguale(await md(), appuntiChat, "tolto il disegno, gli appunti sono quelli di prima")
        _ = await js("Leggio.segni.mostra(Leggio.app.segni[0]); await pausa(50)")

        // Claude propone, la persona accetta
        let disegno = "Ecco come:\n\n```svg\n<svg viewBox=\"0 0 640 300\"><title>Tre nodi</title><rect x=\"40\" y=\"40\" width=\"160\" height=\"60\" fill=\"#E3EFEA\"/></svg>\n```"
        try risponde(disegno)
        await chiedi("Con un disegno")
        try risponde("Lo metto dopo il paragrafo.\n\n<modifica dopo=\"4\" con=\"disegno\"></modifica>")
        await chiedi("Mettimelo negli appunti sotto Copie e replica")
        vero(!ricevuta().contains("<modifica"), "a Claude non si ridanno i segni delle proposte di prima")
        uguale(await testo("document.querySelector('.proposta .capo').textContent + document.querySelectorAll('.proposta img').length"), "Da aggiungere in «Copie e replica»1", "la proposta dice dove va e mostra il disegno")
        uguale(await md(), appuntiChat, "finché non si accetta gli appunti non cambiano")
        _ = await js("document.querySelector('.proposta .primario').click(); await finche(() => document.querySelector('.proposta.fatta')); await pausa(100)")
        vero(await md().range(of: "di ogni riga\\.\\n\\n!\\[Tre nodi\\]\\(disegno-[0-9a-f]{16}\\.svg\\)\\n\\nCon tre copie", options: .regularExpression) != nil, "accettata, entra nel punto giusto")
        uguale(await testo("Leggio.app.segni[0].dialogo.at(-1).fatte.join() + document.querySelectorAll('#schede .domanda').length"), "04", "e la conversazione resta davanti")
        _ = await js("await Leggio.salvaTutto()")
        let salvata = (try lib.note(id).first?["dialogo"] as? [[String: Any]])?.last
        vero(salvata?["fatte"] as? [Int] == [0] && (salvata?["posti"] as? [String: String])?["4"] != nil, "sul disco si ricorda che cosa è già negli appunti")
        _ = await js("document.querySelector('#avviso button').click(); await finche(() => !document.querySelector('.proposta.fatta')); await pausa(100)")
        uguale(await md(), appuntiChat, "Annulla rimette gli appunti com'erano")
        uguale(await testo("document.querySelectorAll('.proposta .primario').length"), "1", "e la proposta si può accettare di nuovo")

        // Riscrivere il pezzo di cui parla la nota, dopo che i numeri dei blocchi sono cambiati
        try risponde("Più diretto.\n\n<modifica cambia=\"4\">Un keyspace tiene le tabelle e fissa il **numero di copie**.</modifica>")
        await chiedi("Riscrivi questo paragrafo")
        _ = await js("Leggio.scrivi.modifica({ blocco: document.querySelector('#testo > p'), sotto: true }); await pausa(80); const a = document.querySelector('#scrivi textarea'); a.value = 'Una riga in più.\\n\\nE un’altra.'; a.dispatchEvent(new Event('input')); [...document.querySelectorAll('#scrivi .primario')].at(-1).click(); await finche(() => Leggio.app.pagina.md.includes('Una riga in più')); await pausa(100); Leggio.segni.mostra(Leggio.app.segni[0]); await pausa(80)")
        _ = await js("[...document.querySelectorAll('.proposta.cambia .primario')].at(-1).click(); await finche(() => document.querySelector('.proposta.fatta')); await pausa(100)")
        let dopo = await md()
        vero(dopo.contains("replica\n\nUn keyspace tiene le tabelle e fissa il **numero di copie**.\n\nCon tre copie") && !dopo.contains("dice quante copie") && dopo.contains("Una riga in più."), "se nel frattempo si è aggiunto altro, cambia lo stesso il pezzo giusto")
        uguale(await testo("Leggio.app.segni[0].ancora.testo"), "Un keyspace tiene le tabelle e fissa il numero di copie.", "la nota segue il pezzo riscritto")
        _ = await js("document.querySelector('#avviso button').click(); await finche(() => Leggio.app.pagina.md.includes('dice quante copie')); await pausa(100)")
        uguale(await testo("Leggio.app.segni[0].ancora.testo"), "dice quante copie esistono", "e con Annulla torna sulla frase di prima")
        _ = await js("const p = [...document.querySelectorAll('#testo > p')].find(p => p.textContent.startsWith('Un keyspace')); Leggio.scrivi.modifica({ blocco: p }); await pausa(80); const a = document.querySelector('#scrivi textarea'); a.value = 'Un keyspace dice quante copie esistono, e altro.'; a.dispatchEvent(new Event('input')); [...document.querySelectorAll('#scrivi .primario')].at(-1).click(); await finche(() => Leggio.app.pagina.md.includes('e altro')); await pausa(100); Leggio.segni.mostra(Leggio.app.segni[0]); await pausa(80)")
        uguale(await testo("[document.querySelectorAll('.proposta.cambia .primario').length, [...document.querySelectorAll('.proposta.cambia')].at(-1).textContent.includes('Rifai la proposta')].join()"), "0,true", "se quel pezzo è cambiato non si sovrascrive: si chiede di rifarla")

        // Spostare: due modifiche insieme, annullate insieme
        let numero = Int(await testo("[...document.querySelectorAll('#testo > p')].find(p => p.textContent.startsWith('Con tre copie')).dataset.b")) ?? 0, prima = await md()
        try risponde("```xml\n<modifica togli=\"\(numero)\"/>\n```\n<modifica prima=\"\(numero - 2)\">[§\(numero)] Con tre copie un nodo si può spegnere senza perdere niente.</modifica>")
        await chiedi("Sposta la frase sulle tre copie prima del titolo")
        _ = await js("document.querySelector('.risposta > .azioni .primario').click(); await finche(() => document.querySelectorAll('.proposta.fatta').length === 2); await pausa(100)")
        vero(await md().contains("Con tre copie un nodo si può spegnere senza perdere niente.\n\n## 🗄️ Copie e replica\n\nUn keyspace dice quante copie esistono, e altro.\n\n## 🎚️"), "si sposta un pezzo accettando tutto insieme")
        _ = await js("document.querySelector('#avviso button').click(); await finche(() => !document.querySelector('.proposta.fatta')); await pausa(100)")
        uguale(await md(), prima, "e un solo Annulla rimette tutto")

        // Se gli manca un pezzo di pagina
        try risponde("La compattazione non la vedo.\n\n<allarga></allarga>")
        await chiedi("Correggi la parte sul quorum")
        let quante = await testo("Leggio.app.segni[0].dialogo.length")
        try risponde("Adesso la vedo.")
        _ = await js("document.querySelector('.leggi-tutto').click(); await finche(() => Leggio.app.segni[0].dialogo.at(-1).testo === 'Adesso la vedo.'); await pausa(80)")
        vero(ricevuta().contains("quorum è") && ricevuta().contains("partizione") && ricevuta().hasSuffix("Correggi la parte sul quorum"), "con un tasto rilegge tutta la pagina e risponde alla stessa domanda")
        uguale(await testo("Leggio.app.segni[0].dialogo.length"), quante, "al posto della risposta di prima")

        // Una risposta messa dove si vuole
        try risponde(disegno)
        await chiedi("Un altro disegno")
        _ = await js("[...document.querySelectorAll('.sotto-risposta button')].at(-1).click(); await pausa(80)")
        uguale(await testo("Leggio.metti.acceso() + [...document.querySelectorAll('#metti [aria-pressed=true]')].map(b => b.textContent).join()"), "trueSolo il disegno", "di una risposta con un disegno di solito si vuole il disegno")
        _ = await js("const h = [...document.querySelectorAll('#testo > h2')][1], r = h.getClientRects()[0]; h.dispatchEvent(new PointerEvent('pointermove', { bubbles: true, pointerType: 'mouse', clientX: r.left + 30, clientY: r.top + 3 })); await finche(() => !document.querySelector('#qui-va').hidden); window.vista = !document.querySelector('#qui-va').hidden; h.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, clientX: r.left + 30, clientY: r.top + 3 })); await finche(() => document.querySelector('#testo .disegnato')); await pausa(100)")
        vero(await testo("vista && !Leggio.metti.acceso()") == "true", "passandoci sopra si vede dove andrà")
        vero(await md().range(of: "!\\[Tre nodi\\]\\(disegno-[0-9a-f]{16}\\.svg\\)\\n\\n## 🗄️ Copie", options: .regularExpression) != nil, "un clic lo mette in quel punto")
        _ = await js("[...document.querySelectorAll('.sotto-risposta button')].at(-1).click(); await pausa(50); document.body.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }))")
        uguale(await testo("Leggio.metti.acceso()"), "false", "Esc lascia perdere")

        // Fuori da Leggio
        let fuori = await testo("Leggio.app.segni.map(s => s.dialogo.length).join()")
        _ = await js("await Leggio.salvaTutto()")
        let copia = base.appendingPathComponent("chat.leggio")
        try Esporta().copia(lib, [id], soloNote: false, in: copia)
        let altra = try Libreria(base: base.appendingPathComponent("chat-altrove"))
        _ = try altra.importa(copia)
        let arrivato = try altra.note(id).first?["dialogo"] as? [[String: Any]] ?? []
        uguale("\(arrivato.count)", fuori, "in una copia c'è tutta la conversazione")
        vero(arrivato.contains { $0["posti"] is [String: String] }, "con le proposte ancora da accettare")
        setenv("LEGGIO_SALVA", base.appendingPathComponent("chat-fuori").path, 1)
        try fm.createDirectory(at: base.appendingPathComponent("chat-fuori"), withIntermediateDirectories: true)
        uguale(await testo("await Leggio.esporta.esporta({ cosa: 'pagina', note: true, formato: 'html' })"), "true", "si esporta la pagina con la conversazione")
        let html = try fm.contentsOfDirectory(at: base.appendingPathComponent("chat-fuori"), includingPropertiesForKeys: nil).first.map { try String(contentsOf: $0, encoding: .utf8) } ?? ""
        vero(html.contains("numero di copie") && !html.contains("modifica dopo") && !html.contains("allarga"), "senza i segni che servono solo a Leggio")

        // Riaperta la pagina, ogni evidenziazione ha la sua conversazione: la risposta a una non finisce sulle altre
        func evidenziata(_ i: Int) -> [String: Any] {
            ["id": "frase-\(i)", "ancora": ["ini": 0, "fine": pezzi[i].count, "testo": pezzi[i], "prima": "", "dopo": ""] as [String: Any], "colore": "giallo", "nota": NSNull(), "dialogo": [Any](), "nelTesto": false, "creato": "2026-01-0\(i + 1)T10:00:00.000Z"]
        }
        try lib.cambiaNote(frasi, cambiate: [evidenziata(0), evidenziata(1)], tolte: [])
        try risponde("Solo per il primo punto.")
        _ = await js("await Leggio.apri('\(frasi)'); await pausa(150); window.dette = () => Leggio.app.segni.map(s => s.dialogo.length).join(); Leggio.segni.chiediSu(Leggio.app.segni[0]); await finche(() => Leggio.app.segni[0].dialogo.length === 2); await pausa(80)")
        uguale(await testo("dette()"), "2,0", "la spiegazione di un’evidenziazione resta solo su quella")
        _ = await js("await Leggio.salvaTutto()")
        uguale(try lib.note(frasi).map { "\(($0["dialogo"] as? [Any])?.count ?? -1)" }.joined(separator: ","), "2,0", "anche nel file delle note")
        // Lo stesso per quelle che arrivano mentre la pagina è aperta, prese su un tablet
        ponte.manda("segni", ["id": frasi, "segni": try lib.note(frasi) + [evidenziata(2), evidenziata(3)]])
        _ = await js("await finche(() => Leggio.app.segni.length === 4); Leggio.segni.chiediSu(Leggio.app.segni[2]); await finche(() => Leggio.app.segni[2].dialogo.length === 2); await pausa(80)")
        uguale(await testo("dette()"), "2,0,2,0", "e per quelle prese su un altro schermo")
        ponte.chiudi()
        finestra.orderOut(nil)
    }
}
