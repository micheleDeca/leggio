import CryptoKit
import Foundation

/// Una pagina di appunti, un PDF oppure una cartella che li raccoglie.
struct Pagina: Codable {
    var id: String
    var titolo: String
    var genitore: String?
    var ordine: Int
    var tipo: String        // "nota", "pdf" o "cartella"
    var file: String?       // solo per i PDF: nome del file nella cartella della pagina
    var aggiornata: Date
}

/// Dove porta un collegamento scritto negli appunti: un'altra pagina o un file allegato.
struct Legame: Codable {
    var pagina: String?
    var file: String?
}

struct EsitoImportazione {
    var nuove = 0
    var aggiornate = 0
    var mancanti = 0        // sottopagine citate ma rimaste su Notion
    var note = 0            // note arrivate da una copia di Leggio
    var contrasti = 0       // punti cambiati sia qui sia nel file nuovo
    var saltati: [String] = []
    var apri: String?

    static func += (a: inout Self, b: Self) {
        a.nuove += b.nuove; a.aggiornate += b.aggiornate; a.mancanti += b.mancanti; a.note += b.note; a.contrasti += b.contrasti
        a.saltati += b.saltati
        a.apri = a.apri ?? b.apri
    }
}

struct ErroreLeggio: LocalizedError {
    let messaggio: String
    init(_ messaggio: String) { self.messaggio = messaggio }
    var errorDescription: String? { messaggio }
}

/// Gli appunti importati, le evidenziazioni e lo stato dell'app, tutto in una cartella.
///
///     indice.json            elenco delle pagine
///     impostazioni.json      quello che vale per tutti gli schermi
///     stato.json             aspetto e preferenze del Mac (stato-tablet.json: dei tablet)
///     letture.json           per ogni pagina: dove si è arrivati e il segnalibro
///     Pagine/<id>/           pagina.md, legami.json, file/ e, se il testo è stato cambiato qui, originale.md
///     Segni/<id>.json        evidenziazioni, note e spiegazioni
///     Ripassi/<id>.json      i punti chiave della pagina, preparati da Claude
///     Mappe/<id>.json        in che ordine stanno i titoli della pagina nella mappa, e il riassunto di ognuno
///     fonti.json             autori, anno, DOI… dei paper
///     Confronti/<id>.json    di ogni cartella: la tabella che confronta i paper, e la sintesi
///
/// Segni e ripassi stanno fuori dalle pagine: reimportare una pagina non li tocca. Il testo cambiato in Leggio si unisce a quello nuovo.
final class Libreria {
    let base: URL
    private(set) var pagine: [Pagina] = []
    private let fm = FileManager.default

    init(base: URL) throws {
        self.base = base
        for cartella in ["Pagine", "Segni", "Ripassi", "Mappe", "Confronti"] {
            try fm.createDirectory(at: base.appendingPathComponent(cartella), withIntermediateDirectories: true)
        }
        let indice = base.appendingPathComponent("indice.json")
        if fm.fileExists(atPath: indice.path) {
            pagine = try Self.lettore.decode([Pagina].self, from: Data(contentsOf: indice))
        }
    }

    // MARK: Lettura e scrittura

    static let lettore: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()
    static let scrittore: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return e
    }()

    /// Gli id diventano nomi di file: si accettano solo lettere minuscole e cifre.
    static func idValido(_ id: String) -> Bool {
        id.range(of: "^[a-z0-9]{8,64}$", options: .regularExpression) != nil
    }

    func pagina(_ id: String) -> Pagina? { pagine.first { $0.id == id } }

    func cartella(_ id: String) -> URL { base.appendingPathComponent("Pagine").appendingPathComponent(id) }

    func markdown(_ id: String) -> String {
        (try? String(contentsOf: cartella(id).appendingPathComponent("pagina.md"), encoding: .utf8)) ?? ""
    }

    func legami(_ id: String) -> [String: Legame] {
        guard let dati = try? Data(contentsOf: cartella(id).appendingPathComponent("legami.json")) else { return [:] }
        return (try? Self.lettore.decode([String: Legame].self, from: dati)) ?? [:]
    }

    func segni(_ id: String) throws -> Data? {
        let file = base.appendingPathComponent("Segni/\(id).json")
        return fm.fileExists(atPath: file.path) ? try Data(contentsOf: file) : nil
    }

    /// Evidenziazioni e note di una pagina. Se il file è illeggibile dà un errore: aprirla senza note le farebbe sovrascrivere.
    func note(_ id: String) throws -> [[String: Any]] {
        guard let dati = try segni(id) else { return [] }
        guard let note = try? JSONSerialization.jsonObject(with: dati) as? [[String: Any]] else {
            throw ErroreLeggio(T("il file delle note è rovinato ({0}).", "\(base.path)/Segni/\(id).json"))
        }
        return note
    }

    /// Applica solo quello che è cambiato, così Mac e tablet possono annotare la stessa pagina senza cancellarsi le note a vicenda.
    @discardableResult
    func cambiaNote(_ id: String, cambiate: [[String: Any]], tolte: [String]) throws -> [[String: Any]] {
        var note = try note(id).filter { !tolte.contains($0["id"] as? String ?? "") }
        for n in cambiate {
            guard let suo = n["id"] as? String else { throw ErroreLeggio(T("Una nota non ha l’identificativo.")) }
            if let i = note.firstIndex(where: { $0["id"] as? String == suo }) { note[i] = n } else { note.append(n) }
        }
        try JSONSerialization.data(withJSONObject: note, options: [.prettyPrinted, .sortedKeys])
            .write(to: base.appendingPathComponent("Segni/\(id).json"), options: .atomic)
        return note
    }

    /// Le preferenze del Mac e quelle dei tablet stanno in due file: colonne e grandezza del testo cambiano con lo schermo.
    private func fileStato(_ tablet: Bool) -> URL { base.appendingPathComponent(tablet ? "stato-tablet.json" : "stato.json") }

    func stato(tablet: Bool = false) -> Data? { try? Data(contentsOf: fileStato(tablet)) }

    func salvaStato(_ dati: Data, tablet: Bool = false) throws { try dati.write(to: fileStato(tablet), options: .atomic) }

    /// Un oggetto JSON in un file della libreria, vuoto se non c'è ancora.
    private func oggetto(_ nome: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(contentsOf: base.appendingPathComponent(nome))) as? [String: Any]) ?? [:]
    }

    private func salva(_ o: [String: Any], in nome: String) throws {
        try JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys]).write(to: base.appendingPathComponent(nome), options: .atomic)
    }

    func impostazioni() -> [String: Any] { oggetto("impostazioni.json") }

    func cambiaImpostazioni(_ nuove: [String: Any]) throws -> [String: Any] {
        let tutte = impostazioni().merging(nuove) { _, n in n }
        try salva(tutte, in: "impostazioni.json")
        return tutte
    }

    func letture() -> [String: Any] { oggetto("letture.json") }

    /// Aggiorna il punto di lettura (`qui`) o il segnalibro di una pagina. Un valore nullo lo toglie.
    func salvaLettura(_ id: String, _ nuova: [String: Any]) throws -> [String: Any] {
        var tutte = letture(), sua = tutte[id] as? [String: Any] ?? [:]
        for (k, v) in nuova where ["qui", "segnalibro", "aperta"].contains(k) { sua[k] = v is NSNull ? nil : v }
        tutte[id] = sua
        try salva(tutte, in: "letture.json")
        return sua
    }

    // MARK: Ripasso

    private func fileRipasso(_ id: String) -> URL { base.appendingPathComponent("Ripassi/\(id).json") }

    /// Il foglio con i punti chiave di una pagina, se è stato preparato.
    func ripasso(_ id: String) -> [String: Any]? {
        (try? Data(contentsOf: fileRipasso(id))).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    /// Le pagine che ce l'hanno.
    func ripassi() -> [String] { pagine.map(\.id).filter { fm.fileExists(atPath: fileRipasso($0).path) } }

    /// Salva il foglio, oppure lo toglie se non ce n'è uno. Restituisce quello che è rimasto.
    @discardableResult
    func salvaRipasso(_ id: String, _ nuovo: [String: Any]?) throws -> [String: Any]? {
        guard let nuovo else { try? fm.removeItem(at: fileRipasso(id)); return nil }
        guard let r = Self.ripassoPulito(nuovo) else { throw ErroreLeggio(T("Questo ripasso è vuoto o troppo lungo.")) }
        try salva(r, in: "Ripassi/\(id).json")
        return r
    }

    /// Solo quello che Leggio sa leggere: può arrivare anche dalla copia di qualcun altro.
    private static func ripassoPulito(_ r: [String: Any]) -> [String: Any]? {
        guard let testo = r["testo"] as? String, !testo.isEmpty, testo.utf8.count <= 400_000 else { return nil }
        return ["testo": testo, "fonti": r["fonti"] as? [String: String] ?? [:], "impronta": r["impronta"] as? String ?? "", "fatto": r["fatto"] as? String ?? "",
                "scelti": Array((r["scelti"] as? [String] ?? []).prefix(500))]
    }

    // MARK: Mappa

    private func fileMappa(_ id: String) -> URL { base.appendingPathComponent("Mappe/\(id).json") }

    /// Come Claude ha messo in ordine i titoli della pagina, se l'ha fatto.
    func mappa(_ id: String) -> [String: Any]? {
        (try? Data(contentsOf: fileMappa(id))).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    /// Salva la mappa, oppure la toglie se non ce n'è una. Restituisce quello che è rimasto.
    @discardableResult
    func salvaMappa(_ id: String, _ nuova: [String: Any]?) throws -> [String: Any]? {
        guard let nuova else { try? fm.removeItem(at: fileMappa(id)); return nil }
        var resto = 3000
        let rami = Self.vociPulite(nuova["rami"], &resto)
        guard !rami.isEmpty else { throw ErroreLeggio(T("Questa mappa è vuota.")) }
        let m: [String: Any] = ["rami": rami, "fatto": nuova["fatto"] as? String ?? ""]
        try salva(m, in: "Mappe/\(id).json")
        return m
    }

    /// Una voce è {chiave} se è un titolo degli appunti, {titolo, emo} se è un blocco; in più ha `breve`, il riassunto, e quello che ci sta `dentro`.
    private static func vociPulite(_ voci: Any?, _ resto: inout Int, _ giu: Int = 0) -> [[String: Any]] {
        guard giu < 8, let voci = voci as? [[String: Any]] else { return [] }
        var pulite: [[String: Any]] = []
        for v in voci where resto > 0 {
            var p: [String: Any] = ["breve": String((v["breve"] as? String ?? "").prefix(300))]
            if let c = v["chiave"] as? String, !c.isEmpty { p["chiave"] = String(c.prefix(800)) }
            else if let t = v["titolo"] as? String, !t.isEmpty { p["titolo"] = String(t.prefix(200)); p["emo"] = String((v["emo"] as? String ?? "").prefix(4)) }
            else { continue }
            resto -= 1
            p["dentro"] = vociPulite(v["dentro"], &resto, giu + 1)
            pulite.append(p)
        }
        return pulite
    }

    // MARK: Cartelle

    /// Le cartelle le fa chi legge: non hanno un testo, contengono pagine, PDF e altre cartelle.
    func nuovaCartella(_ nome: String, in madre: String? = nil, con dentro: [String] = []) throws -> String {
        let id = "car" + Self.impronta(UUID().uuidString, 29)
        pagine.append(Pagina(id: id, titolo: try Self.nomeValido(nome), genitore: try cartellaValida(madre), ordine: 0, tipo: "cartella", aggiornata: Date()))
        try sposta(dentro, in: id)
        return id
    }

    private static func nomeValido(_ nome: String) throws -> String {
        let n = nome.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { throw ErroreLeggio(T("Serve un nome.")) }
        return String(n.prefix(200))
    }

    private func cartellaValida(_ id: String?) throws -> String? {
        guard let id else { return nil }
        guard pagina(id)?.tipo == "cartella" else { throw ErroreLeggio(T("Questa cartella non c’è più.")) }
        return id
    }

    /// Mette pagine e cartelle in un'altra cartella; nessuna: in cima.
    func sposta(_ id: [String], in dove: String?) throws {
        let dove = try cartellaValida(dove), sopra = dove.map { antenati($0).union([$0]) } ?? []
        guard sopra.isDisjoint(with: id) else { throw ErroreLeggio(T("Una cartella non può stare dentro sé stessa.")) }
        for i in pagine.indices where id.contains(pagine[i].id) { pagine[i].genitore = dove }
        try salvaIndice()
    }

    /// Il titolo di una pagina di appunti sta nel suo testo; quello di un PDF e di una cartella solo qui.
    func rinomina(_ id: String, _ nome: String) throws {
        guard let i = pagine.firstIndex(where: { $0.id == id }), pagine[i].tipo != "nota" else { throw ErroreLeggio(T("Questa pagina non c’è più.")) }
        pagine[i].titolo = try Self.nomeValido(nome)
        try salvaIndice()
    }

    // MARK: Paper

    /// I dati dei paper, per id della pagina.
    func fonti() -> [String: Fonte] {
        oggetto("fonti.json").compactMapValues { o in (try? JSONSerialization.data(withJSONObject: o)).flatMap { try? Self.lettore.decode(Fonte.self, from: $0) } }
    }

    func salvaFonte(_ id: String, _ f: Fonte?) throws {
        var tutte = fonti()
        tutte[id] = f
        try Self.scrittore.encode(tutte).write(to: base.appendingPathComponent("fonti.json"), options: .atomic)
    }

    /// Il paper che c'è già, anche se in un'altra cartella.
    func giàPresente(_ f: Fonte) -> String? {
        fonti().first { pagina($0.key) != nil && $0.value.stessa(f) }?.key
    }

    /// Aggiunge un paper. Senza PDF resta una pagina con il riassunto, finché non lo si allega.
    func aggiungiPaper(_ f: Fonte, pdf: Data?, in cartella: String?) throws -> String {
        let dove = try cartellaValida(cartella)
        if let c = giàPresente(f) {
            if let pdf, pagina(c)?.tipo == "nota" { try allega(pdf, a: c) }
            return c
        }
        let id = "pdf" + Self.impronta("paper:" + f.chiave, 29)
        try fm.createDirectory(at: self.cartella(id).appendingPathComponent("file"), withIntermediateDirectories: true)
        pagine.append(Pagina(id: id, titolo: f.titolo, genitore: dove, ordine: 9_999, tipo: "nota", aggiornata: Date()))
        try salvaFonte(id, f)
        if let pdf { try allega(pdf, a: id) } else {
            let dati = [f.autori.joined(separator: "; "), f.anno.map(String.init) ?? "", f.dove ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
            // Quello che arriva dai cataloghi è testo, non Markdown.
            let testo = { (s: String) in s.replacingOccurrences(of: #"([\\`*_\[\]<>#|])"#, with: #"\\$1"#, options: .regularExpression) }
            var righe = ["# \(testo(f.titolo))", testo(dati)]
            if let r = f.riassunto { righe += ["## \(T("Riassunto"))", testo(r)] }
            if let a = f.allegati { righe += ["## \(T("File"))", a.map { "- \(testo($0))" }.joined(separator: "\n")] }
            if let u = f.url, Fonti.indirizzoBuono(u) { righe.append("[\(T("Apri la pagina del paper"))](<\(u)>)") }
            try righe.filter { !$0.isEmpty }.joined(separator: "\n\n").appending("\n").write(to: self.cartella(id).appendingPathComponent("pagina.md"), atomically: true, encoding: .utf8)
            try salvaIndice()
        }
        return id
    }

    /// Mette il PDF a un paper che non ce l'aveva: da scheda diventa un PDF da leggere.
    func allega(_ pdf: Data, a id: String) throws {
        guard let i = pagine.firstIndex(where: { $0.id == id }), pagine[i].tipo != "cartella" else { throw ErroreLeggio(T("Questa pagina non c’è più.")) }
        guard pdf.prefix(1024).range(of: Data("%PDF-".utf8)) != nil else { throw ErroreLeggio(T("Questo file non è un PDF.")) }
        let nome = String(Self.nomeFile(pagine[i].titolo).prefix(90)).trimmingCharacters(in: .whitespaces) + ".pdf", dove = cartella(id).appendingPathComponent("file")
        try fm.createDirectory(at: dove, withIntermediateDirectories: true)
        try pdf.write(to: dove.appendingPathComponent(nome), options: .atomic)
        pagine[i].tipo = "pdf"
        pagine[i].file = nome
        pagine[i].aggiornata = Self.dopo(pagine[i].aggiornata)
        try salvaIndice()
    }

    // MARK: Confronto

    /// {colonne: [{id, nome, domanda}], celle: {paper: {colonna: {testo, pagina, passo, dubbio}}}, sintesi: {testo, fatto, impronta}}
    func confronto(_ id: String) -> [String: Any] { oggetto("Confronti/\(id).json") }

    /// Applica solo quello che cambia: due schermi possono riempire la stessa tabella. Un valore nullo toglie.
    @discardableResult
    func cambiaConfronto(_ id: String, _ nuovo: [String: Any]) throws -> [String: Any] {
        guard pagina(id)?.tipo == "cartella" else { throw ErroreLeggio(T("Questa cartella non c’è più.")) }
        var c = Self.confrontoPulito(confronto(id))
        let n = Self.confrontoPulito(nuovo)
        if nuovo["colonne"] != nil { c["colonne"] = n["colonne"] }
        if let s = nuovo["sintesi"] { c["sintesi"] = s is NSNull ? nil : n["sintesi"] }
        var celle = c["celle"] as? [String: [String: Any]] ?? [:]
        for (p, sue) in nuovo["celle"] as? [String: [String: Any]] ?? [:] {
            for (k, v) in sue { celle[p, default: [:]][k] = v is NSNull ? nil : (n["celle"] as? [String: [String: Any]])?[p]?[k] }
        }
        // Le caselle di una colonna tolta se ne vanno con lei.
        let vive = Set((c["colonne"] as? [[String: String]] ?? []).compactMap { $0["id"] })
        c["celle"] = celle.mapValues { $0.filter { vive.contains($0.key) } }.filter { !$0.value.isEmpty }
        try salva(c, in: "Confronti/\(id).json")
        return c
    }

    private static func confrontoPulito(_ c: [String: Any]) -> [String: Any] {
        let id = { (s: String?) in s.flatMap { $0.range(of: "^[a-z0-9]{4,64}$", options: .regularExpression) != nil ? $0 : nil } }
        var p: [String: Any] = [:]
        p["colonne"] = (c["colonne"] as? [[String: Any]] ?? []).prefix(40).compactMap { k -> [String: String]? in
            guard let i = id(k["id"] as? String), let n = k["nome"] as? String, let d = k["domanda"] as? String else { return nil }
            return ["id": i, "nome": String(n.prefix(300)), "domanda": String(d.prefix(2000))]
        }
        var celle: [String: [String: Any]] = [:]
        for (paper, sue) in c["celle"] as? [String: [String: Any]] ?? [:] where id(paper) != nil {
            for (k, v) in sue where id(k) != nil {
                guard let v = v as? [String: Any], let t = v["testo"] as? String else { continue }
                var q: [String: Any] = ["testo": String(t.prefix(8000)), "passo": String((v["passo"] as? String ?? "").prefix(2000)), "dubbio": v["dubbio"] as? Bool ?? false, "mia": v["mia"] as? Bool ?? false]
                if let n = v["pagina"] as? Int { q["pagina"] = n }
                celle[paper, default: [:]][k] = q
            }
        }
        p["celle"] = celle
        if let s = c["sintesi"] as? [String: Any], let t = s["testo"] as? String, !t.isEmpty, t.utf8.count <= 400_000 {
            p["sintesi"] = ["testo": t, "fatto": s["fatto"] as? String ?? "", "impronta": s["impronta"] as? String ?? "", "paper": (s["paper"] as? [String] ?? []).filter { id($0) != nil }] as [String: Any]
        }
        return p
    }

    // MARK: Cambiare il testo

    private func fileOriginale(_ id: String) -> URL { cartella(id).appendingPathComponent("originale.md") }

    /// Il testo com'era prima delle modifiche fatte in Leggio, se ce ne sono.
    func originale(_ id: String) -> String? { try? String(contentsOf: fileOriginale(id), encoding: .utf8) }

    /// Le pagine scritte in Leggio non hanno un originale altrove.
    static func natoQui(_ id: String) -> Bool { id.hasPrefix("mia") }

    static func titolo(di testo: String) -> String? {
        guard let riga = testo.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: true).first, riga.hasPrefix("# ") else { return nil }
        let t = riga.dropFirst(2).trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : t
    }

    /// Un disegno di Claude è un SVG già ripulito dall'interfaccia. Si ricontrolla qui, perché il file può essere aperto anche fuori da Leggio.
    static func disegnoValido(nome: String, testo: String) -> Bool {
        guard nome.range(of: "^disegno-[0-9a-f]{16}\\.svg$", options: .regularExpression) != nil, testo.utf8.count < 1_000_000,
              let radice = try? XMLDocument(xmlString: testo, options: .nodeLoadExternalEntitiesNever).rootElement(), radice.localName == "svg" else { return false }
        func bene(_ n: XMLElement) -> Bool {
            !["script", "foreignObject", "image", "style", "a", "iframe", "animate", "set"].contains(n.localName ?? "")
                && (n.attributes ?? []).allSatisfy { a in
                    let nome = (a.localName ?? "").lowercased(), v = (a.stringValue ?? "").lowercased()
                    return !nome.hasPrefix("on") && (nome != "href" || v.hasPrefix("#")) && !v.contains("javascript:")
                        && v.range(of: "url\\(\\s*['\"]?[^#'\"\\s]", options: .regularExpression) == nil
                }
                && (n.children ?? []).allSatisfy { ($0 as? XMLElement).map(bene) ?? true }
        }
        return bene(radice)
    }

    /// `prima` è il testo da cui è partito chi scrive: se nel frattempo è cambiato altrove non si sovrascrive.
    /// `disegni`: [{nome, testo}] dei disegni nuovi che il testo cita. Stanno con gli altri file della pagina.
    func modifica(_ id: String, testo: String, prima: String, disegni: [[String: String]] = []) throws {
        guard let i = pagine.firstIndex(where: { $0.id == id }), pagine[i].tipo == "nota" else { throw ErroreLeggio(T("Questa pagina non c’è più.")) }
        guard markdown(id) == prima else { throw ErroreLeggio(T("Questa pagina è cambiata su un altro schermo. Riaprila e riprova.")) }
        if !disegni.isEmpty {
            var legami = legami(id)
            let dove = cartella(id).appendingPathComponent("file")
            try fm.createDirectory(at: dove, withIntermediateDirectories: true)
            for d in disegni {
                guard let nome = d["nome"], let codice = d["testo"], Self.disegnoValido(nome: nome, testo: codice) else { throw ErroreLeggio(T("Questo disegno non si può salvare. Chiedine un altro.")) }
                try codice.write(to: dove.appendingPathComponent(nome), atomically: true, encoding: .utf8)
                legami[nome] = Legame(file: nome)
            }
            try Self.scrittore.encode(legami).write(to: cartella(id).appendingPathComponent("legami.json"), options: .atomic)
        }
        if !Self.natoQui(id) {
            if originale(id) == nil { try prima.write(to: fileOriginale(id), atomically: true, encoding: .utf8) }
            else if originale(id) == testo { try fm.removeItem(at: fileOriginale(id)) }
        }
        try testo.write(to: cartella(id).appendingPathComponent("pagina.md"), atomically: true, encoding: .utf8)
        pagine[i].titolo = Self.titolo(di: testo) ?? pagine[i].titolo
        pagine[i].aggiornata = Self.dopo(pagine[i].aggiornata)
        try salvaIndice()
    }

    /// La data di una modifica. Gli altri schermi capiscono da qui che la pagina è cambiata, e nell'indice si scrive senza i
    /// decimi: due modifiche nello stesso secondo devono avere comunque date diverse.
    static func dopo(_ prima: Date) -> Date { max(Date(), prima.addingTimeInterval(1)) }

    func nuovaPagina(_ titolo: String, in genitore: String?) throws -> String {
        let id = "mia" + Self.impronta(UUID().uuidString, 29), pulito = titolo.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        guard !pulito.isEmpty else { throw ErroreLeggio(T("Serve un titolo.")) }
        try fm.createDirectory(at: cartella(id).appendingPathComponent("file"), withIntermediateDirectories: true)
        try "# \(pulito)\n".write(to: cartella(id).appendingPathComponent("pagina.md"), atomically: true, encoding: .utf8)
        let madre = genitore.flatMap(pagina)
        pagine.append(Pagina(id: id, titolo: pulito, genitore: madre?.tipo == "pdf" ? madre?.genitore : madre?.id, ordine: 5_000, tipo: "nota", aggiornata: Date()))
        try salvaIndice()
        return id
    }

    private func salvaIndice() throws {
        try Self.scrittore.encode(pagine).write(to: base.appendingPathComponent("indice.json"), options: .atomic)
    }

    /// Toglie una pagina e tutto quello che contiene. I file, segni compresi, vanno nel Cestino.
    /// Di una cartella si toglie solo lei: quello che c'era dentro sale di un posto.
    func rimuovi(_ id: String) throws {
        if let c = pagina(id), c.tipo == "cartella" {
            try nelCestino(c.titolo, [(base.appendingPathComponent("Confronti/\(id).json"), "confronto.json")])
            for i in pagine.indices where pagine[i].genitore == id { pagine[i].genitore = c.genitore }
            pagine.removeAll { $0.id == id }
            return try salvaIndice()
        }
        var via: Set<String> = [id]
        var prima = 0
        while via.count != prima {
            prima = via.count
            for p in pagine where p.genitore.map(via.contains) == true { via.insert(p.id) }
        }
        try nelCestino(pagina(id)?.titolo ?? id, via.flatMap { p in
            [(cartella(p), p), (base.appendingPathComponent("Segni/\(p).json"), "\(p)-segni.json"), (fileRipasso(p), "\(p)-ripasso.json"), (fileMappa(p), "\(p)-mappa.json")]
        })
        try? salva(letture().filter { !via.contains($0.key) }, in: "letture.json")
        for p in fonti().keys where via.contains(p) { try? salvaFonte(p, nil) }
        pagine.removeAll { via.contains($0.id) }
        try salvaIndice()
    }

    /// Come si butta un file. Le prove lo cambiano, per non riempire il Cestino di chi le lancia.
    static var butta: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }

    /// Raccoglie dei file in una cartella con un nome che si capisce e la mette nel Cestino. Se non ci riesce, li rimette dov'erano.
    private func nelCestino(_ nome: String, _ file: [(da: URL, nome: String)]) throws {
        let esistono = file.filter { fm.fileExists(atPath: $0.da.path) }
        guard !esistono.isEmpty else { return }
        let sopra = fm.temporaryDirectory.appendingPathComponent("leggio-cestino-\(UUID().uuidString)"), raccolta = sopra.appendingPathComponent("Leggio - \(Self.nomeFile(nome))")
        try fm.createDirectory(at: raccolta, withIntermediateDirectories: true)
        var spostati: [(da: URL, a: URL)] = []
        do {
            for f in esistono {
                let a = raccolta.appendingPathComponent(f.nome)
                try fm.moveItem(at: f.da, to: a)
                spostati.append((f.da, a))
            }
            try Self.butta(raccolta)
            try? fm.removeItem(at: sopra)
        } catch {
            for f in spostati { try? fm.moveItem(at: f.a, to: f.da) }
            throw error
        }
    }

    // MARK: Importazione

    /// Importa un export di Notion (.zip), una copia di Leggio, una cartella o un documento.
    func importa(_ url: URL, nelCorso corso: String? = nil) throws -> EsitoImportazione {
        let est = { (u: URL) in u.pathExtension.lowercased() }
        if est(url) == "pdf" { return try importaPDF(url, nelCorso: corso) }
        guard fm.fileExists(atPath: url.path) else { throw ErroreLeggio(T("Non trovo più «{0}».", url.lastPathComponent)) }

        let lavoro = fm.temporaryDirectory.appendingPathComponent("leggio-\(UUID().uuidString)")
        try fm.createDirectory(at: lavoro, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: lavoro) }
        var radice = url.standardizedFileURL
        if est(url) == "zip" || est(url) == "leggio" {
            let dove = lavoro.appendingPathComponent("zip")
            try fm.createDirectory(at: dove, withIntermediateDirectories: true)
            try Self.scompatta(url, in: dove)
            // Gli export grandi arrivano come zip che contiene altri zip ("…-Part-1.zip").
            for interno in elenca(dove) where est(interno) == "zip" {
                try Self.scompatta(interno, in: dove)
                try fm.removeItem(at: interno)
            }
            radice = dove.standardizedFileURL
            if fm.fileExists(atPath: radice.appendingPathComponent(Self.manifesto).path) { return try importaCopia(radice) }
        }
        var èCartella: ObjCBool = false
        fm.fileExists(atPath: radice.path, isDirectory: &èCartella)
        let tutti = èCartella.boolValue ? elenca(radice) : [radice]
        if !èCartella.boolValue { radice = radice.deletingLastPathComponent() }

        let note = tutti.filter { ["md", "markdown"].contains(est($0)) }
        var documenti = tutti.filter { Convertitore.documenti.contains(est($0)) }
        var esito = EsitoImportazione()
        if note.isEmpty {
            documenti += tutti.filter { ["txt", "csv", "tsv"].contains(est($0)) }
            for f in tutti where est(f) == "pdf" && documenti.isEmpty { esito += try importaPDF(f, nelCorso: corso) }
        } else {
            // Le pagine di Notion hanno già il loro posto; in una cartella ci va quella che le contiene tutte.
            esito += try importa(note: note, base: radice, nelCorso: corso.flatMap(pagina)?.tipo == "cartella" ? corso : nil)
            // Quelli citati da una pagina sono già i suoi allegati.
            let citati = Set(try note.flatMap { f in try Self.collegamenti(Self.leggi(f)).map { Self.norma(f.deletingLastPathComponent().appendingPathComponent($0).standardizedFileURL.path) } })
            documenti.removeAll { citati.contains(Self.norma($0.path)) }
        }

        let convertiti = lavoro.appendingPathComponent("convertiti")
        try fm.createDirectory(at: convertiti, withIntermediateDirectories: true)
        var fatti: [URL] = [], origini: [String: String] = [:]
        for f in documenti {
            let relativo = String(Self.norma(f.path).dropFirst(Self.norma(radice.path).count))
            do {
                let pagine = try Convertitore(f, base: radice, dove: convertiti.appendingPathComponent((relativo as NSString).deletingLastPathComponent)).converti()
                if let prima = pagine.first { origini[Self.norma(prima.standardizedFileURL.path)] = relativo }
                fatti += pagine
            } catch {
                if tutti.count == 1 { throw error }
                esito.saltati.append(error.localizedDescription)
            }
        }
        // Un'immagine, o una cartella di foto degli appunti, diventa una pagina sola.
        let immagini = tutti.filter { Convertitore.immagini.contains(est($0)) }
        if tutti.count == immagini.count, !immagini.isEmpty {
            fatti.append(try Convertitore(url, base: radice, dove: convertiti).album(immagini))
        }
        if !fatti.isEmpty { esito += try importa(note: fatti.map(\.standardizedFileURL), base: convertiti.standardizedFileURL, origini: origini, nelCorso: corso) }
        if esito.apri == nil {
            throw ErroreLeggio(esito.saltati.first ?? T("In «{0}» non ho trovato appunti da leggere. Leggio apre: {1}.", url.lastPathComponent, Convertitore.estensioni.joined(separator: ", ")))
        }
        return esito
    }

    private static func leggi(_ f: URL) throws -> String {
        var codifica = String.Encoding.utf8
        return Convertitore.pulisci(try (try? String(contentsOf: f, encoding: .utf8)) ?? (try String(contentsOf: f, usedEncoding: &codifica)))
    }

    private struct Nota {
        var file: URL
        var id: String
        var nome: String
        var titolo: String
        var testo: String
        var link: [(scritto: String, file: URL?)]
    }

    /// `origini`: per i documenti convertiti, il percorso di quello vero. Da lì viene il loro identificativo.
    private func importa(note file: [URL], base cartellaBase: URL, origini: [String: String] = [:], nelCorso corso: String? = nil) throws -> EsitoImportazione {
        var note: [Nota] = []
        for f in file {
            let testo = try Self.leggi(f)
            let (nome, idNotion) = Self.separaId(f.deletingPathExtension().lastPathComponent)
            let relativo = Self.norma(f.path).dropFirst(Self.norma(cartellaBase.path).count)
            let id = idNotion ?? identificativo(origini[Self.norma(f.path)] ?? String(relativo), testo)
            let link = Self.collegamenti(testo).map { scritto -> (String, URL?) in
                guard !scritto.contains("://"), !scritto.hasPrefix("#"), !scritto.hasPrefix("mailto:") else { return (scritto, nil) }
                let u = f.deletingLastPathComponent().appendingPathComponent(scritto).standardizedFileURL
                // Solo file dentro l'export: un percorso con ".." non deve pescare altrove.
                guard Self.norma(u.path).hasPrefix(Self.norma(cartellaBase.path) + "/") else { return (scritto, nil) }
                return (scritto, u)
            }
            note.append(Nota(file: f, id: id, nome: nome, titolo: Self.titolo(di: testo) ?? nome, testo: testo, link: link))
        }
        let perPercorso = Dictionary(note.map { (Self.norma($0.file.path), $0) }, uniquingKeysWith: { a, _ in a })

        var esito = EsitoImportazione()
        var importate: [String] = []
        for nota in note {
            // Il genitore è la pagina che ha lo stesso nome della cartella; se sono più d'una, quella che la cita.
            let cartellaNota = nota.file.deletingLastPathComponent()
            let nomeCartella = Self.separaId(cartellaNota.lastPathComponent).nome
            let candidati = note.filter {
                $0.id != nota.id && Self.norma($0.nome) == Self.norma(nomeCartella)
                    && Self.norma($0.file.deletingLastPathComponent().path) == Self.norma(cartellaNota.deletingLastPathComponent().path)
            }
            let genitore = candidati.first { c in c.link.contains { $0.file.map { Self.norma($0.path) } == Self.norma(nota.file.path) } } ?? candidati.first

            let nuovaCartella = fm.temporaryDirectory.appendingPathComponent("leggio-pagina-\(UUID().uuidString)")
            let cartellaFile = nuovaCartella.appendingPathComponent("file")
            try fm.createDirectory(at: cartellaFile, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: nuovaCartella) }

            var legami: [String: Legame] = [:]
            var pdf: [(id: String, titolo: String, file: String)] = []
            for (scritto, destinazione) in nota.link where legami[Self.norma(scritto)] == nil {
                guard let destinazione else { continue }
                if let altra = perPercorso[Self.norma(destinazione.path)] {
                    legami[Self.norma(scritto)] = Legame(pagina: altra.id)
                    continue
                }
                var cartella: ObjCBool = false
                guard fm.fileExists(atPath: destinazione.path, isDirectory: &cartella), !cartella.boolValue else { continue }
                var nome = Self.nomeFile(destinazione.lastPathComponent)
                var n = 1
                while fm.fileExists(atPath: cartellaFile.appendingPathComponent(nome).path) {
                    n += 1
                    nome = "\(n)-" + Self.nomeFile(destinazione.lastPathComponent)
                }
                try fm.copyItem(at: destinazione, to: cartellaFile.appendingPathComponent(nome))
                if destinazione.pathExtension.lowercased() == "pdf" {
                    let id = "pdf" + Self.impronta(nota.id + "/" + destinazione.lastPathComponent, 29)
                    legami[Self.norma(scritto)] = Legame(pagina: id)
                    pdf.append((id, Self.titoloPDF(destinazione), nome))
                } else {
                    legami[Self.norma(scritto)] = Legame(file: nome)
                }
            }
            var testo = nota.testo
            if let originale = originale(nota.id) {
                // La pagina era stata cambiata qui: le due versioni si uniscono, con i file che servono a tutt'e due.
                let unita = Fusione.fondi(base: originale, mio: markdown(nota.id), nuovo: nota.testo)
                testo = unita.testo
                esito.contrasti += unita.contrasti
                if testo != nota.testo {
                    try nota.testo.write(to: nuovaCartella.appendingPathComponent("originale.md"), atomically: true, encoding: .utf8)
                    for (scritto, l) in self.legami(nota.id) where legami[scritto] == nil {
                        legami[scritto] = l
                        guard let nome = l.file else { continue }
                        try? fm.copyItem(at: cartella(nota.id).appendingPathComponent("file/\(nome)"), to: cartellaFile.appendingPathComponent(nome))
                    }
                }
            }
            try testo.write(to: nuovaCartella.appendingPathComponent("pagina.md"), atomically: true, encoding: .utf8)
            try Self.scrittore.encode(legami).write(to: nuovaCartella.appendingPathComponent("legami.json"))

            // I PDF diventano pagine a sé, dentro quella che li contiene.
            for p in pdf {
                let dove = cartella(p.id)
                try? fm.removeItem(at: dove)
                try fm.createDirectory(at: dove.appendingPathComponent("file"), withIntermediateDirectories: true)
                try fm.moveItem(at: cartellaFile.appendingPathComponent(p.file), to: dove.appendingPathComponent("file/\(p.file)"))
                registra(Pagina(id: p.id, titolo: pagina(p.id)?.titolo ?? p.titolo, genitore: nota.id, ordine: 0, tipo: "pdf", file: p.file, aggiornata: Date()), &esito)
            }
            try sostituisci(cartella(nota.id), con: nuovaCartella)
            registra(Pagina(id: nota.id, titolo: Self.titolo(di: testo) ?? nota.titolo, genitore: genitore?.id ?? pagina(nota.id).map(\.genitore) ?? corso.flatMap(pagina)?.id,
                            ordine: 0, tipo: "nota", aggiornata: Date()), &esito)
            importate.append(nota.id)
        }
        riordina()
        try salvaIndice()
        esito.mancanti = Set(importate.flatMap(mancanti)).count
        // Si apre la prima pagina senza genitore.
        esito.apri = importate.first { i in pagina(i)?.genitore.map { !importate.contains($0) } ?? true } ?? importate.first
        return esito
    }

    /// Due documenti diversi possono avere lo stesso nome ("Lezione 1.docx"): se quello che c'è non ha niente in comune, il nuovo è un'altra pagina.
    private func identificativo(_ percorso: String, _ testo: String) -> String {
        let righe = { (t: String) in Set(t.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count > 12 }) }
        let nuove = righe(testo)
        for n in 1... {
            let id = "md" + Self.impronta(n == 1 ? percorso : "\(percorso)#\(n)", 30)
            guard pagina(id) != nil else { return id }
            let vecchie = righe(originale(id) ?? markdown(id))
            if vecchie.isEmpty || nuove.isEmpty || vecchie.intersection(nuove).count * 10 >= min(vecchie.count, nuove.count) { return id }
        }
        fatalError()
    }

    // MARK: Copie di Leggio

    /// Una copia (.leggio) è uno zip con questo file, le cartelle delle pagine e i segni. Serve per i backup, per cambiare Mac e per passare le note a un compagno.
    static let manifesto = "leggio.json"
    private struct Manifesto: Codable {
        var formato = 1
        var soloNote: Bool
        var pagine: [Pagina]
    }

    /// Le pagine scelte e tutto quello che contengono.
    func conSottopagine(_ id: [String]) -> [Pagina] {
        var dentro = Set(id)
        for _ in pagine { let prima = dentro.count; for p in pagine where p.genitore.map(dentro.contains) == true { dentro.insert(p.id) }; if dentro.count == prima { break } }
        return pagine.filter { dentro.contains($0.id) }
    }

    func esportaCopia(_ id: [String], soloNote: Bool, in cartella: URL) throws {
        let scelte = pagine.filter { id.contains($0.id) }
        for c in ["Pagine", "Segni", "Ripassi", "Mappe", "Confronti"] { try fm.createDirectory(at: cartella.appendingPathComponent(c), withIntermediateDirectories: true) }
        for p in scelte {
            if p.tipo == "cartella" {
                let tabella = "Confronti/\(p.id).json"
                if !soloNote, fm.fileExists(atPath: base.appendingPathComponent(tabella).path) { try fm.copyItem(at: base.appendingPathComponent(tabella), to: cartella.appendingPathComponent(tabella)) }
                continue
            }
            if !soloNote { try fm.copyItem(at: self.cartella(p.id), to: cartella.appendingPathComponent("Pagine/\(p.id)")) }
            if !soloNote, ripasso(p.id) != nil { try fm.copyItem(at: fileRipasso(p.id), to: cartella.appendingPathComponent("Ripassi/\(p.id).json")) }
            if !soloNote, mappa(p.id) != nil { try fm.copyItem(at: fileMappa(p.id), to: cartella.appendingPathComponent("Mappe/\(p.id).json")) }
            if let s = try segni(p.id) { try s.write(to: cartella.appendingPathComponent("Segni/\(p.id).json")) }
        }
        if !soloNote { try Self.scrittore.encode(fonti().filter { id.contains($0.key) }).write(to: cartella.appendingPathComponent("fonti.json")) }
        let lette = letture().filter { id.contains($0.key) }
        try JSONSerialization.data(withJSONObject: lette, options: [.sortedKeys]).write(to: cartella.appendingPathComponent("letture.json"))
        try Self.scrittore.encode(Manifesto(soloNote: soloNote, pagine: scelte)).write(to: cartella.appendingPathComponent(Self.manifesto))
    }

    /// Aggiunge quello che manca e non sovrascrive niente: le pagine e le note che ci sono già restano come sono.
    private func importaCopia(_ radice: URL) throws -> EsitoImportazione {
        guard let m = try? Self.lettore.decode(Manifesto.self, from: Data(contentsOf: radice.appendingPathComponent(Self.manifesto))) else {
            throw ErroreLeggio(T("Questa copia di Leggio è rovinata o viene da una versione più nuova."))
        }
        var esito = EsitoImportazione(), sue: [String: Any] = [:]
        if let d = try? Data(contentsOf: radice.appendingPathComponent("letture.json")) { sue = (try? JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:] }
        let fonti = (try? Data(contentsOf: radice.appendingPathComponent("fonti.json"))).flatMap { try? Self.lettore.decode([String: Fonte].self, from: $0) } ?? [:]
        for p in m.pagine where Self.idValido(p.id) && p.tipo == "cartella" && !m.soloNote && pagina(p.id) == nil {
            pagine.append(Pagina(id: p.id, titolo: p.titolo, genitore: p.genitore, ordine: p.ordine, tipo: "cartella", aggiornata: p.aggiornata))
            if let d = try? Data(contentsOf: radice.appendingPathComponent("Confronti/\(p.id).json")), let c = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { _ = try? cambiaConfronto(p.id, c) }
        }
        for p in m.pagine where Self.idValido(p.id) && p.tipo != "cartella" {
            let da = radice.appendingPathComponent("Pagine/\(p.id)")
            var id = p.id
            if pagina(p.id) == nil {
                if !m.soloNote, fm.fileExists(atPath: da.path) {
                    try copiaPagina(p, da: da)
                    esito.nuove += 1
                    if let f = fonti[p.id] { try salvaFonte(p.id, f) }
                    if let l = sue[p.id] as? [String: Any] { _ = try salvaLettura(p.id, l) }
                } else if case let uguali = pagine.filter({ Self.norma($0.titolo) == Self.norma(p.titolo) }), uguali.count == 1 {
                    id = uguali[0].id   // la stessa pagina, importata da un altro Notion
                } else {
                    esito.saltati.append(T("La pagina «{0}» non c’è in questa libreria: le sue note restano fuori.", p.titolo.trimmingCharacters(in: .whitespaces)))
                    continue
                }
            }
            esito.apri = esito.apri ?? id
            if ripasso(id) == nil, let d = try? Data(contentsOf: radice.appendingPathComponent("Ripassi/\(p.id).json")), let r = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { _ = try? salvaRipasso(id, r) }
            if mappa(id) == nil, let d = try? Data(contentsOf: radice.appendingPathComponent("Mappe/\(p.id).json")), let m = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { _ = try? salvaMappa(id, m) }
            guard let d = try? Data(contentsOf: radice.appendingPathComponent("Segni/\(p.id).json")), let note = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] else { continue }
            let presenti = Set(try self.note(id).compactMap { $0["id"] as? String })
            let nuove = note.compactMap(Self.notaPulita).filter { !presenti.contains($0["id"] as! String) }
            if !nuove.isEmpty { try cambiaNote(id, cambiate: nuove, tolte: []); esito.note += nuove.count }
        }
        // Se la pagina che le conteneva non c'è, stanno in cima.
        for i in pagine.indices where pagine[i].genitore.map({ pagina($0) == nil }) == true { pagine[i].genitore = nil }
        try salvaIndice()
        esito.apri = esito.apri ?? m.pagine.first { $0.tipo == "cartella" && pagina($0.id) != nil }?.id
        if esito.apri == nil { throw ErroreLeggio(esito.saltati.first ?? T("Questa copia di Leggio è vuota.")) }
        return esito
    }

    private func copiaPagina(_ p: Pagina, da: URL) throws {
        let nuova = fm.temporaryDirectory.appendingPathComponent("leggio-pagina-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: nuova) }
        try fm.createDirectory(at: nuova.appendingPathComponent("file"), withIntermediateDirectories: true)
        // Si copiano solo i file che ci si aspetta: la copia può venire da qualcun altro.
        for f in elenca(da) {
            let interno = f.deletingLastPathComponent().lastPathComponent == "file"
            guard interno || ["pagina.md", "originale.md", "legami.json"].contains(f.lastPathComponent) else { continue }
            try fm.copyItem(at: f, to: nuova.appendingPathComponent(interno ? "file/\(f.lastPathComponent)" : f.lastPathComponent))
        }
        try sostituisci(cartella(p.id), con: nuova)
        var suo = p
        suo.file = p.file.map { ($0 as NSString).lastPathComponent }
        suo.tipo = suo.tipo == "pdf" && suo.file != nil ? "pdf" : "nota"
        pagine.append(suo)
    }

    /// Di una nota che arriva da fuori si tiene solo quello che Leggio sa leggere.
    private static func notaPulita(_ n: [String: Any]) -> [String: Any]? {
        guard let id = n["id"] as? String, id.range(of: "^[A-Za-z0-9-]{4,64}$", options: .regularExpression) != nil else { return nil }
        var p: [String: Any] = ["id": id, "nota": n["nota"] as? String ?? NSNull(), "nelTesto": n["nelTesto"] as? Bool ?? false, "creato": n["creato"] as? String ?? ""]
        p["colore"] = (n["colore"] as? String).flatMap { ["giallo", "verde", "rosa", "azzurro"].contains($0) ? $0 : nil } ?? NSNull()
        p["dialogo"] = (n["dialogo"] as? [[String: Any]] ?? []).compactMap { d -> [String: Any]? in
            guard let r = d["ruolo"] as? String, ["tu", "claude"].contains(r), let t = d["testo"] as? String else { return nil }
            var pulita: [String: Any] = ["ruolo": r, "testo": t]
            // Le modifiche agli appunti proposte in quella risposta: dove andavano, e quali sono state accettate.
            if let posti = d["posti"] as? [String: String] { pulita["posti"] = posti.filter { Int($0.key) != nil } }
            if let fatte = d["fatte"] as? [Int] { pulita["fatte"] = fatte }
            return pulita
        }
        p["ancora"] = NSNull()
        if let a = n["ancora"] as? [String: Any], let i = a["ini"] as? Int, let f = a["fine"] as? Int, let t = a["testo"] as? String {
            p["ancora"] = ["ini": i, "fine": f, "testo": t, "prima": a["prima"] as? String ?? "", "dopo": a["dopo"] as? String ?? ""] as [String: Any]
        }
        if let v = n["pagina"] as? Int { p["pagina"] = v }
        if let v = n["formula"] as? String { p["formula"] = v }
        if let v = n["grande"] as? Bool { p["grande"] = v }
        if let v = n["ripasso"] as? String, ["titolo", "frase"].contains(v) { p["ripasso"] = v }
        if n["importante"] as? Bool == true { p["importante"] = true }
        return p
    }

    private func importaPDF(_ url: URL, nelCorso corso: String?) throws -> EsitoImportazione {
        let id = "pdf" + Self.impronta((corso ?? "") + "/" + url.lastPathComponent, 29)
        let nome = Self.nomeFile(url.lastPathComponent)
        let nuova = fm.temporaryDirectory.appendingPathComponent("leggio-pagina-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: nuova) }
        try fm.createDirectory(at: nuova.appendingPathComponent("file"), withIntermediateDirectories: true)
        try fm.copyItem(at: url, to: nuova.appendingPathComponent("file/\(nome)"))
        try sostituisci(cartella(id), con: nuova)
        var esito = EsitoImportazione()
        // Il nome cambiato qui e la cartella scelta restano.
        registra(Pagina(id: id, titolo: pagina(id)?.titolo ?? Self.titoloPDF(url), genitore: pagina(id).map(\.genitore) ?? corso.flatMap(pagina)?.id, ordine: 9_999,
                        tipo: "pdf", file: nome, aggiornata: Date()), &esito)
        try salvaIndice()
        esito.apri = id
        return esito
    }

    private func registra(_ nuova: Pagina, _ esito: inout EsitoImportazione) {
        if let i = pagine.firstIndex(where: { $0.id == nuova.id }) {
            let data = Self.dopo(pagine[i].aggiornata)
            pagine[i] = nuova
            pagine[i].aggiornata = data
            esito.aggiornate += 1
        } else {
            pagine.append(nuova)
            esito.nuove += 1
        }
    }

    private func sostituisci(_ vecchia: URL, con nuova: URL) throws {
        if fm.fileExists(atPath: vecchia.path) {
            _ = try fm.replaceItemAt(vecchia, withItemAt: nuova)
        } else {
            try fm.moveItem(at: nuova, to: vecchia)
        }
    }

    /// Mette le sottopagine nell'ordine in cui la pagina madre le cita, e adotta quelle importate da sole.
    private func riordina() {
        for madre in pagine where madre.tipo == "nota" {
            let testo = markdown(madre.id), legami = legami(madre.id)
            var posto = 0
            for scritto in Self.collegamenti(testo) {
                guard let id = legami[Self.norma(scritto)]?.pagina ?? Self.idNotion(inURL: scritto),
                      let i = pagine.firstIndex(where: { $0.id == id }), id != madre.id else { continue }
                if pagine[i].genitore == nil, legami[Self.norma(scritto)] == nil,
                   sottopagine(testo).contains(id), !antenati(madre.id).contains(id) {
                    pagine[i].genitore = madre.id
                }
                if pagine[i].genitore == madre.id { pagine[i].ordine = posto; posto += 1 }
            }
        }
    }

    private func antenati(_ id: String) -> Set<String> {
        var visti: Set<String> = []
        var attuale = pagina(id)?.genitore
        while let a = attuale, visti.insert(a).inserted { attuale = pagina(a)?.genitore }
        return visti
    }

    /// Nell'export una sottopagina non inclusa è una riga fatta solo di un link a Notion.
    private func sottopagine(_ testo: String) -> [String] {
        testo.split(separator: "\n").compactMap { riga in
            let r = riga.trimmingCharacters(in: .whitespaces)
            guard r.hasPrefix("["), r.hasSuffix(")"), let link = Self.collegamenti(r).first,
                  Self.collegamenti(r).count == 1 else { return nil }
            return Self.idNotion(inURL: link)
        }
    }

    /// Sottopagine citate da questa pagina che non sono nella libreria.
    func mancanti(_ id: String) -> [String] {
        sottopagine(markdown(id)).filter { pagina($0) == nil }
    }

    // MARK: Attrezzi

    private func elenca(_ cartella: URL) -> [URL] {
        guard let e = fm.enumerator(at: cartella, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
                                    options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        return e.compactMap { ($0 as? URL)?.standardizedFileURL }.filter {
            let v = try? $0.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            return v?.isRegularFile == true && v?.isSymbolicLink != true && !$0.path.contains("/__MACOSX/")
        }.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    /// `tar` di macOS apre gli zip, legge bene gli accenti e rifiuta i percorsi che escono dalla cartella.
    static func scompatta(_ zip: URL, in cartella: URL) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        p.arguments = ["-x", "-k", "-f", zip.path, "-C", cartella.path]
        p.environment = ["LC_ALL": "en_US.UTF-8"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            throw ErroreLeggio(T("Non riesco ad aprire «{0}»: il file sembra rovinato o incompleto.", zip.lastPathComponent))
        }
    }

    /// Notion aggiunge un codice di 32 cifre al nome dei file: "Big Data 3edf…d69e" → ("Big Data", "3edf…d69e").
    static func separaId(_ nome: String) -> (nome: String, id: String?) {
        guard let r = nome.range(of: "[ _-]?[0-9a-f]{32}$", options: .regularExpression) else { return (nome, nil) }
        return (String(nome[..<r.lowerBound]).trimmingCharacters(in: .whitespaces), String(nome[r].suffix(32)))
    }

    static func idNotion(inURL url: String) -> String? {
        guard url.range(of: #"^https?://([a-z0-9-]+\.)*notion\.(com|so|site)/"#, options: .regularExpression) != nil,
              let r = url.range(of: #"[0-9a-f]{32}(?=$|[?#/])"#, options: .regularExpression) else { return nil }
        return String(url[r])
    }

    /// Le destinazioni dei link Markdown, nell'ordine e già decodificate. Ammette parentesi annidate: `(a_(1).pdf)`.
    static func collegamenti(_ testo: String) -> [String] {
        var trovati: [String] = []
        var resto = testo[...]
        while let apri = resto.range(of: "](") {
            var i = apri.upperBound
            var livello = 1
            while i < resto.endIndex {
                let c = resto[i]
                if c == "(" { livello += 1 }
                if c == ")" { livello -= 1; if livello == 0 { break } }
                if c == "\n" { break }
                i = resto.index(after: i)
            }
            if livello == 0 {
                var link = String(resto[apri.upperBound..<i]).trimmingCharacters(in: .whitespaces)
                if link.hasPrefix("<"), link.hasSuffix(">") { link = String(link.dropFirst().dropLast()) }
                trovati.append(link.removingPercentEncoding ?? link)
            }
            resto = resto[apri.upperBound...]
        }
        return trovati
    }

    /// I nomi dei file sul Mac possono avere gli accenti scomposti: si confrontano sempre composti.
    static func norma(_ s: String) -> String { s.precomposedStringWithCanonicalMapping }

    static func nomeFile(_ s: String) -> String {
        let pulito = norma(s).replacingOccurrences(of: "[/:\\\\]", with: "-", options: .regularExpression)
        return pulito.hasPrefix(".") ? "_" + pulito : String(pulito.suffix(120))
    }

    static func titoloPDF(_ url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: " +", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    static func impronta(_ s: String, _ cifre: Int) -> String {
        String(SHA256.hash(data: Data(norma(s).utf8)).map { String(format: "%02x", $0) }.joined().prefix(cifre))
    }
}
