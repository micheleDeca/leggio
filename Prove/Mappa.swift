// La mappa del capitolo: i titoli in ordine, quello che ci mette Claude, e come ci si muove.

import AppKit
import WebKit

extension Prove {
    static func mappa() async throws {
        let finto = base.appendingPathComponent("finto-mappa"), cartella = base.appendingPathComponent("mappa")
        setenv("LEGGIO_CLAUDE", try claudeFinto(finto).path, 1)
        let lib = try Libreria(base: cartella)
        _ = try lib.cambiaImpostazioni(["lingua": "it"])
        Lingua.scegli("it")
        let id = try lib.nuovaPagina("Archivi distribuiti", in: nil), liscia = try lib.nuovaPagina("Senza titoli", in: nil)
        try lib.modifica(id, testo: appuntiChat, prima: lib.markdown(id))
        try lib.modifica(liscia, testo: "Una frase sola.", prima: lib.markdown(liscia))

        // Quello che arriva da fuori si ripulisce prima di salvarlo
        var fondo: [String: Any] = ["titolo": "in fondo"]
        for i in 0..<20 { fondo = ["titolo": "livello \(i)", "dentro": [fondo]] }
        let pulita = try lib.salvaMappa(id, ["rami": [["titolo": String(repeating: "a", count: 900), "emo": "🧭🧭🧭🧭🧭🧭", "breve": 3, "altro": "x"], ["breve": "senza nome"], fondo], "fatto": "oggi", "spia": 1])
        let rami = pulita?["rami"] as? [[String: Any]] ?? []
        uguale(rami.count, 2, "una voce senza titolo e senza chiave si scarta")
        vero((rami.first?["titolo"] as? String)?.count == 200 && (rami.first?["emo"] as? String)?.count == 4 && rami.first?["altro"] == nil && pulita?["spia"] == nil, "titoli troppo lunghi e campi sconosciuti si tolgono")
        var passi = 0, giu = rami.last
        while let g = giu { passi += 1; giu = (g["dentro"] as? [[String: Any]])?.first }
        uguale(passi, 8, "oltre otto livelli non si va")
        do { _ = try lib.salvaMappa(id, ["rami": []]); vero(false, "una mappa vuota va rifiutata") } catch { vero(true, "una mappa vuota va rifiutata") }
        try lib.salvaMappa(id, nil)
        vero(lib.mappa(id) == nil, "una mappa si può togliere")

        let ponte = Ponte(libreria: lib, interfaccia: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Interfaccia"))
        let finestra = Finestra(vista: ponte.vista, area: NSRect(x: -6000, y: 0, width: 1440, height: 900))
        finestra.orderBack(nil)
        func js(_ codice: String) async -> Any? {
            do { return try await ponte.vista.callAsyncJavaScript(aiuti + codice, arguments: [:], in: nil, contentWorld: .page) } catch {
                print("  ! JavaScript: \((error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error)")
                return nil
            }
        }
        func aspetta(_ codice: String, _ nome: String) async {
            for _ in 0..<100 {
                if (try? await ponte.vista.callAsyncJavaScript("return !!(\(codice))", arguments: [:], in: nil, contentWorld: .page)) as? Bool == true { return vero(true, nome) }
                try? await Task.sleep(for: .milliseconds(50))
            }
            vero(false, nome)
        }
        func testo(_ codice: String) async -> String { await js("return String(\(codice))") as? String ?? "(niente)" }
        /// Le colonne, da sinistra: i titoli di ognuna, con * su quello scelto.
        let colonne = "[...document.querySelectorAll('#capitolo .colonna')].map(c => [...c.querySelectorAll('.voce-mappa')].map(v => v.querySelector('b').textContent + (v.classList.contains('via') ? '*' : '')).join(',')).join(' > ')"
        func tasto(_ t: String) async { _ = await js("document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: '\(t)', bubbles: true, cancelable: true })); await pausa(30)") }

        await aspetta("document.body.classList.contains('pronta')", "l'interfaccia si apre")
        _ = await js("await Leggio.apri('\(liscia)'); document.querySelector('#cima [data-comando=mappa]').click(); await pausa(40)")
        vero(await testo("document.querySelector('#capitolo').textContent").contains("non ci sono titoli"), "senza titoli si dice perché la mappa è vuota")

        // Senza Claude: l'ordine degli appunti
        _ = await js("Leggio.mappa.chiudi(); await Leggio.apri('\(id)'); document.querySelector('#cima [data-comando=mappa]').click(); await pausa(60)")
        uguale(await testo(colonne), "Il modello*,Copie e replica,Coerenza,Compattazione", "subito si vedono i titoli, nell'ordine degli appunti")
        uguale(await testo("document.querySelector('#capitolo .azioni .primario').textContent"), "Metti in ordine con Claude", "e si può chiedere a Claude di metterli in ordine")

        // Con Claude
        _ = await js("document.querySelector('#capitolo .azioni .primario').click()")
        await aspetta("Leggio.app.pagina.mappa && !document.querySelector('#capitolo .avanza')", "Claude prepara la mappa")
        let chiesto = (try? String(contentsOf: finto.appendingPathComponent("domanda"), encoding: .utf8)) ?? ""
        vero(chiesto.contains("## [2] 🗄️ Copie e replica") && chiesto.contains("Con tre copie un nodo"), "Claude riceve tutta la pagina, con un numero davanti a ogni titolo")
        uguale(await testo(colonne), "Le basi*,Copie e replica > Il modello", "i blocchi hanno dentro i titoli giusti; doppioni e numeri inventati non entrano")
        uguale(await testo("document.querySelector('#capitolo .blocco small').textContent + '|' + document.querySelectorAll('#capitolo .fili path').length"), "Dove finiscono i dati|1", "ogni voce ha il suo riassunto, e una linea la unisce al blocco")
        vero((lib.mappa(id)?["rami"] as? [[String: Any]])?.count == 2, "la mappa è salvata")
        vero(await testo("document.querySelector('#capitolo .a-claude .stato').textContent").contains("Un titolo non è ancora passato da Claude"), "si dice che un titolo è rimasto senza riassunto")

        // Con la tastiera
        for t in ["ArrowRight", "ArrowRight"] { await tasto(t) }
        uguale(await testo(colonne), "Le basi*,Copie e replica > Il modello* > Coerenza*,Compattazione", "con le frecce si va verso il particolare, e il titolo saltato da Claude sta dopo quello che lo precede")
        await tasto("Enter")
        uguale(await testo("document.querySelector('#capitolo').hidden + ' ' + document.querySelector('#testo .lampo').textContent.trim()"), "true 🎚️Coerenza", "Invio chiude la mappa e porta al testo")
        _ = await js("document.querySelector('#avviso button').click(); await pausa(80)")
        uguale(await testo(colonne + " + document.querySelectorAll('#capitolo .qui').length"), "Le basi*,Copie e replica > Il modello* > Coerenza*,Compattazione1", "«Torna alla mappa» la riapre nel punto dove si sta leggendo")

        // Cercare
        _ = await js("const c = document.querySelector('.cerca-titolo input'); c.focus(); c.value = 'meta copie'; c.dispatchEvent(new Event('input')); await pausa(30)")
        uguale(await testo("document.querySelectorAll('.trovata').length"), "0", "gli accenti contano come nel testo")
        _ = await js("const c = document.querySelector('.cerca-titolo input'); c.value = 'metà copie'; c.dispatchEvent(new Event('input')); await pausa(30)")
        uguale(await testo("[...document.querySelectorAll('.trovata')].map(t => t.querySelector('i').textContent + ': ' + t.querySelector('b').textContent).join()"), "Le basi › Il modello: Coerenza", "si cerca anche nei riassunti, e si vede dove sta")
        await tasto("Escape")
        uguale(await testo("document.querySelector('#capitolo').hidden + ' ' + document.querySelectorAll('.colonna').length"), "false 3", "Esc prima svuota la ricerca")
        await tasto("Escape")
        uguale(await testo("document.querySelector('#capitolo').hidden"), "true", "poi chiude la mappa")

        // Clic: un blocco si apre, un titolo porta al testo
        _ = await js("Leggio.mappa.apri(); await pausa(40); document.querySelectorAll('#capitolo .blocco .va')[0].click(); await pausa(40)")
        uguale(await testo("document.querySelector('#capitolo').hidden"), "false", "un blocco fatto da Claude si apre e basta")
        _ = await js("document.querySelectorAll('#capitolo .blocco .va')[1].click(); await pausa(40)")
        uguale(await testo("document.querySelector('#capitolo').hidden + ' ' + document.querySelector('#testo .lampo').textContent.trim()"), "true 🗄️Copie e replica", "un titolo degli appunti porta al testo")

        // Col mouse: fermandosi si apre, passando di corsa o col dito no
        let sopra = "const v = [...document.querySelectorAll('#capitolo .blocco')], su = (n, tipo) => n.dispatchEvent(new PointerEvent('pointerenter', { pointerType: tipo })), scelto = () => document.querySelector('#capitolo .blocco.via b').textContent;"
        _ = await js("\(sopra) Leggio.mappa.apri(); await pausa(40)")
        uguale(await js("\(sopra) document.querySelectorAll('#capitolo .blocco .va')[0].click(); su(v[1], 'mouse'); v[1].dispatchEvent(new PointerEvent('pointerleave')); await pausa(220); const corsa = scelto(); su(v[1], 'touch'); await pausa(220); const dito = scelto(); su(v[1], 'mouse'); await pausa(220); return [corsa, dito, scelto()].join()") as? String, "Le basi,Le basi,Copie e replica", "fermandosi col mouse una voce si apre, di corsa e col dito no")
        _ = await js("Leggio.mappa.chiudi()")

        // Gli appunti cambiano: un titolo in più, uno in meno, uno spostato sotto un altro
        var nuovo = lib.markdown(id).replacingOccurrences(of: "## 🧱 Il modello", with: "## 🧱 Il modello\n\n### Un caso nuovo\n\nTre righe.").replacingOccurrences(of: "## 🎚️ Coerenza", with: "### 🎚️ Coerenza")
        nuovo = nuovo.replacingOccurrences(of: "## 🧹 Compattazione\n\n", with: "")
        try lib.modifica(id, testo: nuovo, prima: lib.markdown(id))
        _ = await js("await Leggio.apri('\(liscia)'); await Leggio.apri('\(id)'); Leggio.mappa.apri(); await pausa(60); document.querySelectorAll('#capitolo .apre')[1]?.click(); await pausa(40)")
        uguale(await testo(colonne), "Le basi*,Copie e replica > Il modello* > Un caso nuovo,Coerenza", "un titolo nuovo entra al suo posto, uno tolto sparisce, uno spostato tiene il riassunto")

        // Cambiarla, sbagliare, tornare indietro
        try "{\"type\":\"stream_event\",\"event\":{\"delta\":{\"type\":\"text_delta\",\"text\":\"# 🍀 Tutto | insieme\\\\n- 1 | a\\\\n- 2 | b\\\\n- 3 | c\\\\n- 4 | d\\\\n\"}}}\n{\"type\":\"result\",\"is_error\":false,\"result\":\"\"}\n".replacingOccurrences(of: "\\\\n", with: "\\n").write(to: finto.appendingPathComponent("risposta"), atomically: true, encoding: .utf8)
        _ = await js("const c = document.querySelector('#capitolo .a-claude input'); c.value = 'un blocco solo'; c.form.requestSubmit()")
        await aspetta("document.querySelectorAll('#capitolo .blocco').length === 1 && !document.querySelector('#capitolo .avanza')", "si può chiedere di cambiarla")
        let cambio = (try? String(contentsOf: finto.appendingPathComponent("domanda"), encoding: .utf8)) ?? ""
        vero(cambio.contains("# 🧭 Le basi | Dove finiscono i dati\\n- 1 | La chiave decide il nodo\\n-- 2 | \\n-- 4 | Metà delle copie più una\\n# 3 |") && cambio.contains("un blocco solo"), "Claude riceve la mappa di adesso e che cosa cambiare")
        _ = await js("document.querySelector('#avviso button').click(); await finche(() => document.querySelectorAll('#capitolo .blocco').length === 2)")
        uguale((lib.mappa(id)?["rami"] as? [[String: Any]])?.count, 2, "«Annulla» rimette quella di prima")
        try "{\"type\":\"stream_event\",\"event\":{\"delta\":{\"type\":\"text_delta\",\"text\":\"Non saprei.\"}}}\n{\"type\":\"result\",\"is_error\":false,\"result\":\"\"}\n".write(to: finto.appendingPathComponent("risposta"), atomically: true, encoding: .utf8)
        _ = await js("[...document.querySelectorAll('#capitolo .a-claude .pillola')].at(-1).click()")
        await aspetta("document.querySelector('#capitolo .guasto')", "se la risposta non è una mappa si dice")
        uguale((lib.mappa(id)?["rami"] as? [[String: Any]])?.count, 2, "e resta quella di prima")

        // Copia della libreria e Cestino
        let copia = base.appendingPathComponent("copia-mappa"), altra = try Libreria(base: base.appendingPathComponent("mappa-2"))
        try fm.createDirectory(at: copia, withIntermediateDirectories: true)
        try lib.esportaCopia([id], soloNote: false, in: copia)
        let z = base.appendingPathComponent("mappa.leggio")
        try comprimi(copia, in: z)
        _ = try altra.importa(z)
        vero(altra.pagine.contains { altra.mappa($0.id) != nil }, "la mappa viaggia con la copia della libreria")
        finestra.close()
    }
}
