// Le prove di quello che va oltre gli export di Notion: altri formati, modifiche, copie, lingue, accesso a Claude, esportazioni.

import AppKit
import WebKit

extension Prove {
    // MARK: Formati

    static func pacchetto(_ nome: String, _ file: [String: String]) throws -> URL {
        let c = base.appendingPathComponent("pacco-\(nome)"), z = base.appendingPathComponent(nome)
        for (percorso, testo) in file { try scrivi(Data(testo.utf8), percorso, in: c) }
        try comprimi(c, in: z)
        return z
    }

    static func formati() throws {
        let l = try Libreria(base: base.appendingPathComponent("formati"))
        func entra(_ u: URL) throws -> String { let e = try l.importa(u); return e.apri.map(l.markdown) ?? "" }
        func scritto(_ nome: String, _ testo: String) throws -> URL { try scrivi(Data(testo.utf8), nome, in: base.appendingPathComponent("sciolti")); return base.appendingPathComponent("sciolti/\(nome)") }

        var t = try entra(scritto("Rete.html", "<html><head><title>Rete</title><script>window.bucato = 1</script></head><body><h1>Rete</h1><p>Testo <b>forte</b> e <a href='https://example.org'>link</a></p><ul><li>uno</li><li>due</li></ul><table><tr><th>a</th><th>b</th></tr><tr><td>1</td><td>2</td></tr></table></body></html>"))
        vero(t.contains("**forte**") && t.contains("[link](https://example.org)") && t.contains("- uno") && t.contains("| a | b |"), "pagina web: grassetti, link, elenchi e tabelle")
        vero(!t.contains("bucato"), "pagina web: gli script restano fuori")

        t = try entra(scritto("voti.csv", "materia;voto\n\"Reti; parte 1\";30\nBasi di dati;28\n"))
        vero(t.contains("| materia | voto |") && t.contains("| Reti; parte 1 | 30 |"), "tabella CSV con il punto e virgola")

        t = try entra(scritto("libero.txt", "Prima riga\n\n* non un elenco * ma testo\n"))
        vero(t.hasPrefix("# libero") && t.contains("Prima riga"), "un file di testo diventa una pagina con il suo nome")

        t = try entra(scritto("Quaderno.ipynb", ##"{"cells":[{"cell_type":"markdown","source":["# Regressione\n","Con $x^2$"]},{"cell_type":"code","source":["print(1+1)"],"outputs":[{"output_type":"stream","text":["2\n"]}]}],"metadata":{"language_info":{"name":"python"}},"nbformat":4,"nbformat_minor":5}"##))
        vero(t.contains("# Regressione") && t.contains("$x^2$") && t.contains("```python\nprint(1+1)") && t.contains("2"), "quaderno Jupyter: testo, codice e risultati")

        let w = "xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" xmlns:m=\"http://schemas.openxmlformats.org/officeDocument/2006/math\""
        t = try entra(pacchetto("Dispensa.docx", [
            "[Content_Types].xml": "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"/>",
            "word/document.xml": """
            <w:document \(w)><w:body>
            <w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Dispensa</w:t></w:r></w:p>
            <w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Forte</w:t></w:r><w:r><w:t xml:space="preserve"> e poi </w:t></w:r><m:oMath><m:f><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:oMath></w:p>
            <w:tbl><w:tr><w:tc><w:p><w:r><w:t>x</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>y</w:t></w:r></w:p></w:tc></w:tr></w:tbl>
            </w:body></w:document>
            """,
            "word/styles.xml": "<w:styles \(w)><w:style w:type=\"paragraph\" w:styleId=\"Heading1\"><w:name w:val=\"heading 1\"/></w:style></w:styles>"]))
        vero(t.contains("# Dispensa") && t.contains("**Forte** e poi $\\frac{a}{b}$") && t.contains("| x | y |"), "Word: titoli, grassetti, formule e tabelle")

        let p = "xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\""
        func diapositiva(_ titolo: String, _ punto: String) -> String {
            "<p:sld \(p)><p:cSld><p:spTree><p:sp><p:nvSpPr><p:nvPr><p:ph type=\"title\"/></p:nvPr></p:nvSpPr><p:txBody><a:p><a:r><a:t>\(titolo)</a:t></a:r></a:p></p:txBody></p:sp><p:sp><p:nvSpPr><p:nvPr><p:ph idx=\"1\"/></p:nvPr></p:nvSpPr><p:txBody><a:p><a:r><a:t>\(punto)</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>"
        }
        t = try entra(pacchetto("Lezione.pptx", [
            "ppt/presentation.xml": "<p:presentation \(p)><p:sldIdLst><p:sldId id=\"256\" r:id=\"rId2\"/><p:sldId id=\"257\" r:id=\"rId1\"/></p:sldIdLst></p:presentation>",
            "ppt/_rels/presentation.xml.rels": "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Target=\"slides/slide1.xml\"/><Relationship Id=\"rId2\" Target=\"slides/slide2.xml\"/></Relationships>",
            "ppt/slides/slide1.xml": diapositiva("Seconda", "dopo"), "ppt/slides/slide2.xml": diapositiva("Apertura", "prima")]))
        let apre = t.range(of: "Apertura")?.lowerBound, segue = t.range(of: "Seconda")?.lowerBound
        vero(apre != nil && segue != nil && apre! < segue! && t.contains("dopo"), "PowerPoint: le slide sono nell'ordine giusto")

        let e = try l.importa(pacchetto("Libro.epub", [
            "META-INF/container.xml": "<container xmlns=\"urn:oasis:names:tc:opendocument:xmlns:container\"><rootfiles><rootfile full-path=\"O/libro.opf\"/></rootfiles></container>",
            "O/libro.opf": "<package xmlns=\"http://www.idpf.org/2007/opf\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><metadata><dc:title>Il libro</dc:title></metadata><manifest><item id=\"a\" href=\"a.xhtml\" media-type=\"application/xhtml+xml\"/><item id=\"b\" href=\"b.xhtml\" media-type=\"application/xhtml+xml\"/></manifest><spine><itemref idref=\"a\"/><itemref idref=\"b\"/></spine></package>",
            "O/a.xhtml": "<html xmlns=\"http://www.w3.org/1999/xhtml\"><body><h1>Capitolo uno</h1><p>Comincia qui.</p></body></html>",
            "O/b.xhtml": "<html xmlns=\"http://www.w3.org/1999/xhtml\"><body><h1>Capitolo due</h1><p>Finisce qui.</p></body></html>"]))
        let tutto = l.pagine.map { l.markdown($0.id) }.joined()
        vero(e.nuove > 0 && tutto.contains("Comincia qui.") && tutto.contains("Finisce qui."), "EPUB: ci sono tutti i capitoli")

        try scrivi(png(), "Lavagna.png", in: base.appendingPathComponent("foto"))
        t = try entra(base.appendingPathComponent("foto/Lavagna.png"))
        vero(t.contains("!["), "una foto diventa una pagina con la figura")
        t = try entra(scritto("Rtf.rtf", #"{\rtf1\ansi {\b Forte} testo con $x_1 + y$ dentro.\par}"#))
        vero(t.contains("Forte") && t.contains("$x_1 + y$"), "RTF: il testo arriva e le formule scritte in LaTeX restano intere")

        let quante = l.pagine.count
        do { _ = try l.importa(scritto("strano.xyz", "boh")); vero(false, "un formato sconosciuto va rifiutato") } catch { vero(!error.localizedDescription.isEmpty, "un formato sconosciuto va spiegato") }
        do { _ = try l.importa(scritto("rotto.docx", "non è uno zip")); vero(false, "un Word rotto va rifiutato") } catch { vero(true, "") }
        uguale(l.pagine.count, quante, "un file rotto non lascia pagine a metà")
    }

    // MARK: Modifiche

    static func modifiche() throws {
        let partenza = "# L\n\nIl gatto nero dorme.\n\n- uno rosso\n- due verdi\n\nFine della lezione.\n"
        let mio = partenza.replacingOccurrences(of: "dorme.", with: "dorme molto.").replacingOccurrences(of: "uno rosso", with: "uno rosso scuro")
        var r = Fusione.fondi(base: partenza, mio: mio, nuovo: partenza.replacingOccurrences(of: "due verdi", with: "due verdi chiari") + "\nAggiunta.\n")
        uguale(r.contrasti, 0, "cambiamenti in punti diversi si uniscono da soli")
        uguale(r.testo, "# L\n\nIl gatto nero dorme molto.\n\n- uno rosso scuro\n- due verdi chiari\n\nFine della lezione.\n\nAggiunta.\n", "e ci sono tutti")
        r = Fusione.fondi(base: partenza, mio: mio, nuovo: partenza.replacingOccurrences(of: "nero dorme", with: "nero corre"))
        uguale(r.contrasti, 1, "lo stesso punto cambiato due volte è un contrasto")
        vero(r.testo.contains("dorme molto.") && r.testo.contains("nero corre.") && r.testo.components(separatedBy: "Fine della lezione.").count == 2, "si tengono le due versioni solo di quel punto")

        let l = try Libreria(base: base.appendingPathComponent("modifiche"))
        let f = base.appendingPathComponent("mod/Lezione.md")
        try scrivi(Data(partenza.utf8), "Lezione.md", in: f.deletingLastPathComponent())
        let id = try l.importa(f).apri!, prima = l.markdown(id)
        try l.modifica(id, testo: mio, prima: prima)
        uguale(l.markdown(id), mio, "la modifica è sul disco")
        uguale(l.originale(id), prima, "l'originale resta da parte")
        do { try l.modifica(id, testo: "altro", prima: prima); vero(false, "una modifica partita da un testo vecchio va rifiutata") } catch { uguale(l.markdown(id), mio, "un altro schermo non copre la modifica") }
        try Data((partenza + "\nAggiunta su Notion.\n").utf8).write(to: f)
        uguale(try l.importa(f).nuove, 0, "reimportando una pagina modificata non nasce un doppione")
        vero(l.markdown(id).contains("dorme molto.") && l.markdown(id).contains("Aggiunta su Notion."), "reimportando restano le proprie modifiche e arrivano le novità")
        try l.modifica(id, testo: l.originale(id)!, prima: l.markdown(id))
        vero(l.originale(id) == nil && !l.markdown(id).contains("dorme molto."), "si può rimettere la pagina originale")

        // Disegni
        let nome = "disegno-0123456789abcdef.svg", svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 640 300\"><title>Prova</title><rect width=\"9\" height=\"9\" fill=\"url(#a)\"/></svg>"
        let conDisegno = l.markdown(id) + "\n![Prova](\(nome))\n"
        try l.modifica(id, testo: conDisegno, prima: l.markdown(id), disegni: [["nome": nome, "testo": svg]])
        uguale(l.legami(id)[nome]?.file, nome, "un disegno diventa un file della pagina")
        uguale(try String(contentsOf: l.cartella(id).appendingPathComponent("file/\(nome)"), encoding: .utf8), svg, "ed è sul disco")
        for (n, t) in [("../fuori.svg", svg), ("disegno-0123456789abcdef.html", svg), (nome, svg.replacingOccurrences(of: "<rect", with: "<script>alert(1)</script><rect")), (nome, svg.replacingOccurrences(of: "<rect", with: "<rect onclick=\"x()\"")),
                       (nome, svg.replacingOccurrences(of: "url(#a)", with: "url(http://x.y)")), (nome, svg.replacingOccurrences(of: "<rect", with: "<image href=\"http://x.y/a.png\"/><rect")), (nome, "<svg><rect></svg>")] {
            vero(!Libreria.disegnoValido(nome: n, testo: t), "non è un disegno valido: \(n) \(t.dropFirst(82).prefix(40))")
        }
        try Data((partenza + "\nAltro ancora da Notion.\n").utf8).write(to: f)
        _ = try l.importa(f)
        vero(l.markdown(id).contains("![Prova](\(nome))") && l.markdown(id).contains("Altro ancora da Notion.") && fm.fileExists(atPath: l.cartella(id).appendingPathComponent("file/\(nome)").path) && l.legami(id)[nome] != nil, "reimportando la pagina il disegno resta")

        // Due modifiche nello stesso secondo: gli altri schermi devono accorgersi di tutt'e due.
        let com = l.markdown(id), scritta = { try String(data: Libreria.scrittore.encode(l.pagina(id)?.aggiornata), encoding: .utf8) ?? "" }
        var date = [try scritta()]
        for t in [com + "\nuna", com] { try l.modifica(id, testo: t, prima: l.markdown(id)); date.append(try scritta()) }
        uguale(Set(date).count, 3, "ogni modifica ha una data diversa")

        let nata = try l.nuovaPagina("Una mia", in: id)
        uguale(l.pagina(nata)?.genitore, id, "una pagina nuova sta dentro quella aperta")
        try l.modifica(nata, testo: "# Cambiata\n\nTesto.\n", prima: l.markdown(nata))
        uguale(l.pagina(nata)?.titolo, "Cambiata", "cambiando la prima riga cambia il titolo")
        do { _ = try l.nuovaPagina("  ", in: nil); vero(false, "una pagina senza titolo va rifiutata") } catch { vero(true, "") }
    }

    // MARK: Letture, copie, impostazioni

    static func copie() throws {
        let l = try Libreria(base: base.appendingPathComponent("copie"))
        _ = try l.importa(try export("copie"))
        let punto: [String: Any] = ["ini": 3, "testo": "ciao", "quanto": 0.4]
        _ = try l.salvaLettura(prima, ["qui": punto])
        let dopo = try l.salvaLettura(prima, ["segnalibro": punto, "altro": 1])
        vero(dopo["qui"] != nil && dopo["segnalibro"] != nil && dopo["altro"] == nil, "il segnalibro non cancella il punto di lettura")
        vero(try l.salvaLettura(prima, ["segnalibro": NSNull()])["segnalibro"] == nil, "il segnalibro si toglie")

        let ancora: [String: Any] = ["ini": 0, "fine": 4, "testo": "Test", "prima": "", "dopo": ""]
        try l.cambiaNote(prima, cambiate: [["id": "nota-uno", "nota": "la mia nota", "colore": "giallo", "importante": true, "dialogo": [] as [Any], "ancora": ancora]], tolte: [])
        let figura = "disegno-00112233445566ff.svg", forme = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 640 300\"><title>Prova</title><rect width=\"9\" height=\"9\"/></svg>"
        try l.modifica(prima, testo: l.markdown(prima) + "\n![Prova](\(figura))\n", prima: l.markdown(prima), disegni: [["nome": figura, "testo": forme]])
        let intera = base.appendingPathComponent("tutto.leggio"), sole = base.appendingPathComponent("note.leggio"), tutte = l.pagine.map(\.id)
        try Esporta().copia(l, tutte, soloNote: false, in: intera)
        try Esporta().copia(l, tutte, soloNote: true, in: sole)

        let altra = try Libreria(base: base.appendingPathComponent("altro-mac"))
        let e = try altra.importa(intera)
        vero(e.nuove == 4 && e.note == 1, "una copia porta pagine e note su un altro Mac")
        uguale(altra.markdown(prima), l.markdown(prima), "il testo è identico")
        uguale(altra.legami(prima)[figura].flatMap { try? String(contentsOf: altra.cartella(prima).appendingPathComponent("file/\($0.file ?? "")"), encoding: .utf8) }, forme, "e i disegni ci sono")
        vero((altra.letture()[prima] as? [String: Any])?["qui"] != nil, "e anche il punto di lettura")
        uguale(try altra.note(prima).first?["importante"] as? Bool, true, "e la stella delle evidenziazioni importanti")
        let ancoraUna = try altra.importa(intera)
        vero(ancoraUna.nuove == 0 && ancoraUna.note == 0, "importarla due volte non raddoppia niente")

        let compagno = try Libreria(base: base.appendingPathComponent("compagno"))
        _ = try compagno.importa(try export("compagno"))
        try compagno.cambiaNote(prima, cambiate: [["id": "sua-nota", "nota": "sua"]], tolte: [])
        uguale(try compagno.importa(sole).note, 1, "le sole note si aggiungono a quelle di un compagno")
        uguale(try compagno.note(prima).count, 2, "senza togliere le sue")

        // Una copia può venire da chiunque.
        let cattiva = try pacchetto("cattiva.leggio", ["leggio.json": #"{"formato":1,"soloNote":false,"pagine":[{"id":"../../fuori","titolo":"x","ordine":0,"tipo":"nota","aggiornata":"2026-01-01T00:00:00Z"}]}"#, "Pagine/x/pagina.md": "# x"])
        do { _ = try altra.importa(cattiva); vero(false, "una copia con un percorso finto va rifiutata") } catch { uguale(altra.pagine.count, 4, "una copia con un percorso finto non lascia niente") }

        _ = try l.cambiaImpostazioni(["stima": false])
        let i = try l.cambiaImpostazioni(["lingua": "en"])
        vero(i["stima"] as? Bool == false && i["lingua"] as? String == "en", "le impostazioni si aggiungono a quelle che ci sono")
        uguale(try Libreria(base: base.appendingPathComponent("copie")).impostazioni()["lingua"] as? String, "en", "e restano sul disco")
    }

    // MARK: Lingue

    /// Ogni testo mostrato deve esserci in ogni lingua, con gli stessi {0} {1}, e nessuna traduzione deve avanzare.
    static func lingue() throws {
        let qui = URL(fileURLWithPath: fm.currentDirectoryPath)
        func file(_ cartella: String, _ est: String) throws -> [String] {
            try fm.contentsOfDirectory(at: qui.appendingPathComponent(cartella), includingPropertiesForKeys: nil).filter { $0.pathExtension == est }.map { try String(contentsOf: $0, encoding: .utf8) }
        }
        func trovati(_ espressione: String, in testo: String) -> [String] {
            let r = try! NSRegularExpression(pattern: espressione), n = testo as NSString
            return r.matches(in: testo, range: NSRange(location: 0, length: n.length)).map {
                n.substring(with: $0.range(at: 1)).replacingOccurrences(of: "\\'", with: "'").replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\n", with: "\n")
            }
        }
        var chiavi: Set = ["giallo", "verde", "rosa", "azzurro"]
        for s in try file("Sorgenti", "swift") { chiavi.formUnion(trovati(#"\bT\("((?:[^"\\]|\\.)*)""#, in: s)) }
        chiavi.formUnion(trovati(#"\b(?:di|js|sezione)\("((?:[^"\\]|\\.)*)""#, in: try String(contentsOf: qui.appendingPathComponent("Sorgenti/App.swift"), encoding: .utf8)))
        for s in try file("Interfaccia/js", "js") { chiavi.formUnion(trovati(#"\b(?:t|tr)\('((?:[^'\\]|\\.)*)'"#, in: s)) }
        let html = try String(contentsOf: qui.appendingPathComponent("Interfaccia/index.html"), encoding: .utf8), corpo = String(html[html.range(of: "<body>")!.upperBound...])
        chiavi.formUnion(trovati(#"(?:title|aria-label|placeholder)="([^"]+)""#, in: corpo))
        chiavi.formUnion(trovati(#">([^<>]*[A-Za-zÀ-ú][^<>]*)<"#, in: corpo).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })

        let segnaposti = { (s: String) in Set(trovati(#"(\{\d\})"#, in: s)) }
        for u in try fm.contentsOfDirectory(at: qui.appendingPathComponent("Interfaccia/lingue"), includingPropertiesForKeys: nil) where u.pathExtension == "json" && u.lastPathComponent != "it.json" {
            let nome = u.lastPathComponent, voci = try JSONSerialization.jsonObject(with: Data(contentsOf: u)) as! [String: String]
            uguale(chiavi.subtracting(voci.keys).sorted(), [], "\(nome): testi senza traduzione")
            uguale(Set(voci.keys).subtracting(chiavi).subtracting(["@nome", "@codice"]).sorted(), [], "\(nome): traduzioni che non servono più")
            uguale(voci.filter { segnaposti($0.key) != segnaposti($0.value) }.keys.sorted(), [], "\(nome): valori persi nella traduzione")
            uguale(voci["@codice"], u.deletingPathExtension().lastPathComponent, "\(nome): il codice è quello del file")
            let esempio = qui.appendingPathComponent("Interfaccia/esempio/\(u.deletingPathExtension().lastPathComponent)")
            uguale((try? fm.contentsOfDirectory(atPath: esempio.path))?.contains("\(voci["Benvenuto in Leggio"] ?? "?").md"), true, "\(nome): c'è la pagina di esempio")
        }
    }

    // MARK: L'accesso a Claude

    static func accesso() async throws {
        let c = base.appendingPathComponent("accesso"), stato = c.appendingPathComponent("stato.json"), finto = c.appendingPathComponent("claude")
        setenv("LEGGIO_PORTACHIAVI", "leggio-prove-\(UUID().uuidString)", 1)
        defer { try? Portachiavi.scrivi(nil); unsetenv("LEGGIO_PORTACHIAVI") }
        setenv("LEGGIO_CLAUDE", finto.path, 1)
        uguale(await Claude.stato()["installato"] as? Bool, false, "senza il programma si dice che non è installato")
        try scrivi(Data("#!/bin/sh\necho \"$@\" >> '\(c.path)/comandi'\ncat '\(stato.path)'\n".utf8), "claude", in: c)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: finto.path)
        try Data(#"{"loggedIn":false}"#.utf8).write(to: stato)
        uguale(await Claude.stato()["dentro"] as? Bool, false, "installato ma senza accesso")
        try Data(#"{"loggedIn":true,"authMethod":"claude.ai","email":"persona@example.org","orgId":"segreto","subscriptionType":"pro"}"#.utf8).write(to: stato)
        let s = await Claude.stato()
        vero(s["dentro"] as? Bool == true && s["metodo"] as? String == "abbonamento" && s["piano"] as? String == "pro", "accesso con l'abbonamento")
        vero(!"\(s)".contains("persona@") && !"\(s)".contains("segreto"), "di chi è l'account non si sa niente")
        uguale(try String(contentsOf: c.appendingPathComponent("comandi"), encoding: .utf8).contains("log"), false, "controllando non si entra e non si esce")

        vero(Claude.chiaveValida("sk-ant-api03-abcdefghijklmnopqrstuvwx") && !Claude.chiaveValida("sk-ant-corta") && !Claude.chiaveValida("sk-ant-api03-abcdefghijklmnopqrstuvwx; rm"), "una chiave API si riconosce")
        try Portachiavi.scrivi("sk-ant-api03-abcdefghijklmnopqrstuvwx")
        uguale(await Claude.stato()["metodo"] as? String, "chiave", "con una chiave si usa quella")
        try Portachiavi.scrivi(nil)
        vero(!Portachiavi.piena, "la chiave si toglie")
        vero(Claude.comando("accedi")?.hasSuffix("auth login --claudeai") == true && Claude.comando("accediConsole")?.hasSuffix("--console") == true, "si entra con l'abbonamento, o con la Console se la si sceglie")

        // Chi ha un abbonamento ed entra con la Console paga due volte: si deve vedere, e si deve poter uscire.
        for (risposta, atteso) in [(#"{"loggedIn":true,"authMethod":"api_key"}"#, "consumo"), (#"{"loggedIn":true,"authMethod":"console_profile"}"#, "consumo"), (#"{"loggedIn":true,"authMethod":"nuovo","subscriptionType":"max"}"#, "abbonamento"),
                                   (#"{"loggedIn":true,"authMethod":"third_party"}"#, "altrove"), (#"{"loggedIn":true}"#, "altro")] {
            try Data(risposta.utf8).write(to: stato)
            uguale(await Claude.stato()["metodo"] as? String, atteso, "\(risposta) → \(atteso)")
        }
        try Portachiavi.scrivi("sk-ant-api03-abcdefghijklmnopqrstuvwx")
        try await Claude.esci()
        vero(try String(contentsOf: c.appendingPathComponent("comandi"), encoding: .utf8).hasSuffix("auth logout\n"), "uscire lo fa Claude Code")
        vero(Portachiavi.piena, "uscendo la chiave messa in Leggio resta: si toglie a parte")
        try scrivi(Data("#!/bin/sh\nexit 1\n".utf8), "claude", in: c)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: finto.path)
        do { try await Claude.esci(); vero(false, "un'uscita non riuscita si dice") } catch { vero(error.localizedDescription.contains("claude auth logout"), "un'uscita non riuscita si dice") }
    }

    // MARK: Interfaccia

    static func novita() async throws {
        let finto = base.appendingPathComponent("finto-novita"), salvati = base.appendingPathComponent("salvati")
        try fm.createDirectory(at: salvati, withIntermediateDirectories: true)
        setenv("LEGGIO_CLAUDE", try claudeFinto(finto).path, 1)
        setenv("LEGGIO_SALVA", salvati.path, 1)
        let lib = try Libreria(base: base.appendingPathComponent("novita"))
        _ = try lib.cambiaImpostazioni(["lingua": "it"])
        let interfaccia = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Interfaccia")
        var ponte = Ponte(libreria: lib, interfaccia: interfaccia)
        let finestra = NSWindow(contentRect: NSRect(x: -6000, y: 0, width: 1100, height: 700), styleMask: [.borderless], backing: .buffered, defer: false)
        finestra.contentView = ponte.vista
        finestra.orderBack(nil)
        func js(_ codice: String) async -> Any? {
            do { return try await ponte.vista.callAsyncJavaScript(aiuti + codice, arguments: [:], in: nil, contentWorld: .page) } catch {
                print("  ! JavaScript: \((error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error)")
                return nil
            }
        }
        func aspetta(_ codice: String, _ nome: String) async {
            for _ in 0..<160 {
                if (try? await ponte.vista.callAsyncJavaScript("return !!(\(codice))", arguments: [:], in: nil, contentWorld: .page)) as? Bool == true { return vero(true, nome) }
                try? await Task.sleep(for: .milliseconds(50))
            }
            vero(false, nome)
        }
        func testo(_ codice: String) async -> String { await js("return String(\(codice))") as? String ?? "(niente)" }
        await aspetta("document.body.classList.contains('pronta')", "l'interfaccia si apre")

        _ = await js("document.querySelector('[data-comando=esempio]').click()")
        await aspetta("Leggio.app.pagina?.titolo === 'Benvenuto in Leggio'", "la pagina di esempio si apre")
        uguale(await testo("document.querySelectorAll('#testo .errore').length"), "1", "nella pagina di esempio c'è una formula rotta, apposta")

        // Modificare
        _ = await js("const p = [...document.querySelectorAll('#testo > p')].find(p => p.textContent.startsWith('Meno del')); Leggio.scrivi.modifica({ blocco: p, sotto: true }); await pausa(80); const a = document.querySelector('#scrivi textarea'); a.value = 'Una mia riga con $z^2$.'; a.dispatchEvent(new Event('input')); [...document.querySelectorAll('#scrivi .primario')].at(-1).click(); await finche(() => Leggio.app.pagina.md.includes('Una mia riga')); await pausa(150)")
        vero(await testo("Leggio.app.pagina.md").contains("falsi positivi.\n\nUna mia riga con $z^2$.\n\n<aside>"), "il testo aggiunto va subito sotto il punto scelto")
        _ = await js("Leggio.scrivi.modifica({ blocco: [...document.querySelectorAll('#testo > p')].find(p => p.textContent.startsWith('Una mia')) }); await pausa(80); document.querySelector('.a-claude input').value = 'Più chiaro'; document.querySelector('.a-claude').requestSubmit(); await finche(() => document.querySelector('#scrivi textarea').value.startsWith('Risposta')); await finche(() => !document.querySelector('#scrivi').classList.contains('al-lavoro')); [...document.querySelectorAll('#scrivi .primario')].at(-1).click(); await finche(() => Leggio.app.pagina.md.includes('Risposta')); await pausa(150)")
        let domanda = (try? String(contentsOf: finto.appendingPathComponent("domanda"), encoding: .utf8)) ?? ""
        vero(domanda.contains("Più chiaro") && domanda.contains("Una mia riga"), "Claude riceve il pezzo da cambiare e la richiesta")
        vero(await testo("Leggio.app.pagina.md").contains("Risposta **finta** con $x^2$."), "la proposta entra negli appunti solo dopo il sì")
        _ = await js("document.querySelector('#avviso button').click(); await finche(() => !Leggio.app.pagina.md.includes('Risposta'))")
        vero(await testo("Leggio.app.pagina.md").contains("Una mia riga"), "Annulla rimette il testo di prima")

        // Un disegno, dai tasti sotto il paragrafo fino alla pagina
        _ = await js("const b = [...document.querySelectorAll('#testo > p')].find(p => p.textContent.startsWith('Una malattia')); Leggio.lettore.vaiA(b, { forza: true, subito: true }); await pausa(200); const r = b.getClientRects()[0]; b.dispatchEvent(new PointerEvent('pointermove', { bubbles: true, pointerType: 'mouse', clientX: r.left + 40, clientY: r.top + 8 })); await finche(() => !document.querySelector('#sotto-blocco').hidden)")
        uguale(await testo("[...document.querySelectorAll('#sotto-blocco button')].filter(b => b.offsetWidth).map(b => b.textContent.trim()).join()"), "Scrivi,Claude,Disegna", "sotto il paragrafo ci sono i tasti per aggiungere")
        _ = await js("document.querySelector('[data-comando=disegnaSotto]').click(); await pausa(80); document.querySelector('#scrivi .idee > button').click(); await finche(() => /disegno-/.test(document.querySelector('#scrivi textarea').value) && !document.querySelector('#scrivi').classList.contains('al-lavoro'))")
        let chiesto = (try? String(contentsOf: finto.appendingPathComponent("domanda"), encoding: .utf8)) ?? ""
        vero(chiesto.contains("<punto>\\nUna malattia colpisce") && chiesto.contains("Spiegalo con un’immagine"), "Claude sa qual è il paragrafo da spiegare")
        uguale(await testo("document.querySelector('#scrivi .lati > input').value"), "Due scatole", "la didascalia viene dal disegno")
        _ = await js("[...document.querySelectorAll('#scrivi .primario')].at(-1).click(); await finche(() => document.querySelector('#testo .disegnato img')?.naturalWidth); await pausa(150)")
        vero(await testo("Leggio.app.pagina.md").range(of: "essere malati\\?\\n\\n!\\[Due scatole\\]\\(disegno-[0-9a-f]{16}\\.svg\\)\\n\\n\\|", options: .regularExpression) != nil, "il disegno sta subito sotto quel paragrafo")
        for (aspetto, si) in [(NSAppearance.Name.darkAqua, "true"), (.aqua, "false")] {
            ponte.vista.appearance = NSAppearance(named: aspetto)
            await aspetta("document.documentElement.dataset.tema === 'auto' && getComputedStyle(document.querySelector('#testo .disegnato img')).filter.includes('invert') === \(si)", "col tema automatico il disegno segue il sistema (\(aspetto == .aqua ? "chiaro" : "scuro"))")
        }
        ponte.vista.appearance = nil
        let codice = await testo("await fetch(document.querySelector('#testo .disegnato img').src).then(r => r.text())")
        vero(!codice.contains("script") && !codice.contains("onload") && codice.contains("<rect"), "nel file ci sono solo forme e scritte")
        vero(Double(codice.firstMatch(of: #/viewBox="0 0 ([\d.]+)/#)?.1 ?? "0") ?? 0 > 660, "una scritta che esce allarga il foglio")
        vero((Double(codice.firstMatch(of: #/font-size="([\d.]+)"[^>]*>una scritta/#)?.1 ?? "99") ?? 99) < 17, "una scritta più larga del suo riquadro si stringe")
        _ = await js("Leggio.scrivi.modifica({ blocco: document.querySelector('#testo .disegnato') }); await pausa(80); document.querySelector('.a-claude input').value = 'Più grande'; document.querySelector('.a-claude').requestSubmit(); await finche(() => document.querySelector('#scrivi').classList.contains('al-lavoro')); await finche(() => !document.querySelector('#scrivi').classList.contains('al-lavoro'))")
        let ancora = (try? String(contentsOf: finto.appendingPathComponent("domanda"), encoding: .utf8)) ?? ""
        vero(ancora.contains("<disegno file=") && ancora.contains("\"type\":\"image\""), "per cambiarlo Claude riceve il disegno e come è venuto")

        // Gli stili: lo schema di sempre, con le icone, o un'illustrazione
        uguale(await testo("[...document.querySelectorAll('#scrivi .stili button')].map(b => b.textContent + (b.ariaPressed === 'true' ? '*' : '')).join()"), "Schema*,Con icone,Illustrazione", "si parte dallo schema, e si può scegliere altro")
        _ = await js("[...document.querySelectorAll('#scrivi .stili button')][1].click(); await finche(() => document.querySelector('#scrivi').classList.contains('al-lavoro')); await finche(() => !document.querySelector('#scrivi').classList.contains('al-lavoro')); await Leggio.salvaTutto()")
        let rifatto = (try? String(contentsOf: finto.appendingPathComponent("domanda"), encoding: .utf8)) ?? "", regole = (try? String(contentsOf: finto.appendingPathComponent("argomenti"), encoding: .utf8)) ?? ""
        vero(rifatto.contains("nello stile «Con icone»") && regole.contains("Lo stile di questo disegno è «Con icone»") && regole.contains("hard-drives"), "se il disegno c'è già, un clic lo fa rifare in quello stile")
        vero(String(decoding: lib.stato() ?? Data(), as: UTF8.self).contains("\"disegno\" : \"icone\""), "lo stile resta per la volta dopo")
        _ = await js("Leggio.app.preferenze.disegno = 'schema'; Leggio.scrivi.chiudi(); window.D = await import('/js/disegno.js')")
        _ = await js("window.fatto = D.finito('<svg viewBox=\"0 0 640 300\"><title>Icone</title><g stroke=\"#000\"><use href=\"#ic-database\" x=\"100\" y=\"80\" width=\"64\" height=\"64\" color=\"#3A6EA5\" data-altro=\"1\"/></g><use href=\"#ic-server\" x=\"620\" y=\"20\" width=\"60\" height=\"60\"/><use href=\"#ic-nonesiste\" x=\"1\" y=\"1\"/><text x=\"110\" y=\"128\" font-size=\"17\">una scritta coperta</text></svg>')")
        uguale(await testo("(fatto.codice.match(/data-icona=\"[^\"]+\"/g) ?? []).join() + /<use|data-altro/.test(fatto.codice)"), "data-icona=\"database\",data-icona=\"hard-drives\"false", "al posto dei nomi ci sono le figure, e quelle che non esistono spariscono")
        let conIcone = await testo("fatto.codice"), guai = await testo("fatto.guai.join()")
        vero(conIcone.contains("translate(100 80) scale(0.25)") && guai.contains("l'icona database copre la scritta"), "stanno al loro posto, e Leggio si accorge se coprono una scritta")
        vero(Double(conIcone.firstMatch(of: #/viewBox="0 0 ([\d.]+)/#)?.1 ?? "0") ?? 0 >= 669, "un'icona che esce allarga il foglio")
        let corto = await testo("D.contrai(fatto.codice)")
        vero(corto.contains("href=\"#ic-database\"") && corto.contains("color=\"#3A6EA5\"") && !corto.contains("<path") && corto.count < 900, "a Claude tornano solo i nomi")
        uguale(await testo("D.finito(D.contrai(fatto.codice)).codice === fatto.codice"), "true", "e rimettendole il disegno è identico")
        vero(Libreria.disegnoValido(nome: "disegno-0123456789abcdef.svg", testo: conIcone), "un disegno con le icone si può salvare")

        // La colonna delle note
        _ = await js("Leggio.segni.margine(true); await pausa(150)")
        let normale = await testo("document.querySelector('#margine').offsetWidth")
        uguale(normale, "372", "la colonna delle note parte larga come sempre")
        let bordo = "document.querySelector('#tira-note')", freccia = "dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowLeft', bubbles: true, cancelable: true }))"
        let dove = await testo("Leggio.lettore.misure().colonna")
        _ = await js("for (let i = 0; i < 3; i++) \(bordo).\(freccia); await pausa(200)")
        uguale(await testo("document.querySelector('#margine').offsetWidth + ' ' + document.querySelector('#schede').offsetWidth"), "444 444", "il bordo la allarga, e il contenuto con lei")
        uguale(await testo("Leggio.lettore.misure().colonna"), dove, "le frecce sul bordo non sfogliano la pagina")
        _ = await js("for (let i = 0; i < 40; i++) \(bordo).\(freccia); await pausa(200)")
        uguale(await testo("document.querySelector('#lettore').clientWidth"), "380", "al testo resta sempre il suo posto")
        _ = await js("document.querySelector('[data-comando=aspettoNote]').click(); await pausa(50); window.riquadro = document.querySelector('#aspetto-note').textContent; document.querySelectorAll('#aspetto-note .passo button')[1].click(); document.querySelectorAll('#aspetto-note .passo button')[1].click(); document.querySelectorAll('#aspetto-note .scelta button')[1].click()")
        let riquadro = await testo("riquadro")
        vero(!riquadro.contains("false") && riquadro.contains("14"), "il riquadro Aa delle note dice la grandezza")
        uguale(await testo("[Leggio.app.preferenze.noteCorpo, Leggio.app.preferenze.noteCarattere, Leggio.app.preferenze.corpo].join()"), "16,serif,17", "grandezza e carattere delle note non toccano quelli del testo")
        uguale(await testo("Math.round(parseFloat(getComputedStyle(document.querySelector('#chiedi textarea')).fontSize) * 10)"), "154", "il testo delle note cresce")
        _ = await js("document.querySelector('#aspetto-note .lega').click(); await pausa(200)")
        uguale(await testo("document.querySelector('#margine').offsetWidth + ' ' + getComputedStyle(document.querySelector('#chiedi textarea')).fontSize"), "372 13.5px", "e si rimettono le misure di partenza")
        _ = await js("Leggio.margine.chiudi(); Leggio.segni.margine(false)")

        // Scollegare Claude dalle Impostazioni
        let conto = base.appendingPathComponent("conto")
        try scrivi(Data("#!/bin/sh\ncase \"$2\" in logout) touch '\(conto.path)/uscito';; *) [ -f '\(conto.path)/uscito' ] && echo '{\"loggedIn\":false}' || echo '{\"loggedIn\":true,\"authMethod\":\"api_key\"}';; esac\n".utf8), "claude", in: conto)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: conto.appendingPathComponent("claude").path)
        setenv("LEGGIO_PORTACHIAVI", "leggio-prove-\(UUID().uuidString)", 1)
        setenv("LEGGIO_CLAUDE", conto.appendingPathComponent("claude").path, 1)
        _ = await js("Leggio.app.claude = null; Leggio.impostazioni.apri('claude')")
        await aspetta("document.querySelector('.stato-riga.consumo')?.textContent.includes('a consumo')", "le Impostazioni dicono che si paga a consumo")
        _ = await js("document.querySelector('.stato-riga .pillola').click()")
        vero(await testo("document.querySelector('.conferma').textContent").contains("anche nel Terminale") && !fm.fileExists(atPath: conto.appendingPathComponent("uscito").path), "prima di uscire si dice che cosa succede")
        _ = await js("document.querySelector('.conferma .primario').click()")
        await aspetta("!Leggio.app.claude?.dentro && document.querySelector('.passo-claude .primario')?.textContent === 'Accedi con l’abbonamento'", "scollegato, si può entrare con l'abbonamento")
        _ = await js("Leggio.impostazioni.chiudi(); Leggio.app.claude = null")
        unsetenv("LEGGIO_PORTACHIAVI")
        setenv("LEGGIO_CLAUDE", finto.appendingPathComponent("claude").path, 1)

        // Segnalibro, stima, ripresa
        _ = await js("Leggio.lettore.vaiA([...document.querySelectorAll('#testo h2')].find(h => h.textContent.includes('codice')), { forza: true, subito: true }); await pausa(500); document.querySelector('[data-comando=segnalibro]').click(); await pausa(100)")
        uguale(await testo("document.querySelector('#nastro').hidden"), "false", "il segnalibro si vede")
        vero(await testo("document.querySelector('#resta').textContent") != "", "la stima si vede")
        _ = await js("document.querySelector('#resta').click(); await pausa(100)")
        uguale(await testo("document.querySelector('#resta').textContent"), "", "con un clic la stima sparisce")
        let qui = await testo("Leggio.lettore.punto().testo")
        _ = await js("scegli('Fai clic sul tempo'); Leggio.bolla.azioni.nota(); await pausa(50); const n = document.querySelector('.scheda.sola .nota'); n.value = 'nota da esportare'; n.dispatchEvent(new Event('input')); Leggio.bolla.chiudi(); getSelection().removeAllRanges()")
        _ = await js("Leggio.lettore.vaiAlPunto(Leggio.app.letture[Leggio.app.pagina.id].segnalibro, { subito: true }); await pausa(500); await Leggio.salvaTutto()")

        // Esportare
        for (formato, segno) in [("docx", "word/document.xml"), ("html", "nota da esportare"), ("md", "nota da esportare"), ("tsv", "nota da esportare"), ("leggio", "leggio.json"), ("pdf", "%PDF")] {
            uguale(await testo("await Leggio.esporta.esporta({ cosa: 'pagina', note: true, formato: '\(formato)' })"), "true", "si esporta in \(formato)")
            let f = try fm.contentsOfDirectory(at: salvati, includingPropertiesForKeys: nil).first { $0.pathExtension == formato || formato == "md" && $0.pathExtension == "zip" }
            let dentro = f.map { u in ["docx", "leggio", "zip"].contains(u.pathExtension) ? (try? Convertitore.esegui("/usr/bin/unzip", ["-p", u.path])).map { String(decoding: $0, as: UTF8.self) + ((try? Convertitore.esegui("/usr/bin/unzip", ["-l", u.path])).map { String(decoding: $0, as: UTF8.self) } ?? "") } ?? "" : String(decoding: (try? Data(contentsOf: u)) ?? Data(), as: UTF8.self) } ?? ""
            vero(dentro.contains(segno), "il file \(formato) è quello giusto")
            if let suo = ["docx": "word/media/figura1.png", "html": "data:image/svg+xml", "md": ".svg", "leggio": "disegno-"][formato] { vero(dentro.contains(suo), "e ha dentro il disegno") }
        }
        ponte.chiudi()

        // Riaprendo si torna alla stessa riga, anche se la finestra è cambiata.
        finestra.setContentSize(NSSize(width: 760, height: 900))
        ponte = Ponte(libreria: try Libreria(base: base.appendingPathComponent("novita")), interfaccia: interfaccia)
        finestra.contentView = ponte.vista
        await aspetta("document.body.classList.contains('pronta')", "l'interfaccia si riapre")
        uguale(await testo("Leggio.lettore.siVede(Leggio.app.letture[Leggio.app.pagina.id].qui)"), "true", "si riapre dove si era rimasti (\(qui.prefix(20)))")
        vero(await testo("document.querySelector('#avviso').textContent").contains("Eri rimasto qui"), "e lo si dice")
        uguale(await testo("document.querySelector('#resta').textContent"), "", "la stima resta nascosta")

        // Cambiare lingua
        _ = await js("Leggio.impostazioni.apri('generale'); await pausa(80); const s = document.querySelector('#impostazioni select'); s.value = 'en'; s.dispatchEvent(new Event('change'))")
        await aspetta("document.documentElement.lang === 'en' && document.body.classList.contains('pronta') && Leggio.impostazioni.aperte()", "l'app passa all'inglese e torna alle impostazioni")
        vero(await testo("document.querySelector('#impostazioni').innerText").contains("When Leggio opens"), "i testi sono in inglese")
        uguale(T("Serve un titolo."), "It needs a title.", "anche quelli del Mac")
        _ = try lib.cambiaImpostazioni(["lingua": "it"])
        Lingua.scegli("it")
        ponte.chiudi()
        finestra.orderOut(nil)
    }
}
