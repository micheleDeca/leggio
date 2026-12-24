import CryptoKit
import Foundation
import libxml2

/// Un documento XML o HTML come albero. Le entità esterne e la rete restano fuori.
final class Nodo {
    let nome: String
    var att: [String: String] = [:]
    var figli: [Nodo] = []
    var testo = ""

    private init(_ nome: String) { self.nome = nome }

    static func xml(_ d: Data) -> Nodo? {
        let opzioni = XML_PARSE_RECOVER.rawValue | XML_PARSE_NOERROR.rawValue | XML_PARSE_NOWARNING.rawValue | XML_PARSE_NONET.rawValue
        return leggi(d) { xmlReadMemory($0, $1, nil, nil, Int32(opzioni)) }
    }

    static func html(_ d: Data) -> Nodo? {
        let opzioni = HTML_PARSE_RECOVER.rawValue | HTML_PARSE_NOERROR.rawValue | HTML_PARSE_NOWARNING.rawValue | HTML_PARSE_NONET.rawValue
        // Senza una dichiarazione si prova UTF-8, e se non lo è l'alfabeto occidentale.
        let codifica = String(data: d, encoding: .utf8) != nil ? "UTF-8" : "windows-1252"
        return leggi(d) { htmlReadMemory($0, $1, nil, codifica, Int32(opzioni)) }
    }

    private static func leggi(_ d: Data, _ apri: (UnsafePointer<CChar>?, Int32) -> xmlDocPtr?) -> Nodo? {
        guard d.count < Int(Int32.max), let doc = d.withUnsafeBytes({ apri($0.bindMemory(to: CChar.self).baseAddress, Int32(d.count)) }) else { return nil }
        defer { xmlFreeDoc(doc) }
        return xmlDocGetRootElement(doc).map(copia)
    }

    private static func copia(_ p: xmlNodePtr) -> Nodo {
        let n = Nodo(String(cString: p.pointee.name))
        var a = p.pointee.properties
        while let q = a {
            let prefisso = q.pointee.ns?.pointee.prefix.map { String(cString: $0) + ":" } ?? ""
            if let v = xmlNodeListGetString(p.pointee.doc, q.pointee.children, 1) {
                n.att[prefisso + String(cString: q.pointee.name)] = String(cString: v)
                xmlFree(v)
            } else { n.att[prefisso + String(cString: q.pointee.name)] = "" }
            a = q.pointee.next
        }
        var c = p.pointee.children
        while let q = c {
            switch q.pointee.type {
            case XML_ELEMENT_NODE: n.figli.append(copia(q))
            case XML_TEXT_NODE, XML_CDATA_SECTION_NODE:
                let t = Nodo("#")
                t.testo = q.pointee.content.map { String(cString: $0) } ?? ""
                n.figli.append(t)
            default: break
            }
            c = q.pointee.next
        }
        return n
    }

    subscript(_ nome: String) -> Nodo? { figli.first { $0.nome == nome } }
    func tutti(_ nome: String) -> [Nodo] { figli.flatMap { ($0.nome == nome ? [$0] : []) + $0.tutti(nome) } }
    var tuttoIlTesto: String { nome == "#" ? testo : figli.map(\.tuttoIlTesto).joined() }
    var classi: String { " \(att["class"] ?? "") " }
}

/// Trasforma in Markdown i documenti che non lo sono: Word, PowerPoint, EPUB, Jupyter, pagine web, testo, tabelle e immagini.
/// Da lì in poi seguono la stessa strada degli appunti di Notion.
struct Convertitore {
    static let documenti: Set = ["docx", "doc", "rtf", "odt", "pptx", "epub", "ipynb", "html", "htm"]
    static let immagini: Set = ["png", "jpg", "jpeg", "gif", "webp", "heic", "tiff", "tif"]
    /// Tutto quello che si può trascinare in Leggio.
    static let estensioni = ["zip", "leggio", "md", "markdown", "pdf", "txt", "csv", "tsv"] + documenti.sorted() + immagini.sorted()

    let origine: URL
    /// Solo da qui dentro si possono prendere immagini e allegati.
    let base: URL
    /// Dove si scrive: `<nome>.md` e `<nome>-file/`.
    let dove: URL
    let nome: String
    private let fm = FileManager.default

    init(_ origine: URL, base: URL, dove: URL) {
        self.origine = origine
        self.base = base.standardizedFileURL
        self.dove = dove
        var nome = origine.deletingPathExtension().lastPathComponent
        if FileManager.default.fileExists(atPath: dove.appendingPathComponent(nome + ".md").path) { nome += " (\(origine.pathExtension.lowercased()))" }
        self.nome = nome
    }

    private var titolo: String { Libreria.titoloPDF(URL(fileURLWithPath: "/" + Libreria.separaId(nome).nome + ".x")) }

    /// Restituisce le pagine scritte: una, oppure una per capitolo nei libri. La prima è la principale.
    func converti() throws -> [URL] {
        try fm.createDirectory(at: dove, withIntermediateDirectories: true)
        switch origine.pathExtension.lowercased() {
        case "docx": return [try scrivi(Word(self, aperto()).testo())]
        case "pptx": return [try scrivi(PowerPoint(self, aperto()).testo())]
        case "epub": return try libro(aperto())
        case "ipynb": return [try scrivi(quaderno())]
        case "html", "htm": return [try scrivi(DaHTML(self, origine.deletingLastPathComponent()).pagina(Data(contentsOf: origine)))]
        case "doc", "rtf", "odt": return [try scrivi(DaHTML(self, origine.deletingLastPathComponent()).pagina(conTextutil()))]
        case "csv", "tsv": return [try scrivi(tabella())]
        case "txt": return [try scrivi(leggiTesto().components(separatedBy: .newlines).map { DaHTML.protetto($0, aCapo: true) }.joined(separator: "\n"))]
        default: throw ErroreLeggio(T("Leggio non apre i file .{0}.", origine.pathExtension))
        }
    }

    /// Una pagina con tutte le immagini, una sotto l'altra.
    func album(_ file: [URL]) throws -> URL {
        try fm.createDirectory(at: dove, withIntermediateDirectories: true)
        return try scrivi(file.map { "![\(DaHTML.protetto(Libreria.titoloPDF($0)))](\(try immagine($0)))" }.joined(separator: "\n\n"))
    }

    private func scrivi(_ testo: String) throws -> URL {
        var t = testo.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw ErroreLeggio(T("In «{0}» non ho trovato testo da leggere.", origine.lastPathComponent)) }
        if !t.hasPrefix("# ") { t = "# \(titolo)\n\n" + t }
        let f = dove.appendingPathComponent(nome + ".md")
        try Self.livelli(t).write(to: f, atomically: true, encoding: .utf8)
        return f
    }

    /// Il titolo sta su `#`; i titoli delle sezioni si spostano perché il più alto sia `##`, come negli appunti.
    private static func livelli(_ testo: String) -> String {
        var righe = testo.components(separatedBy: "\n"), codice = false, titoli: [Int: Int] = [:]
        for (i, r) in righe.enumerated().dropFirst() {
            if r.trimmingCharacters(in: .whitespaces).hasPrefix("```") { codice.toggle() }
            if !codice, let m = r.range(of: "^#{1,6} ", options: .regularExpression) { titoli[i] = r.distance(from: m.lowerBound, to: m.upperBound) - 1 }
        }
        guard let minimo = titoli.values.min() else { return testo }
        for (i, l) in titoli { righe[i] = String(repeating: "#", count: min(4, max(2, l - minimo + 2))) + righe[i].dropFirst(l) }
        return righe.joined(separator: "\n")
    }

    // MARK: Immagini e allegati

    private var cartellaFile: URL { dove.appendingPathComponent(nome + "-file") }

    /// Mette un file accanto alla pagina e dà l'indirizzo da scrivere nel Markdown.
    func allega(_ dati: Data, _ nomeFile: String) throws -> String {
        // Il nome resta quello vero: ogni file sta in una cartella chiamata come il suo contenuto.
        let pulito = "\(SHA256.hash(data: dati).prefix(5).map { String(format: "%02x", $0) }.joined())/\(Libreria.nomeFile(nomeFile))"
        let f = cartellaFile.appendingPathComponent(pulito)
        try fm.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !fm.fileExists(atPath: f.path) { try dati.write(to: f) }
        return "\(nome)-file/\(pulito)".addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "/-._")))!
    }

    func immagine(_ f: URL) throws -> String {
        guard ["heic", "tiff", "tif"].contains(f.pathExtension.lowercased()) else { return try allega(Data(contentsOf: f), f.lastPathComponent) }
        // I browser dei tablet non le mostrano: diventano JPEG.
        let j = fm.temporaryDirectory.appendingPathComponent("leggio-\(UUID().uuidString).jpg")
        defer { try? fm.removeItem(at: j) }
        try Self.esegui("/usr/bin/sips", ["-s", "format", "jpeg", f.path, "--out", j.path])
        return try allega(Data(contentsOf: j), f.deletingPathExtension().lastPathComponent + ".jpg")
    }

    /// Un file citato dal documento, solo se sta dentro la cartella che si sta importando.
    func citato(_ scritto: String, da cartella: URL) -> URL? {
        let pulito = String(scritto.prefix { $0 != "#" && $0 != "?" })
        let u = cartella.appendingPathComponent(pulito.removingPercentEncoding ?? pulito).standardizedFileURL
        guard Libreria.norma(u.path).hasPrefix(Libreria.norma(base.path) + "/"), fm.fileExists(atPath: u.path),
              (try? u.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]))?.isRegularFile == true else { return nil }
        return u
    }

    // MARK: Attrezzi

    /// Nei Markdown scritti fuori da Notion (Obsidian, GitHub, Jupyter) si trovano un'intestazione YAML e immagini in HTML.
    static func pulisci(_ md: String) -> String {
        var t = md, titolo: String?
        if t.hasPrefix("---\n"), let fine = t.range(of: "\n---\n", range: t.index(t.startIndex, offsetBy: 3)..<t.endIndex) {
            let voci = t[t.startIndex..<fine.lowerBound].split(separator: "\n").dropFirst()
            // Fra due righe può esserci anche del testo normale: è un'intestazione solo se è fatta di "chiave: valore".
            if voci.allSatisfy({ $0.range(of: #"^([\w-]+:|\s|- |#)"#, options: .regularExpression) != nil }), !voci.isEmpty {
                titolo = voci.first { $0.lowercased().hasPrefix("title:") }.map { $0.dropFirst(6).trimmingCharacters(in: .init(charactersIn: " \"'")) }
                t = String(t[fine.upperBound...].drop(while: \.isNewline))
            }
        }
        if t.contains("<img") || t.contains("<fig") {
            var codice = false
            t = t.components(separatedBy: "\n").map { riga in
                if riga.trimmingCharacters(in: .whitespaces).hasPrefix("```") { codice.toggle() }
                guard !codice, riga.contains("<img") || riga.contains("<fig") || riga.contains("</fig") else { return riga }
                var r = riga.replacingOccurrences(of: #"</?figure[^>]*>"#, with: "", options: .regularExpression)
                    .replacingOccurrences(of: #"<figcaption[^>]*>(.*?)</figcaption>"#, with: "\n*$1*", options: .regularExpression)
                while let img = r.range(of: #"<img\s[^>]*>"#, options: .regularExpression), let n = Nodo.html(Data(r[img].utf8))?.tutti("img").first {
                    let src = n.att["src"] ?? ""
                    r.replaceSubrange(img, with: src.isEmpty ? "" : "![\(n.att["alt"] ?? "")](\(src.replacingOccurrences(of: " ", with: "%20")))")
                }
                return r
            }.joined(separator: "\n")
        }
        if let titolo, !titolo.isEmpty, !t.drop(while: \.isWhitespace).hasPrefix("# ") { t = "# \(titolo)\n\n\(t)" }
        return t
    }

    @discardableResult
    static func esegui(_ programma: String, _ argomenti: [String], da cartella: URL? = nil) throws -> Data {
        let p = Process(), uscita = Pipe()
        p.executableURL = URL(fileURLWithPath: programma)
        p.arguments = argomenti
        p.currentDirectoryURL = cartella
        p.environment = ["LC_ALL": "en_US.UTF-8", "HOME": NSHomeDirectory()]
        p.standardOutput = uscita
        p.standardError = FileHandle.nullDevice
        try p.run()
        let dati = uscita.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw ErroreLeggio(T("Non riesco a leggere questo documento: sembra rovinato o protetto.")) }
        return dati
    }

    /// Word, PowerPoint ed EPUB sono zip: si aprono in una cartella accanto, che sparisce con tutto il resto alla fine dell'importazione.
    private func aperto() throws -> URL {
        let c = dove.appendingPathComponent(".aperto-\(UUID().uuidString)")
        try fm.createDirectory(at: c, withIntermediateDirectories: true)
        try Libreria.scompatta(origine, in: c)
        return c.standardizedFileURL
    }

    private func conTextutil() throws -> Data { try Self.esegui("/usr/bin/textutil", ["-convert", "html", "-stdout", origine.path]) }

    private func leggiTesto() throws -> String {
        var codifica = String.Encoding.utf8
        let d = try Data(contentsOf: origine)
        return String(data: d, encoding: .utf8) ?? (try? String(contentsOf: origine, usedEncoding: &codifica)) ?? String(data: d, encoding: .windowsCP1252) ?? ""
    }

    // MARK: Tabelle

    static let righeMassime = 1000

    private func tabella() throws -> String {
        let testo = try leggiTesto(), prima = testo.prefix { !$0.isNewline }
        let divisore: Character = origine.pathExtension.lowercased() == "tsv" ? "\t" : [",", ";", "\t"].max { a, b in prima.filter { $0 == a }.count < prima.filter { $0 == b }.count }!
        var righe: [[String]] = [[""]], dentro = false
        for c in testo.replacingOccurrences(of: "\r\n", with: "\n") {
            if c == "\"" {
                dentro.toggle()
                // Due virgolette di fila dentro un campo sono una virgoletta.
                if dentro, righe[righe.count - 1].last?.isEmpty == false { righe[righe.count - 1][righe[righe.count - 1].count - 1].append(c) }
            } else if !dentro && c == divisore { righe[righe.count - 1].append("") }
            else if !dentro && c.isNewline { righe.append([""]) }
            else { righe[righe.count - 1][righe[righe.count - 1].count - 1].append(c) }
        }
        righe.removeAll { $0 == [""] }
        let resto = righe.count - 1 - Self.righeMassime
        return DaHTML.tabella(righe.prefix(Self.righeMassime + 1).map { $0.map { DaHTML.protetto($0) } })
            + (resto > 0 ? "\n\n*" + T("Altre {0} righe non mostrate.", resto) + "*" : "")
    }

    // MARK: Jupyter

    private func quaderno() throws -> String {
        guard let o = try JSONSerialization.jsonObject(with: Data(contentsOf: origine)) as? [String: Any], let celle = o["cells"] as? [[String: Any]] else {
            throw ErroreLeggio(T("Non riesco a leggere questo documento: sembra rovinato o protetto."))
        }
        let meta = o["metadata"] as? [String: Any]
        let lingua = (meta?["language_info"] as? [String: Any])?["name"] as? String ?? (meta?["kernelspec"] as? [String: Any])?["language"] as? String ?? "python"
        func unito(_ v: Any?) -> String { (v as? [String])?.joined() ?? v as? String ?? "" }
        func codice(_ t: String, _ l: String = "") -> String {
            let recinto = t.contains("```") ? "~~~~" : "```"
            return "\(recinto)\(l)\n\(t.trimmingCharacters(in: .newlines))\n\(recinto)"
        }
        var fuori: [String] = []
        for c in celle {
            var testo = Self.pulisci(unito(c["source"]))
            if c["cell_type"] as? String == "markdown" {
                for (nome, dati) in c["attachments"] as? [String: [String: String]] ?? [:] {
                    if let b = dati.values.first, let d = Data(base64Encoded: b, options: .ignoreUnknownCharacters) { testo = testo.replacingOccurrences(of: "attachment:\(nome)", with: try allega(d, nome)) }
                }
                // Le immagini citate si portano dietro.
                for scritto in Libreria.collegamenti(testo) where !scritto.contains("://") {
                    if let f = citato(scritto, da: origine.deletingLastPathComponent()) { testo = testo.replacingOccurrences(of: "](\(scritto))", with: "](\(try immagine(f)))") }
                }
                fuori.append(testo)
            } else if !testo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                fuori.append(codice(testo, c["cell_type"] as? String == "code" ? lingua : ""))
                for u in c["outputs"] as? [[String: Any]] ?? [] {
                    let dati = u["data"] as? [String: Any] ?? [:]
                    if let (tipo, b) = ["image/png", "image/jpeg"].lazy.compactMap({ t in dati[t].map { (t, unito($0)) } }).first, let d = Data(base64Encoded: b, options: .ignoreUnknownCharacters) {
                        fuori.append("![](\(try allega(d, tipo == "image/png" ? "figura.png" : "figura.jpg")))")
                    } else if let h = dati["text/html"], unito(h).contains("<table") { fuori.append(try DaHTML(self, origine.deletingLastPathComponent()).pagina(Data(unito(h).utf8))) }
                    else if let l = dati["text/latex"] { fuori.append(unito(l)) }
                    else {
                        let t = (unito(u["text"]) + unito(dati["text/plain"])).replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
                        if !t.isEmpty { fuori.append(codice(t.split(separator: "\n", omittingEmptySubsequences: false).prefix(60).joined(separator: "\n"))) }
                    }
                }
            }
        }
        return fuori.joined(separator: "\n\n")
    }

    // MARK: EPUB

    private func libro(_ c: URL) throws -> [URL] {
        let rovinato = ErroreLeggio(T("Non riesco a leggere questo documento: sembra rovinato o protetto."))
        guard let indice = Nodo.xml((try? Data(contentsOf: c.appendingPathComponent("META-INF/container.xml"))) ?? Data())?.tutti("rootfile").first?.att["full-path"],
              !indice.contains(".."), let opf = Nodo.xml((try? Data(contentsOf: c.appendingPathComponent(indice))) ?? Data()) else { throw rovinato }
        let qui = c.appendingPathComponent(indice).deletingLastPathComponent()
        let file = Dictionary(opf.tutti("item").compactMap { i in i.att["id"].flatMap { id in i.att["href"].map { (id, $0) } } }, uniquingKeysWith: { a, _ in a })
        let sommario = opf.tutti("item").first { $0.att["properties"]?.contains("nav") == true }?.att["id"]
        let titoloLibro = opf.tutti("title").first?.tuttoIlTesto.trimmingCharacters(in: .whitespacesAndNewlines) ?? titolo
        let capitoli = dove.appendingPathComponent(nome)
        var fatti: [URL] = [], voci = ""
        for r in opf.tutti("itemref") {
            guard let href = r.att["idref"].flatMap({ file[$0] }) else { continue }
            let u = qui.appendingPathComponent(href.removingPercentEncoding ?? href).standardizedFileURL
            guard u.path.hasPrefix(c.path + "/"), let d = try? Data(contentsOf: u) else { continue }
            let n = String(format: "%02d", fatti.count + 1)
            let v = Convertitore(URL(fileURLWithPath: "/\(n).x"), base: c, dove: capitoli)
            let testo = try DaHTML(v, u.deletingLastPathComponent()).pagina(d)
            // L'indice fatto dal programma, la copertina e le pagine bianche non sono capitoli.
            guard r.att["idref"] != sommario, testo.contains(where: \.isLetter) && (!testo.hasPrefix("![") || !fatti.isEmpty) || testo.contains("![") && !fatti.isEmpty else { continue }
            let suo = testo.split(separator: "\n").first { $0.hasPrefix("#") }.map { $0.drop { $0 == "#" || $0 == " " } }.map(String.init) ?? T("Parte {0}", fatti.count + 1)
            try fm.createDirectory(at: capitoli, withIntermediateDirectories: true)
            fatti.append(try v.scrivi(testo.hasPrefix("# ") ? testo : "# \(suo)\n\n" + testo))
            let cartella = nome.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
            voci += "[\(suo)](\(cartella)/\(n).md)\n\n"
        }
        guard !fatti.isEmpty else { throw rovinato }
        return [try scrivi("# \(titoloLibro)\n\n" + voci)] + fatti
    }
}

// MARK: - HTML

struct DaHTML {
    let c: Convertitore
    let cartella: URL
    init(_ c: Convertitore, _ cartella: URL) { self.c = c; self.cartella = cartella }

    private static let salta: Set = ["script", "style", "head", "nav", "noscript", "template", "svg", "button", "iframe", "object", "form"]
    private static let blocchi: Set = ["p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "li", "table", "pre", "blockquote", "hr", "figure", "section", "article", "main",
                                       "header", "footer", "aside", "details", "summary", "dl", "dt", "dd", "body", "html", "center", "address", "figcaption", "tbody", "thead"]

    func pagina(_ d: Data) throws -> String {
        guard let r = Nodo.html(d) else { throw ErroreLeggio(T("Non riesco a leggere questo documento: sembra rovinato o protetto.")) }
        let corpo = r.tutti("article").count == 1 ? r.tutti("article")[0] : r["body"] ?? r
        var t = try blocco(corpo.figli)
        if !t.hasPrefix("# "), let titolo = r["head"]?["title"]?.tuttoIlTesto.trimmingCharacters(in: .whitespacesAndNewlines), !titolo.isEmpty { t = "# \(Self.protetto(titolo))\n\n" + t }
        return t
    }

    /// Il testo può contenere segni che in Markdown vogliono dire altro.
    static func protetto(_ s: String, aCapo: Bool = false) -> String {
        // Chi scrive LaTeX a mano fra dollari vuole che resti LaTeX.
        if let f = s.range(of: #"(\$\$?)(?=[^$\n]*(?:\\[a-zA-Z]|[_^]))[^$\n]+\1"#, options: .regularExpression) {
            return protetto(String(s[..<f.lowerBound]), aCapo: aCapo) + s[f] + protetto(String(s[f.upperBound...]))
        }
        var t = s.replacingOccurrences(of: #"([\\`*\[\]<]|(?<![\p{L}\p{N}])_|_(?![\p{L}\p{N}]))"#, with: #"\\$1"#, options: .regularExpression)
        if aCapo { t = t.replacingOccurrences(of: #"^(\s*)(#{1,6}\s|[-+>]\s|\d+(?=[.)]\s))"#, with: #"$1\\$2"#, options: .regularExpression).replacingOccurrences(of: #"^(\s*)\\(\d+)"#, with: "$1$2\\\\", options: .regularExpression) }
        return t
    }

    static func tabella(_ righe: [[String]]) -> String {
        let quante = righe.map(\.count).max() ?? 0
        guard quante > 0 else { return "" }
        func riga(_ r: [String]) -> String {
            "| " + (r + Array(repeating: "", count: quante - r.count)).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n+", with: "<br>", options: .regularExpression) }.joined(separator: " | ") + " |"
        }
        return ([riga(righe[0]), "|" + String(repeating: " --- |", count: quante)] + righe.dropFirst().map(riga)).joined(separator: "\n")
    }

    static func rientra(_ s: String, _ spazi: Int) -> String {
        s.components(separatedBy: "\n").enumerated().map { $0.offset == 0 || $0.element.isEmpty ? $0.element : String(repeating: " ", count: spazi) + $0.element }.joined(separator: "\n")
    }

    func blocco(_ nodi: [Nodo]) throws -> String {
        var fuori: [String] = [], corsa = ""
        func chiudi() {
            let t = corsa.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { fuori.append(t) }
            corsa = ""
        }
        for n in nodi where !Self.salta.contains(n.nome) || (n.nome == "script" && n.att["type"]?.hasPrefix("math/tex") == true) {
            guard Self.blocchi.contains(n.nome) else { corsa += try riga(n); continue }
            chiudi()
            let t: String
            switch n.nome {
            case "h1", "h2", "h3", "h4", "h5", "h6":
                let s = try riga(n.figli).trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "**", with: "")
                t = s.isEmpty ? "" : String(repeating: "#", count: Int(n.nome.dropFirst())!) + " " + s
            case "ul", "ol": t = try elenco(n)
            case "table": t = Self.tabella(try n.tutti("tr").map { try $0.figli.filter { ["td", "th"].contains($0.nome) }.map { try riga($0.figli) } })
            case "pre":
                let classi = n.classi + (n["code"]?.classi ?? "")
                let l = classi.range(of: #"(?<=language-|lang-|sourceCode )\w+"#, options: .regularExpression).map { String(classi[$0]) } ?? ""
                t = "```\(l)\n\(n.tuttoIlTesto.trimmingCharacters(in: .newlines))\n```"
            case "blockquote", "aside": t = try blocco(n.figli).components(separatedBy: "\n").map { $0.isEmpty ? ">" : "> " + $0 }.joined(separator: "\n")
            case "hr": t = "---"
            case "summary", "dt": t = "**\(try riga(n.figli).trimmingCharacters(in: .whitespacesAndNewlines))**"
            case "figcaption":
                let s = try riga(n.figli).trimmingCharacters(in: .whitespacesAndNewlines)
                t = s.isEmpty ? "" : "*\(s)*"
            case "figure" where n.classi.contains(" equation "), "div" where n.classi.contains("katex-display") || n.classi.contains(" MathJax_Display "): t = formula(n).map { "$$\($0)$$" } ?? ""
            case "figure" where n.classi.contains(" callout "): t = "<aside>\n" + (try blocco(n.figli)) + "\n</aside>"
            default: t = try blocco(n.figli)
            }
            if !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { fuori.append(t) }
        }
        chiudi()
        return fuori.joined(separator: "\n\n")
    }

    private func elenco(_ n: Nodo) throws -> String {
        var i = Int(n.att["start"] ?? "") ?? 1
        return try n.figli.filter { $0.nome == "li" || $0.nome == "ul" || $0.nome == "ol" }.map { li in
            let segno = n.nome == "ol" ? "\(i). " : "- "
            if li.nome != "li" { return "    " + Self.rientra(try elenco(li), 4) }
            i += 1
            // Le voci di un elenco stanno attaccate: gli a capo doppi le allontanerebbero.
            return segno + Self.rientra(try blocco(li.figli).replacingOccurrences(of: #"\n\n(?=\s*([-*]|\d+\.) )"#, with: "\n", options: .regularExpression), segno.count)
        }.joined(separator: "\n")
    }

    /// Il LaTeX che KaTeX e MathJax lasciano dentro la pagina.
    private func formula(_ n: Nodo) -> String? {
        if n.nome == "script" { return n.tuttoIlTesto.trimmingCharacters(in: .whitespacesAndNewlines) }
        let a = n.tutti("annotation").first { $0.att["encoding"]?.contains("tex") == true }?.tuttoIlTesto ?? n.att["alttext"] ?? n.tutti("math").first?.att["alttext"]
        return a?.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
    }

    func riga(_ nodi: [Nodo]) throws -> String { try nodi.map(riga).joined() }

    private func riga(_ n: Nodo) throws -> String {
        if n.nome == "#" { return Self.protetto(n.testo.replacingOccurrences(of: #"[ \t\r\n]+"#, with: " ", options: .regularExpression)) }
        if n.nome == "script", n.att["type"]?.hasPrefix("math/tex") == true { return formula(n).map { n.att["type"]!.contains("display") ? "\n\n$$\($0)$$\n\n" : "$\($0)$" } ?? "" }
        if Self.salta.contains(n.nome) { return "" }
        if n.nome == "math" || n.classi.contains(" katex ") || n.classi.contains(" notion-text-equation-token "), let f = formula(n) { return "$\(f)$" }
        func avvolto(_ segno: String) throws -> String {
            let t = try riga(n.figli), nudo = t.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !nudo.isEmpty else { return t }
            return (t.first!.isWhitespace ? " " : "") + segno + nudo + segno + (t.last!.isWhitespace ? " " : "")
        }
        switch n.nome {
        case "b", "strong": return try avvolto("**")
        case "i", "em", "cite": return try avvolto("*")
        case "s", "del", "strike": return try avvolto("~~")
        case "code", "kbd", "samp", "tt": return n.tuttoIlTesto.isEmpty ? "" : "`\(n.tuttoIlTesto.replacingOccurrences(of: "`", with: "'"))`"
        case "sub", "sup", "u":
            let t = try riga(n.figli)
            return t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? t : "<\(n.nome)>\(t)</\(n.nome)>"
        case "br": return "\n"
        case "input": return n.att["type"] == "checkbox" ? (n.att["checked"] != nil ? "☑ " : "☐ ") : ""
        case "img", "image": return try figura(n.att["src"] ?? n.att["xlink:href"] ?? "", n.att["alt"] ?? "")
        case "a":
            let t = try riga(n.figli).trimmingCharacters(in: .whitespacesAndNewlines), href = n.att["href"] ?? ""
            if t.isEmpty || href.isEmpty || href.hasPrefix("#") || t.hasPrefix("![") { return t }
            if !href.contains("://"), let f = c.citato(href, da: cartella), !["html", "htm", "xhtml"].contains(f.pathExtension.lowercased()) {
                return "[\(t)](\(try c.allega(Data(contentsOf: f), f.lastPathComponent)))"
            }
            // Le pagine convertite insieme a questa si citano con il loro nuovo nome.
            let verso = href.contains("://") ? href : href.replacingOccurrences(of: #"\.x?html?(?=$|#)"#, with: ".md", options: .regularExpression)
            return "[\(t)](\(verso.replacingOccurrences(of: " ", with: "%20")))"
        default:
            if Self.blocchi.contains(n.nome) { return try blocco([n]) + "\n" }
            return try riga(n.figli)
        }
    }

    private func figura(_ src: String, _ alt: String) throws -> String {
        let a = Self.protetto(alt.replacingOccurrences(of: "\n", with: " "))
        if src.hasPrefix("https://") { return "![\(a)](\(src))" }
        if src.hasPrefix("data:image/"), let v = src.firstIndex(of: ","), src[..<v].hasSuffix("base64"), let d = Data(base64Encoded: String(src[src.index(after: v)...]), options: .ignoreUnknownCharacters) {
            return "![\(a)](\(try c.allega(d, "figura." + (src.dropFirst(11).prefix { $0.isLetter }))))"
        }
        return try c.citato(src, da: cartella).map { "![\(a)](\(try c.immagine($0)))" } ?? ""
    }
}

// MARK: - Formule di Office

/// Da OMML, il formato delle formule di Word e PowerPoint, a LaTeX.
enum Equazione {
    static func tex(_ n: Nodo) -> String { figli(n).trimmingCharacters(in: .whitespaces) }
    private static func figli(_ n: Nodo?) -> String { n?.figli.map(uno).joined() ?? "" }
    private static func val(_ n: Nodo?, _ nome: String) -> String? { n?[nome]?.att["m:val"] }

    private static let comandi: [Character: String] = ["∑": "\\sum ", "∏": "\\prod ", "∫": "\\int ", "≤": "\\le ", "≥": "\\ge ", "≠": "\\ne ", "∞": "\\infty ", "→": "\\to ", "∈": "\\in ", "·": "\\cdot ", "×": "\\times ",
                                                       "√": "\\surd ", "∂": "\\partial ", "∇": "\\nabla ", "±": "\\pm ", "{": "\\{", "}": "\\}", "%": "\\%", "#": "\\#", "&": "\\&", "\u{2212}": "-", "\u{2061}": "", "\u{200B}": ""]
    /// Le lettere corsive di Word (𝑥, 𝛼) sono caratteri a parte: tornano quelle normali.
    private static func lettere(_ s: String) -> String { s.map { c in comandi[c] ?? (c.unicodeScalars.first!.value >= 0x1D400 && c.unicodeScalars.first!.value < 0x1D800 ? String(c).decomposedStringWithCompatibilityMapping : String(c)) }.joined() }

    private static func uno(_ n: Nodo) -> String {
        let e = figli(n["e"])
        switch n.nome {
        case "r":
            let t = lettere(n.figli.filter { $0.nome == "t" }.map(\.tuttoIlTesto).joined()), parola = n["rPr"]?["nor"] != nil
            return parola && t.contains(where: \.isLetter) ? "\\text{\(t)}" : t
        case "f":
            let sopra = figli(n["num"]), sotto = figli(n["den"])
            return val(n["fPr"], "type") == "noBar" ? "\\binom{\(sopra)}{\(sotto)}" : "\\frac{\(sopra)}{\(sotto)}"
        case "sSup": return "{\(e)}^{\(figli(n["sup"]))}"
        case "sSub": return "{\(e)}_{\(figli(n["sub"]))}"
        case "sSubSup": return "{\(e)}_{\(figli(n["sub"]))}^{\(figli(n["sup"]))}"
        case "sPre": return "{}_{\(figli(n["sub"]))}^{\(figli(n["sup"]))}{\(e)}"
        case "rad": let g = figli(n["deg"]); return g.isEmpty ? "\\sqrt{\(e)}" : "\\sqrt[\(g)]{\(e)}"
        case "nary":
            let segno = lettere(val(n["naryPr"], "chr") ?? "∫"), sotto = figli(n["sub"]), sopra = figli(n["sup"])
            return segno + (sotto.isEmpty ? "" : "_{\(sotto)}") + (sopra.isEmpty ? "" : "^{\(sopra)}") + "{\(e)}"
        case "d":
            let p = n["dPr"], apre = val(p, "begChr") ?? "(", chiude = val(p, "endChr") ?? ")"
            func lato(_ s: String) -> String { s.isEmpty ? "." : ["{": "\\{", "}": "\\}", "⟨": "\\langle ", "⟩": "\\rangle ", "‖": "\\|", "⌊": "\\lfloor ", "⌋": "\\rfloor ", "⌈": "\\lceil ", "⌉": "\\rceil "][s] ?? s }
            return "\\left\(lato(apre))" + n.figli.filter { $0.nome == "e" }.map(figli).joined(separator: " \(val(p, "sepChr") ?? "|") ") + "\\right\(lato(chiude))"
        case "func":
            let f = figli(n["fName"]).trimmingCharacters(in: .whitespaces)
            return (["sin", "cos", "tan", "log", "ln", "exp", "max", "min", "lim", "arg", "det"].first { f.hasPrefix($0) }.map { "\\" + $0 + f.dropFirst($0.count) } ?? "\\operatorname{\(f)}") + " " + e
        case "acc":
            let segno = val(n["accPr"], "chr") ?? "\u{302}"
            return (["\u{303}": "\\tilde", "\u{304}": "\\bar", "¯": "\\bar", "\u{305}": "\\overline", "‾": "\\overline", "~": "\\tilde", "\u{30C}": "\\check", "\u{306}": "\\breve", "\u{307}": "\\dot", "\u{308}": "\\ddot", "\u{20D7}": "\\vec", "→": "\\vec"][segno] ?? "\\hat") + "{\(e)}"
        case "bar": return (val(n["barPr"], "pos") == "bot" ? "\\underline" : "\\overline") + "{\(e)}"
        case "groupChr": return "\\underbrace{\(e)}"
        case "limLow":
            let nudo = e.trimmingCharacters(in: .whitespaces)
            if ["lim", "max", "min", "sup", "inf", "det"].contains(nudo) { return "\\\(nudo)_{\(figli(n["lim"]))}" }
            if nudo.count > 1, nudo.allSatisfy(\.isLetter) { return "\\operatorname*{\(nudo)}_{\(figli(n["lim"]))}" }
            return "\\underset{\(figli(n["lim"]))}{\(e)}"
        case "limUpp": return "\\overset{\(figli(n["lim"]))}{\(e)}"
        case "m": return "\\begin{matrix}" + n.figli.filter { $0.nome == "mr" }.map { $0.figli.filter { $0.nome == "e" }.map(figli).joined(separator: " & ") }.joined(separator: " \\\\ ") + "\\end{matrix}"
        case "eqArr": return "\\begin{aligned}" + n.figli.filter { $0.nome == "e" }.map { figli($0).replacingOccurrences(of: "\\&", with: "&") }.joined(separator: " \\\\ ") + "\\end{aligned}"
        case "oMath", "e", "box", "borderBox", "phant", "num", "den", "sub", "sup", "fName", "lim": return figli(n)
        default: return n.nome.hasSuffix("Pr") || n.nome == "#" ? "" : figli(n)
        }
    }
}

// MARK: - Word e PowerPoint

/// Quello che Word e PowerPoint hanno in comune: relazioni fra i file e pezzi di testo con il loro stile.
class Office {
    let c: Convertitore
    let radice: URL
    init(_ c: Convertitore, _ radice: URL) { self.c = c; self.radice = radice }

    func leggi(_ percorso: String) -> Nodo? { (try? Data(contentsOf: radice.appendingPathComponent(percorso))).flatMap(Nodo.xml) }

    /// id → percorso dentro il documento (o indirizzo esterno).
    func relazioni(_ percorso: String) -> [String: String] {
        let p = percorso as NSString, cartella = p.deletingLastPathComponent
        var r: [String: String] = [:]
        for n in leggi("\(cartella)/_rels/\(p.lastPathComponent).rels")?.figli ?? [] {
            guard let id = n.att["Id"], let t = n.att["Target"] else { continue }
            if n.att["TargetMode"] == "External" { r[id] = t; continue }
            let u = (t.hasPrefix("/") ? radice.appendingPathComponent(t) : radice.appendingPathComponent(cartella).appendingPathComponent(t)).standardizedFileURL
            if u.path.hasPrefix(radice.path + "/") { r[id] = String(u.path.dropFirst(radice.path.count + 1)) }
        }
        return r
    }

    func figura(_ percorso: String?) throws -> String {
        guard let percorso, !percorso.contains("://"), let d = try? Data(contentsOf: radice.appendingPathComponent(percorso)) else { return "" }
        let est = (percorso as NSString).pathExtension.lowercased()
        // I disegni vettoriali di Windows (EMF, WMF) non si possono mostrare.
        return ["png", "jpg", "jpeg", "gif", "webp", "svg", "bmp"].contains(est) ? "![](\(try c.allega(d, "figura.\(est)")))" : ""
    }

    struct Pezzo { var testo: String; var b = false, i = false, s = false, codice = false, alto = "", pronto = false }

    /// Unisce i pezzi con lo stesso stile, così `**Cia****o**` non succede.
    func unisci(_ pezzi: [Pezzo], nudo: Bool = false) -> String {
        var uniti: [Pezzo] = []
        for p in pezzi where !p.testo.isEmpty {
            if let u = uniti.last, !u.pronto, !p.pronto, u.b == p.b, u.i == p.i, u.s == p.s, u.codice == p.codice, u.alto == p.alto { uniti[uniti.count - 1].testo += p.testo } else { uniti.append(p) }
        }
        return uniti.map { p in
            if p.pronto { return p.testo }
            let dentro = p.testo.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !dentro.isEmpty else { return p.testo }
            let prima = p.testo.prefix { $0.isWhitespace }, dopo = String(p.testo.reversed().prefix { $0.isWhitespace }.reversed())
            if p.codice { return prima + "`\(dentro.replacingOccurrences(of: "`", with: "'"))`" + dopo }
            var t = DaHTML.protetto(dentro)
            if !p.alto.isEmpty { t = "<\(p.alto)>\(t)</\(p.alto)>" }
            if !nudo { if p.s { t = "~~\(t)~~" }; if p.i { t = "*\(t)*" }; if p.b { t = "**\(t)**" } }
            return prima + t + dopo
        }.joined()
    }
}

final class Word: Office {
    private var titoli: [String: Int] = [:]
    private var numerati: Set<String> = []
    /// Gli stili che vogliono dire qualcosa: citazioni, riquadri, codice, didascalie.
    private var speciali: [String: Tipo] = [:]
    private var monospazio: Set<String> = []
    private enum Tipo { case normale, voce, citazione, riquadro, codice, didascalia }
    private var legami: [String: String] = [:]

    func testo() throws -> String {
        guard let corpo = leggi("word/document.xml")?["body"] else { throw ErroreLeggio(T("Non riesco a leggere questo documento: sembra rovinato o protetto.")) }
        legami = relazioni("word/document.xml")
        for s in leggi("word/styles.xml")?.figli ?? [] where s.nome == "style" {
            guard let id = s.att["w:styleId"] else { continue }
            let nome = (s["name"]?.att["w:val"] ?? "").lowercased()
            if Self.fisso(s["rPr"]) { monospazio.insert(id) }
            switch nome {
            case "quote", "intense quote", "block text": speciali[id] = .citazione
            case "leggio riquadro", "leggio spiegazione": speciali[id] = .riquadro
            case "source code", "html preformatted", "macro text", "leggio codice": speciali[id] = .codice
            case "caption", "image caption", "table caption": speciali[id] = .didascalia
            default: break
            }
            if nome == "title" { titoli[id] = 0 }
            else if let l = s["pPr"]?["outlineLvl"]?.att["w:val"].flatMap(Int.init), l < 9 { titoli[id] = l + 1 }
            else if nome.hasPrefix("heading "), let l = Int(nome.dropFirst(8)) { titoli[id] = l }
            else if let sopra = s["basedOn"]?.att["w:val"], let l = titoli[sopra] { titoli[id] = l }
        }
        if let n = leggi("word/numbering.xml") {
            let astratti = Dictionary(n.figli.filter { $0.nome == "abstractNum" }.map { ($0.att["w:abstractNumId"] ?? "", $0) }, uniquingKeysWith: { a, _ in a })
            for num in n.figli where num.nome == "num" {
                for l in astratti[num["abstractNumId"]?.att["w:val"] ?? ""]?.figli.filter({ $0.nome == "lvl" }) ?? [] where !["bullet", "none"].contains(l["numFmt"]?.att["w:val"] ?? "bullet") {
                    numerati.insert("\(num.att["w:numId"] ?? "")/\(l.att["w:ilvl"] ?? "")")
                }
            }
        }
        let t = try blocchi(corpo.figli).trimmingCharacters(in: .whitespacesAndNewlines)
        // Un solo titolo di primo livello, in cima, è il titolo del documento.
        return t.hasPrefix("## ") && !t.contains("\n## ") ? String(t.dropFirst()) : t
    }

    private func blocchi(_ nodi: [Nodo]) throws -> String {
        var fuori = "", prima = Tipo.normale, insieme: [String] = []
        // I paragrafi vicini dello stesso stile speciale fanno un blocco solo.
        func chiudi() {
            switch prima {
            case .codice: fuori += "\n\n```\n\(insieme.joined(separator: "\n"))\n```"
            case .citazione: fuori += "\n\n" + insieme.joined(separator: "\n\n").components(separatedBy: "\n").map { $0.isEmpty ? ">" : "> \($0)" }.joined(separator: "\n")
            case .riquadro: fuori += "\n\n<aside>\n\(insieme.joined(separator: "\n\n"))\n</aside>"
            default: break
            }
            insieme = []
        }
        for n in nodi {
            switch n.nome {
            case "p":
                let (t, tipo) = try paragrafo(n)
                if t.isEmpty, !(tipo == .codice && prima == .codice) {
                    // Una riga vuota separa due riquadri.
                    if [.citazione, .riquadro].contains(prima) { chiudi(); prima = .normale }
                    continue
                }
                if tipo != prima { chiudi() }
                switch tipo {
                case .codice, .citazione, .riquadro: insieme.append(t)
                case .didascalia: fuori += "\n\n*\(t.replacingOccurrences(of: "*", with: ""))*"
                default: fuori += (prima == .voce && tipo == .voce ? "\n" : "\n\n") + t
                }
                prima = tipo
            case "tbl":
                chiudi()
                let righe = try n.figli.filter { $0.nome == "tr" }.map { r in
                    try r.figli.filter { $0.nome == "tc" }.flatMap { cella -> [String] in
                        let t = try blocchi(cella.figli).trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "$$", with: "$")
                        return [t] + Array(repeating: "", count: max(0, (Int(cella["tcPr"]?["gridSpan"]?.att["w:val"] ?? "") ?? 1) - 1))
                    }
                }
                // Una tabella di una cella sola è un riquadro.
                fuori += "\n\n" + (righe.count == 1 && righe[0].count == 1 ? "<aside>\n\(righe[0][0])\n</aside>" : DaHTML.tabella(righe))
                prima = .normale
            case "sdt":
                chiudi()
                fuori += "\n\n" + (try blocchi(n["sdtContent"]?.figli ?? []))
                prima = .normale
            default: break
            }
        }
        chiudi()
        return fuori
    }

    private static func fisso(_ stile: Nodo?) -> Bool {
        (stile?["rFonts"]?.att["w:ascii"]).map { f in ["Courier", "Consolas", "Menlo", "Monaco", "Mono"].contains { f.contains($0) } } ?? false
    }

    /// Il testo com'è scritto, spazi compresi: serve per il codice.
    private func grezzo(_ n: Nodo) -> String {
        switch n.nome {
        case "t": return n.tuttoIlTesto
        case "tab": return "    "
        case "br", "cr": return "\n"
        case "pPr", "rPr", "drawing", "pict": return ""
        default: return n.figli.map(grezzo).joined()
        }
    }

    private func paragrafo(_ p: Nodo) throws -> (String, Tipo) {
        let suo = p["pPr"]?["pStyle"]?.att["w:val"] ?? "", tipo = speciali[suo]
        if tipo == .codice || monospazio.contains(suo) { return (grezzo(p), .codice) }
        let stile = p["pPr"], livello = (stile?["pStyle"]?.att["w:val"]).flatMap { titoli[$0] } ?? stile?["outlineLvl"]?.att["w:val"].flatMap(Int.init).map { $0 + 1 }
        let t = unisci(try pezzi(p.figli), nudo: livello != nil).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return ("", .normale) }
        if let livello { return (String(repeating: "#", count: max(1, min(6, livello == 0 ? 1 : livello + 1))) + " " + t.replacingOccurrences(of: "\n", with: " "), .normale) }
        if let num = stile?["numPr"], let id = num["numId"]?.att["w:val"], id != "0" {
            let l = Int(num["ilvl"]?.att["w:val"] ?? "0") ?? 0
            return (String(repeating: "    ", count: min(l, 5)) + (numerati.contains("\(id)/\(l)") ? "1. " : "- ") + DaHTML.rientra(t, 4 * min(l, 5) + 2), tipo ?? .voce)
        }
        return (t, tipo ?? .normale)
    }

    private func pezzi(_ nodi: [Nodo], _ base: Pezzo = Pezzo(testo: "")) throws -> [Pezzo] {
        try nodi.flatMap { n -> [Pezzo] in
            switch n.nome {
            case "r":
                let s = n["rPr"]
                func acceso(_ nome: String) -> Bool { s?[nome].map { !["0", "false", "none"].contains($0.att["w:val"] ?? "") } ?? false }
                var p = base
                p.b = acceso("b"); p.i = acceso("i"); p.s = acceso("strike")
                p.codice = Self.fisso(s) || monospazio.contains(s?["rStyle"]?.att["w:val"] ?? "")
                p.alto = ["superscript": "sup", "subscript": "sub"][s?["vertAlign"]?.att["w:val"] ?? ""] ?? ""
                return try pezzi(n.figli, p)
            case "t": var p = base; p.testo = n.tuttoIlTesto; return [p]
            case "tab": var p = base; p.testo = " "; return [p]
            case "br", "cr": return n.att["w:type"] == "page" ? [] : [Pezzo(testo: "\n", pronto: true)]
            case "drawing", "pict", "object":
                let id = n.tutti("blip").first?.att["r:embed"] ?? n.tutti("imagedata").first?.att["r:id"]
                return try [Pezzo(testo: figura(id.flatMap { legami[$0] }), pronto: true)]
            case "hyperlink":
                let t = unisci(try pezzi(n.figli)), u = n.att["r:id"].flatMap { legami[$0] } ?? ""
                return [Pezzo(testo: u.contains("://") ? "[\(t)](\(u))" : t, pronto: true)]
            case "oMathPara": return n.figli.filter { $0.nome == "oMath" }.map { Pezzo(testo: "\n\n$$\(Equazione.tex($0))$$\n\n", pronto: true) }
            case "oMath": return [Pezzo(testo: "$\(Equazione.tex(n))$", pronto: true)]
            case "AlternateContent": return try pezzi((n["Choice"] ?? n["Fallback"])?.figli ?? [], base)
            case "ins", "smartTag", "sdt", "sdtContent", "fldSimple": return try pezzi(n.figli, base)
            default: return []
            }
        }
    }
}

final class PowerPoint: Office {
    func testo() throws -> String {
        let ordine = leggi("ppt/presentation.xml")?["sldIdLst"]?.figli.compactMap { $0.att["r:id"] } ?? [], legami = relazioni("ppt/presentation.xml")
        let slide = ordine.compactMap { legami[$0] }
        guard !slide.isEmpty else { throw ErroreLeggio(T("Non riesco a leggere questo documento: sembra rovinato o protetto.")) }
        var fuori: [String] = []
        for (i, percorso) in slide.enumerated() {
            guard let s = leggi(percorso) else { continue }
            let suoi = relazioni(percorso)
            var titolo = "", corpo: [String] = []
            for f in s.tutti("spTree").first?.figli ?? [] { try forma(f, suoi, &titolo, &corpo) }
            if let note = suoi.values.first(where: { $0.contains("notesSlide") }).flatMap(leggi) {
                let t = note.tutti("sp").filter { $0.tutti("ph").first?.att["type"] == "body" }.flatMap { $0.tutti("p") }.map { unisci(pezzi($0, [:])) }.filter { !$0.isEmpty }
                if !t.isEmpty { corpo.append(t.map { "> \($0)" }.joined(separator: "\n>\n")) }
            }
            fuori += ["## \(titolo.isEmpty ? "Slide \(i + 1)" : titolo)", "*Slide \(i + 1)*"] + corpo
        }
        return fuori.joined(separator: "\n\n")
    }

    private func forma(_ f: Nodo, _ legami: [String: String], _ titolo: inout String, _ corpo: inout [String]) throws {
        switch f.nome {
        case "grpSp": for g in f.figli { try forma(g, legami, &titolo, &corpo) }
        case "AlternateContent": for g in (f["Choice"] ?? f["Fallback"])?.figli ?? [] { try forma(g, legami, &titolo, &corpo) }
        case "pic":
            let t = try figura(f.tutti("blip").first?.att["r:embed"].flatMap { legami[$0] })
            if !t.isEmpty { corpo.append(t) }
        case "graphicFrame":
            let righe = f.tutti("tr").map { $0.figli.filter { $0.nome == "tc" }.map { $0.tutti("p").map { unisci(pezzi($0, legami)) }.joined(separator: "\n") } }
            if !righe.isEmpty { corpo.append(DaHTML.tabella(righe)) }
        case "sp":
            let posto = f.tutti("ph").first, tipo = posto?.att["type"] ?? (posto == nil ? "" : "obj")
            guard !["sldNum", "dt", "ftr", "hdr"].contains(tipo), let paragrafi = f["txBody"]?.figli.filter({ $0.nome == "p" }) else { return }
            if ["title", "ctrTitle"].contains(tipo) {
                titolo = paragrafi.map { unisci(pezzi($0, [:]), nudo: true) }.joined(separator: " ").replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                return
            }
            let righe = paragrafi.compactMap { p -> String? in
                let t = unisci(pezzi(p, legami)).trimmingCharacters(in: .whitespacesAndNewlines), s = p["pPr"]
                guard !t.isEmpty else { return nil }
                let punto = s?["buNone"] == nil && (["obj", "body"].contains(tipo) || s?["buChar"] != nil || s?["buAutoNum"] != nil), l = Int(s?.att["lvl"] ?? "0") ?? 0
                return punto ? String(repeating: "    ", count: min(l, 5)) + (s?["buAutoNum"] != nil ? "1. " : "- ") + t : "\n" + t + "\n"
            }
            if !righe.isEmpty { corpo.append(righe.joined(separator: "\n")) }
        default: break
        }
    }

    private func pezzi(_ p: Nodo, _ legami: [String: String]) -> [Pezzo] {
        p.figli.flatMap { n -> [Pezzo] in
            switch n.nome {
            case "r", "fld":
                if let u = n["rPr"]?["hlinkClick"]?.att["r:id"].flatMap({ legami[$0] }), u.contains("://"), let t = n["t"]?.tuttoIlTesto, !t.isEmpty { return [Pezzo(testo: "[\(DaHTML.protetto(t))](\(u))", pronto: true)] }
                return [Pezzo(testo: n["t"]?.tuttoIlTesto ?? "", b: n["rPr"]?.att["b"] == "1", i: n["rPr"]?.att["i"] == "1")]
            case "br": return [Pezzo(testo: "\n", pronto: true)]
            case "AlternateContent", "m": return n.tutti("oMath").prefix(1).map { Pezzo(testo: "$\(Equazione.tex($0))$", pronto: true) }
            default: return []
            }
        }
    }
}
