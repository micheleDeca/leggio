import AppKit
import PDFKit
import UniformTypeIdentifiers
import WebKit

/// Il testo delle slide, per la ricerca. Ogni PDF si legge una volta sola.
actor TestiPDF {
    struct File { var id: String; var url: URL; var del: Date }
    private var letti: [String: (del: Date, slide: [String])] = [:]

    func leggi(_ file: [File]) -> [String: [String]] {
        for f in file where letti[f.id]?.del != f.del {
            guard let d = PDFDocument(url: f.url) else { continue }
            letti[f.id] = (f.del, (0..<d.pageCount).map { d.page(at: $0)?.string ?? "" })
        }
        return Dictionary(uniqueKeysWithValues: file.compactMap { f in letti[f.id].map { (f.id, $0.slide) } })
    }
}

/// La pagina web che disegna l'app: riceve i file trascinati e fa spostare la finestra dalla barra in alto.
final class VistaWeb: WKWebView {
    var suFile: (([URL]) -> Void)?
    var suTrascinamento: ((Bool) -> Void)?
    private(set) var ultimoClic: NSEvent?

    override func mouseDown(with evento: NSEvent) {
        ultimoClic = evento
        super.mouseDown(with: evento)
    }

    private func file(_ info: NSDraggingInfo) -> [URL] {
        let letti = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return letti.filter { Convertitore.estensioni.contains($0.pathExtension.lowercased()) || $0.hasDirectoryPath }
    }

    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        guard !file(info).isEmpty else { return super.draggingEntered(info) }
        suTrascinamento?(true)
        return .copy
    }

    override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation {
        file(info).isEmpty ? super.draggingUpdated(info) : .copy
    }

    override func draggingExited(_ info: NSDraggingInfo?) {
        suTrascinamento?(false)
        super.draggingExited(info)
    }

    override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
        let trovati = file(info)
        suTrascinamento?(false)
        guard !trovati.isEmpty else { return super.performDragOperation(info) }
        suFile?(trovati)
        return true
    }
}

/// Serve l'interfaccia e i file delle pagine sull'indirizzo interno leggio://app/…
final class Servitore: NSObject, WKURLSchemeHandler {
    let interfaccia: URL
    private let libreria: Libreria

    init(interfaccia: URL, libreria: Libreria) {
        self.interfaccia = interfaccia.standardizedFileURL
        self.libreria = libreria
    }

    static func tipo(_ file: URL) -> String {
        let est = file.pathExtension.lowercased()
        return tipi[est] ?? UTType(filenameExtension: est)?.preferredMIMEType ?? "application/octet-stream"
    }

    private static let tipi = ["html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8",
                               "mjs": "text/javascript; charset=utf-8", "json": "application/json; charset=utf-8", "css": "text/css; charset=utf-8",
                               "wasm": "application/wasm", "webmanifest": "application/manifest+json", "woff2": "font/woff2", "svg": "image/svg+xml"]

    func webView(_ vista: WKWebView, start richiesta: WKURLSchemeTask) {
        guard let url = richiesta.request.url, let file = percorso(url.path), let dati = try? Data(contentsOf: file) else {
            let url = richiesta.request.url ?? URL(string: "leggio://app/")!
            richiesta.didReceive(HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!)
            richiesta.didFinish()
            return
        }
        richiesta.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
            "Content-Type": Self.tipo(file), "Content-Length": "\(dati.count)", "Cache-Control": "no-store",
        ])!)
        richiesta.didReceive(dati)
        richiesta.didFinish()
    }

    func webView(_ vista: WKWebView, stop richiesta: WKURLSchemeTask) {}

    func percorso(_ indirizzo: String) -> URL? {
        let parti = indirizzo.split(separator: "/").map(String.init)
        // /pagine/<id>/<file>
        if parti.count == 3, parti[0] == "pagine", Libreria.idValido(parti[1]) {
            return dentro(libreria.cartella(parti[1]).appendingPathComponent("file"), parti[2])
        }
        // I testi nella lingua scelta: l'interfaccia li legge prima di disegnarsi.
        if parti == ["lingua.json"] { return dentro(interfaccia, "lingue/\(Lingua.codice).json") }
        return dentro(interfaccia, parti.isEmpty ? "index.html" : parti.joined(separator: "/"))
    }

    private func dentro(_ cartella: URL, _ nome: String) -> URL? {
        let file = cartella.appendingPathComponent(nome).standardizedFileURL
        return file.path.hasPrefix(cartella.standardizedFileURL.path + "/") ? file : nil
    }
}

/// Collega l'interfaccia (JavaScript) alla parte Mac (libreria, Claude, traduzione, finestra).
@MainActor
final class Ponte: NSObject, Ascoltatore, WKScriptMessageHandlerWithReply, WKNavigationDelegate, WKUIDelegate {
    let vista: VistaWeb
    let libreria: Libreria
    private let claude: Claude
    private let traduttore = Traduttore()
    private let testiPDF = TestiPDF()
    private let catalogo = Fonti()
    /// Quello che si è trovato cercando: per aggiungere un paper si dà la sua chiave, non un indirizzo qualsiasi.
    private var trovati: [String: Fonte] = [:]
    /// La cartella aperta nella finestra: i file trascinati finiscono lì.
    private var cartellaAperta: String?
    private let servitore: Servitore
    private let esporta = Esporta()
    /// La lingua è cambiata: i menu vanno rifatti.
    var suLingua: (() -> Void)?
    private(set) var server: Server!
    private(set) var pronto = false
    private var inAttesa: [URL] = []

    init(libreria: Libreria, interfaccia: URL) {
        self.libreria = libreria
        Lingua.cartella = interfaccia.appendingPathComponent("lingue")
        Lingua.scegli(libreria.impostazioni()["lingua"] as? String)
        claude = Claude(cartella: libreria.base.appendingPathComponent("Claude"))
        servitore = Servitore(interfaccia: interfaccia, libreria: libreria)
        let conf = WKWebViewConfiguration()
        conf.setURLSchemeHandler(servitore, forURLScheme: "leggio")
        conf.websiteDataStore = .nonPersistent()
        conf.preferences.isElementFullscreenEnabled = false
        vista = VistaWeb(frame: .zero, configuration: conf)
        super.init()
        conf.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "leggio")
        vista.navigationDelegate = self
        vista.uiDelegate = self
        vista.allowsMagnification = false
        vista.allowsBackForwardNavigationGestures = false
        vista.setValue(false, forKey: "drawsBackground")
        vista.suFile = { [weak self] in self?.importa($0, nelCorso: self?.cartellaAperta) }
        vista.suTrascinamento = { [weak self] in self?.manda("trascinamento", $0) }
        server = Server(archivio: libreria.base.appendingPathComponent("tablet.json"), file: { [servitore] in servitore.percorso($0) }) { [weak self] azione, corpo, chi, esito in
            self?.ricevi(azione, corpo, da: chi, esito)
        }
        server.suCambio = { [weak self] in if let self, pronto { manda("tablet", server.stato()) } }
        vista.load(URLRequest(url: URL(string: "leggio://app/index.html")!))
    }

    /// Avvisa gli altri schermi che qualcosa è cambiato.
    private func avvisaTutti(_ evento: String, _ dati: Any, tranne chi: Ascoltatore) {
        if chi !== self, pronto { manda(evento, dati) }
        for t in server.collegati where t !== chi { t.manda(evento, dati) }
    }

    // MARK: Dalla parte Mac all'interfaccia

    func manda(_ evento: String) { manda(evento, NSNull()) }

    func manda(_ evento: String, _ dati: Any) {
        vista.callAsyncJavaScript("window.Leggio?.ricevi(evento, dati)", arguments: ["evento": evento, "dati": dati],
                                  in: nil, in: .page, completionHandler: nil)
    }

    func importa(_ file: [URL], nelCorso corso: String? = nil) {
        guard pronto else { inAttesa += file; return }
        manda("importazione", file.first?.lastPathComponent ?? "")
        let libreria = self.libreria
        // La copia può durare qualche secondo: si lascia prima disegnare l'avviso.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            var totale = EsitoImportazione()
            var errori: [String] = []
            for f in file {
                do { totale += try libreria.importa(f, nelCorso: corso) } catch {
                    errori.append(error.localizedDescription)
                }
            }
            if let self { avvisaTutti("indice", indice(), tranne: self) }
            self?.manda("importato", ["nuove": totale.nuove, "aggiornate": totale.aggiornate, "mancanti": totale.mancanti, "note": totale.note,
                                      "contrasti": totale.contrasti, "letture": self?.libreria.letture() ?? [:], "ripassi": self?.libreria.ripassi() ?? [], "fonti": self?.fonti() ?? [:],
                                      "apri": totale.apri as Any? ?? NSNull(), "errori": errori + totale.saltati, "indice": self?.indice() ?? []])
        }
    }

    // MARK: Dall'interfaccia alla parte Mac

    func userContentController(_ c: WKUserContentController, didReceive messaggio: WKScriptMessage,
                               replyHandler rispondi: @escaping (Any?, String?) -> Void) {
        guard messaggio.frameInfo.isMainFrame, messaggio.frameInfo.securityOrigin.protocol == "leggio",
              let corpo = messaggio.body as? [String: Any], let azione = corpo["azione"] as? String else {
            rispondi(nil, "Messaggio non valido")
            return
        }
        ricevi(azione, corpo, da: self, rispondi)
    }

    /// Le richieste della finestra e quelle dei tablet passano tutte di qui.
    private func ricevi(_ azione: String, _ corpo: [String: Any], da chi: Ascoltatore, _ rispondi: @escaping (Any?, String?) -> Void) {
        if azione == "traduci" {
            let testo = corpo["testo"] as? String ?? "", l = lingueTraduzione
            Task {
                do {
                    let r = try await traduttore.traduci(testo, in: l.arrivo, altra: l.altra)
                    rispondi(["testo": r.testo, "da": r.da, "a": r.a], nil)
                } catch { rispondi(nil, error.localizedDescription) }
            }
            return
        }
        if azione == "lingueTraduzione" {
            let l = lingueTraduzione
            Task { rispondi(await traduttore.lingue(in: l.arrivo, altra: l.altra), nil) }
            return
        }
        if azione == "claudeEsci" {
            Task { do { try await Claude.esci(); rispondi(true, nil) } catch { rispondi(nil, error.localizedDescription) } }
            return
        }
        if azione == "claudeStato" {
            Task { rispondi(chi === self ? await Claude.stato() : (await Claude.stato()).filter { ["installato", "dentro"].contains($0.key) }, nil) }
            return
        }
        if azione == "esporta" {
            Task { do { rispondi(try await esporta(corpo), nil) } catch { rispondi(nil, error.localizedDescription) } }
            return
        }
        if ["cercaPaper", "aggiungiPaper", "trovaDati"].contains(azione) {
            Task { do { rispondi(try await paper(azione, corpo, da: chi), nil) } catch { rispondi(nil, error.localizedDescription) } }
            return
        }
        if azione == "testoPDF" {
            guard let p = libreria.pagina(corpo["id"] as? String ?? ""), let f = filePDF(p) else { return rispondi(nil, T("Questa pagina non c’è più.")) }
            Task { rispondi(await testiPDF.leggi([TestiPDF.File(id: p.id, url: f, del: p.aggiornata)])[p.id] ?? [], nil) }
            return
        }
        if azione == "testi" {
            let note = Dictionary(uniqueKeysWithValues: libreria.pagine.filter { $0.tipo == "nota" }.map { ($0.id, libreria.markdown($0.id)) })
            let pdf = libreria.pagine.compactMap { p in
                p.file.map { TestiPDF.File(id: p.id, url: libreria.cartella(p.id).appendingPathComponent("file").appendingPathComponent($0), del: p.aggiornata) }
            }
            Task { rispondi(["note": note, "slide": await testiPDF.leggi(pdf)], nil) }
            return
        }
        do { rispondi(try esegui(azione, corpo, da: chi), nil) } catch { rispondi(nil, error.localizedDescription) }
    }

    private func filePDF(_ p: Pagina) -> URL? { p.file.map { libreria.cartella(p.id).appendingPathComponent("file").appendingPathComponent($0) } }

    /// Le azioni che vanno in rete: cercare un paper, aggiungerlo, trovare i dati di un PDF.
    private func paper(_ azione: String, _ corpo: [String: Any], da chi: Ascoltatore) async throws -> Any? {
        func testo(_ chiave: String) -> String { corpo[chiave] as? String ?? "" }
        func unJSON(_ f: Fonte) throws -> [String: Any] {
            var o = try json(f) as? [String: Any] ?? [:]
            o["chiave"] = f.chiave
            o["qui"] = libreria.giàPresente(f)
            return o
        }
        switch azione {
        case "cercaPaper":
            let r = try await catalogo.cerca(testo("testo"), dove: testo("dove"))
            if trovati.count > 2000 { trovati = [:] }
            var visti = Set<String>()
            let unici = r.filter { visti.insert($0.chiave).inserted }
            for f in unici { trovati[f.chiave] = f }
            return try unici.map(unJSON)
        case "aggiungiPaper":
            guard let f = trovati[testo("chiave")] else { throw ErroreLeggio(T("Cerca di nuovo questo paper.")) }
            let dove = corpo["cartella"] as? String
            var pdf: Data?, motivo: String?
            if libreria.giàPresente(f).flatMap(libreria.pagina)?.tipo != "pdf" {
                do { pdf = try await catalogo.scarica(f) } catch { motivo = error.localizedDescription }
            }
            let id = try libreria.aggiungiPaper(f, pdf: pdf, in: dove)
            avvisaTutti("indice", indice(), tranne: chi)
            avvisaTutti("fonti", fonti(), tranne: chi)
            return ["id": id, "indice": indice(), "fonti": fonti(), "senzaPDF": (libreria.pagina(id)?.tipo == "pdf" ? nil : motivo) as Any? ?? NSNull()]
        default:
            guard let p = libreria.pagina(testo("id")), let file = filePDF(p) else { throw ErroreLeggio(T("Questa pagina non c’è più.")) }
            guard let f = try await catalogo.riconosci(file) else { return NSNull() }
            try libreria.salvaFonte(p.id, f)
            // Un PDF scaricato si chiama spesso «2023.emnlp-main.495»: prende il nome del paper, a meno che non lo si sia già cambiato.
            if p.titolo == p.file.map({ Libreria.titoloPDF(URL(fileURLWithPath: $0)) }) { try libreria.rinomina(p.id, f.titolo) }
            avvisaTutti("indice", indice(), tranne: chi)
            avvisaTutti("fonti", fonti(), tranne: chi)
            return ["indice": indice(), "fonti": fonti()]
        }
    }

    private func fonti() -> Any { (try? json(libreria.fonti())) ?? [:] }

    /// La lingua in cui si traduce, e quella di arrivo quando il testo è già in quella.
    private var lingueTraduzione: (arrivo: String, altra: String) {
        let i = libreria.impostazioni(), arrivo = i["traduciIn"] as? String ?? "app", altra = i["altraLingua"] as? String ?? "en"
        let a = arrivo == "app" ? Lingua.codice : arrivo
        return (a, altra == a ? (a == "en" ? "it" : "en") : altra)
    }

    private func esporta(_ corpo: [String: Any]) async throws -> Any? {
        let nome = corpo["nome"] as? String ?? "Leggio", est = corpo["est"] as? String ?? "", html = corpo["html"] as? String
        guard let finestra = vista.window else { return nil }
        if corpo["stampa"] as? Bool == true, let html { try await esporta.stampa(html, in: nil, su: finestra); return nil }
        guard ["md", "zip", "html", "docx", "pdf", "leggio", "tsv", "csv", "bib"].contains(est), let dove = await esporta.dove(nome, est, su: finestra) else { return nil }
        if let html { try await esporta.stampa(html, in: dove, su: finestra) }
        else if est == "leggio" { try esporta.copia(libreria, (corpo["pagine"] as? [String] ?? []).filter(Libreria.idValido), soloNote: corpo["soloNote"] as? Bool ?? false, in: dove) }
        else { try esporta.scrivi(corpo["file"] as? [[String: Any]] ?? [], comprimi: ["zip", "docx"].contains(est), in: dove) { [servitore] in servitore.percorso($0) } }
        return ["nome": dove.lastPathComponent, "percorso": dove.path]
    }

    private func esegui(_ azione: String, _ corpo: [String: Any], da chi: Ascoltatore) throws -> Any? {
        let tablet = chi !== self
        func testo(_ chiave: String) -> String { corpo[chiave] as? String ?? "" }
        func pagina() throws -> Pagina {
            guard Libreria.idValido(testo("id")), let p = libreria.pagina(testo("id")) else { throw ErroreLeggio(T("Questa pagina non c’è più.")) }
            return p
        }
        switch azione {
        case "avvio":
            if !tablet {
                pronto = true
                if !inAttesa.isEmpty { let file = inAttesa; inAttesa = []; importa(file) }
            }
            return ["indice": indice(), "stato": oggetto(libreria.stato(tablet: tablet)) ?? [:], "claude": Claude.trova() != nil,
                    "impostazioni": libreria.impostazioni(), "letture": libreria.letture(), "ripassi": libreria.ripassi(), "fonti": fonti(), "lingue": Lingua.disponibili(),
                    "tablet": (tablet ? NSNull() : server.stato()) as Any, "schermoIntero": !tablet && vista.window?.styleMask.contains(.fullScreen) == true]
        case "pagina":
            let p = try pagina()
            return ["md": libreria.markdown(p.id), "legami": try json(libreria.legami(p.id)), "segni": try libreria.note(p.id), "mancanti": libreria.mancanti(p.id),
                    "originale": libreria.originale(p.id) as Any? ?? NSNull(), "ripasso": libreria.ripasso(p.id) as Any? ?? NSNull(), "mappa": libreria.mappa(p.id) as Any? ?? NSNull()]
        case "salvaSegni":
            let p = try pagina()
            let note = try libreria.cambiaNote(p.id, cambiate: corpo["cambiati"] as? [[String: Any]] ?? [], tolte: corpo["tolti"] as? [String] ?? [])
            avvisaTutti("segni", ["id": p.id, "segni": note], tranne: chi)
        case "salvaLettura":
            let p = try pagina(), sua = try libreria.salvaLettura(p.id, corpo["lettura"] as? [String: Any] ?? [:])
            avvisaTutti("lettura", ["id": p.id, "lettura": sua], tranne: chi)
        case "salvaRipasso":
            let p = try pagina(), suo = try libreria.salvaRipasso(p.id, corpo["ripasso"] as? [String: Any])
            avvisaTutti("ripasso", ["id": p.id, "ripasso": suo as Any? ?? NSNull()], tranne: chi)
        case "salvaMappa":
            let p = try pagina(), sua = try libreria.salvaMappa(p.id, corpo["mappa"] as? [String: Any])
            avvisaTutti("mappa", ["id": p.id, "mappa": sua as Any? ?? NSNull()], tranne: chi)
        case "cartella":
            let p = try pagina()
            if !tablet { cartellaAperta = p.tipo == "cartella" ? p.id : nil }
            return libreria.confronto(p.id)
        case "fuoriCartella":
            if !tablet { cartellaAperta = nil }
        case "salvaConfronto":
            let p = try pagina(), tutto = try libreria.cambiaConfronto(p.id, corpo["confronto"] as? [String: Any] ?? [:])
            avvisaTutti("confronto", ["id": p.id, "confronto": tutto], tranne: chi)
            return tutto
        case "nuovaCartella":
            let id = try libreria.nuovaCartella(testo("nome"), in: corpo["genitore"] as? String, con: corpo["dentro"] as? [String] ?? [])
            avvisaTutti("indice", indice(), tranne: chi)
            return ["id": id, "indice": indice()]
        case "sposta":
            try libreria.sposta(corpo["pagine"] as? [String] ?? [], in: corpo["cartella"] as? String)
            avvisaTutti("indice", indice(), tranne: chi)
            return indice()
        case "rinomina":
            try libreria.rinomina(try pagina().id, testo("nome"))
            avvisaTutti("indice", indice(), tranne: chi)
            return indice()
        case "allegaPDF":
            allegaPDF(try pagina())
        case "modifica":
            let p = try pagina()
            try libreria.modifica(p.id, testo: testo("testo"), prima: testo("prima"), disegni: corpo["disegni"] as? [[String: String]] ?? [])
            avvisaTutti("indice", indice(), tranne: chi)
            return indice()
        case "nuovaPagina":
            let id = try libreria.nuovaPagina(testo("titolo"), in: corpo["genitore"] as? String)
            avvisaTutti("indice", indice(), tranne: chi)
            return ["id": id, "indice": indice()]
        case "salvaImpostazioni":
            var nuove = corpo["impostazioni"] as? [String: Any] ?? [:]
            if tablet { nuove["claude"] = nil }
            let prima = Lingua.codice, tutte = try libreria.cambiaImpostazioni(nuove)
            Lingua.scegli(tutte["lingua"] as? String)
            if Lingua.codice != prima { suLingua?() }
            avvisaTutti("impostazioni", ["impostazioni": tutte, "lingua": Lingua.codice], tranne: chi)
            return Lingua.codice
        case "claudeComando":
            return Claude.comando(testo("cosa"))
        case "claudeTerminale":
            NSWorkspace.shared.open(try Claude.copione(testo("cosa")))
        case "claudeChiave":
            let chiave = testo("chiave").trimmingCharacters(in: .whitespacesAndNewlines)
            guard chiave.isEmpty || Claude.chiaveValida(chiave) else { throw ErroreLeggio(T("Non sembra una chiave API di Anthropic: inizia con sk-ant-.")) }
            try Portachiavi.scrivi(chiave.isEmpty ? nil : chiave)
        case "mostraLibreria":
            NSWorkspace.shared.activateFileViewerSelecting([libreria.base])
        case "mostraFile":
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: testo("percorso"))])
        case "lingueSistema":
            if let u = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") { NSWorkspace.shared.open(u) }
        case "salvaStato":
            try libreria.salvaStato(JSONSerialization.data(withJSONObject: corpo["stato"] ?? [:], options: [.prettyPrinted, .sortedKeys]), tablet: tablet)
        case "tablet":
            switch testo("fai") {
            case "accendi": server.accendi()
            case "spegni": server.spegni()
            case "codice": try server.codiceDaCapo()
            default: break
            }
            return server.stato()
        case "scegliFile":
            scegliFile(corso: corpo["corso"] as? String)
        case "esempio":
            let cartella = servitore.interfaccia.appendingPathComponent("esempio")
            let suo = cartella.appendingPathComponent("\(Lingua.codice)/\(T("Benvenuto in Leggio")).md")
            importa([FileManager.default.fileExists(atPath: suo.path) ? suo : cartella.appendingPathComponent("en/Welcome to Leggio.md")])
        case "rimuovi":
            try libreria.rimuovi(try pagina().id)
            avvisaTutti("indice", indice(), tranne: chi)
            return indice()
        case "apriFile":
            let p = try pagina()
            let file = libreria.cartella(p.id).appendingPathComponent("file").appendingPathComponent(URL(fileURLWithPath: testo("file")).lastPathComponent)
            NSWorkspace.shared.activateFileViewerSelecting([file])
        case "apriLink":
            if let u = URL(string: testo("url")), ["https", "http", "mailto"].contains(u.scheme?.lowercased() ?? "") { NSWorkspace.shared.open(u) }
        case "copia":
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(testo("testo"), forType: .string)
        case "chiedi":
            let id = testo("richiesta")
            claude.chiedi(id: id, sistema: testo("sistema"), contenuto: corpo["contenuto"] as? [[String: Any]] ?? [],
                          modello: testo("modello"), impegno: ["low", "medium", "high"].contains(testo("impegno")) ? testo("impegno") : "medium") { evento in
                DispatchQueue.main.async {
                    switch evento {
                    case .testo(let t): chi.manda("claude", ["richiesta": id, "testo": t])
                    case .fine: chi.manda("claude", ["richiesta": id, "fine": true])
                    case .errore(let m): chi.manda("claude", ["richiesta": id, "errore": m])
                    }
                }
            }
        case "ferma":
            claude.ferma(testo("richiesta"))
        case "trascinaFinestra":
            if let clic = vista.ultimoClic { vista.window?.performDrag(with: clic) }
        case "ingrandisciFinestra":
            vista.window?.performZoom(nil)
        case "schermoIntero":
            vista.window?.toggleFullScreen(nil)
        case "errore":
            NSLog("Leggio, interfaccia: %@", testo("testo"))
        default:
            throw ErroreLeggio(T("Azione sconosciuta: {0}", azione))
        }
        return nil
    }

    private func indice() -> Any { (try? json(libreria.pagine)) ?? [] }

    private func json<T: Encodable>(_ v: T) throws -> Any {
        try JSONSerialization.jsonObject(with: Libreria.scrittore.encode(v))
    }

    private func oggetto(_ dati: Data?) -> Any? { dati.flatMap { try? JSONSerialization.jsonObject(with: $0) } }

    private func scegliFile(corso: String?) {
        let p = NSOpenPanel()
        p.message = T("Scegli l’export di Notion (.zip), una cartella o dei documenti: PDF, Word, PowerPoint, Markdown, EPUB, pagine web…")
        p.prompt = T("Importa")
        p.canChooseDirectories = true
        p.allowsMultipleSelection = true
        p.allowedContentTypes = [.folder] + Convertitore.estensioni.compactMap { UTType(filenameExtension: $0) }
        guard let finestra = vista.window else { return }
        p.beginSheetModal(for: finestra) { [weak self] r in
            if r == .OK { self?.importa(p.urls, nelCorso: corso) }
        }
    }

    /// Il PDF di un paper scaricato a mano, per esempio con l'accesso dell'università.
    private func allegaPDF(_ pagina: Pagina) {
        let p = NSOpenPanel()
        p.message = T("Scegli il PDF di «{0}».", pagina.titolo)
        p.prompt = T("Aggiungi")
        p.allowedContentTypes = [.pdf]
        guard let finestra = vista.window else { return }
        p.beginSheetModal(for: finestra) { [weak self] r in
            guard r == .OK, let self, let u = p.url else { return }
            do {
                try libreria.allega(Data(contentsOf: u), a: pagina.id)
                avvisaTutti("indice", indice(), tranne: self)
                manda("indice", indice())
            } catch { manda("avviso", error.localizedDescription) }
        }
    }

    func chiudi() {
        claude.fermaTutto()
        server.spegni()
    }

    // MARK: Navigazione

    /// Nella finestra vive solo l'interfaccia: ogni altro indirizzo si apre nel browser.
    func webView(_ v: WKWebView, decidePolicyFor azione: WKNavigationAction, decisionHandler decidi: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard let url = azione.request.url else { return decidi(.cancel) }
        if url.scheme == "leggio", url.host == "app", url.path == "/index.html" { return decidi(.allow) }
        if azione.navigationType == .linkActivated, ["https", "http", "mailto"].contains(url.scheme ?? "") { NSWorkspace.shared.open(url) }
        decidi(.cancel)
    }

    func webViewWebContentProcessDidTerminate(_ v: WKWebView) {
        pronto = false
        v.reload()
    }
}
