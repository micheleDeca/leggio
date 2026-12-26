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
        uguale(await testo("document.querySelector('#chiedi .legge').textContent"), "Legge: questa sezione", "sotto le note si vede quanto legge")
        _ = await js("document.querySelector('[data-comando=contesto]').click(); await pausa(50); window.voci = document.querySelectorAll('.voce-contesto').length; document.querySelectorAll('.voce-contesto')[1].click(); Leggio.contesto.chiudi()")
        uguale(await testo("voci"), "4", "si sceglie fra quattro misure")
        await chiedi("E poi?")
        d = ricevuta()
        vero(d.contains("quorum") && d.contains("partizione") && !d.contains("si fondono"), "con una sezione prima e una dopo legge anche quelle")
        uguale(await testo("Leggio.app.preferenze.contesto"), "una", "la scelta vale anche per le prossime frasi")
        _ = await js("Leggio.contesto.apri(); await pausa(50); const c = n => document.querySelectorAll('.elenco-sezioni input')[n].click(); c(3); c(0); c(2); Leggio.contesto.chiudi()")
        await chiedi("E adesso?")
        d = ricevuta()
        vero(d.contains("si fondono") && d.contains("Un keyspace") && !d.contains("quorum è") && !d.contains("partizione"), "le sezioni si scelgono anche una per una")
        uguale(await testo("document.querySelector('#chiedi .legge').textContent"), "Legge: 2 sezioni scelte", "e si vede quante sono")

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
        ponte.chiudi()
        finestra.orderOut(nil)
    }
}
