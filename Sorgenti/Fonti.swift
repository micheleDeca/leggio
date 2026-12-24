import Foundation
import PDFKit

/// Quello che si sa di un paper: chi l'ha scritto, dove è uscito e da dove si scarica.
struct Fonte: Codable, Equatable {
    var titolo: String
    var autori: [String] = []      // "Cognome, Nome" quando il catalogo li distingue, altrimenti "Nome Cognome"
    var anno: Int?
    var dove: String?              // rivista, atti di una conferenza o archivio
    var volume: String?
    var numero: String?
    var pagine: String?
    var editore: String?
    var doi: String?
    var arxiv: String?
    var zenodo: String?
    var url: String?               // la pagina del paper
    var pdf: String?               // da dove si scarica, se è libero
    var riassunto: String?
    var citato: Int?
    var genere: String?            // articolo, atti, preprint, libro, dati, software, altro
    var allegati: [String]?        // i file che non sono PDF, per esempio di un dataset su Zenodo

    /// Il modo in cui lo si riconosce: lo stesso paper trovato due volte ha la stessa chiave.
    var chiave: String {
        if let doi { return "doi:\(doi.lowercased())" }
        if let arxiv { return "arxiv:\(arxiv.lowercased())" }
        if let zenodo { return "zenodo:\(zenodo)" }
        return "titolo:" + (Self.lettere(titolo).isEmpty ? url ?? "" : Self.lettere(titolo))
    }

    /// Un preprint e l'articolo pubblicato hanno codici diversi ma lo stesso titolo.
    func stessa(_ f: Fonte) -> Bool {
        func uguali(_ a: String?, _ b: String?) -> Bool { a != nil && a?.lowercased() == b?.lowercased() }
        if uguali(doi, f.doi) || uguali(arxiv, f.arxiv) || uguali(zenodo, f.zenodo) { return true }
        let a = Self.lettere(titolo), b = Self.lettere(f.titolo)
        return a.count > 24 && a == b
    }

    static func lettere(_ s: String) -> String {
        String(s.decomposedStringWithCompatibilityMapping.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && !CharacterSet.nonBaseCharacters.contains($0) })
    }

    /// Quello che manca lo mette l'altra.
    func completata(con f: Fonte) -> Fonte {
        var r = self
        if r.autori.isEmpty { r.autori = f.autori }
        r.anno = r.anno ?? f.anno; r.dove = r.dove ?? f.dove; r.volume = r.volume ?? f.volume; r.numero = r.numero ?? f.numero
        r.pagine = r.pagine ?? f.pagine; r.editore = r.editore ?? f.editore; r.doi = r.doi ?? f.doi; r.arxiv = r.arxiv ?? f.arxiv
        r.zenodo = r.zenodo ?? f.zenodo; r.url = r.url ?? f.url; r.pdf = r.pdf ?? f.pdf; r.riassunto = r.riassunto ?? f.riassunto
        r.citato = r.citato ?? f.citato; r.genere = r.genere ?? f.genere; r.allegati = r.allegati ?? f.allegati
        return r
    }

    /// I cataloghi mandano testi con dentro pezzi di HTML e di XML.
    static func pulito(_ s: String?) -> String? {
        guard var t = s else { return nil }
        t = t.replacingOccurrences(of: "<[^>]{1,200}>", with: " ", options: .regularExpression)
        for (da, a) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&nbsp;", " "), ("&amp;", "&")] { t = t.replacingOccurrences(of: da, with: a) }
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : String(t.prefix(6000))
    }
}

/// Cerca i paper nei cataloghi aperti e scarica quelli liberi. Non servono chiavi né account, e parte solo quello che si è scritto nella ricerca.
///
/// OpenAlex per cercare ovunque (Crossref se per oggi non risponde più), arXiv e Zenodo per i loro archivi, doi.org per i dati di un DOI.
actor Fonti {
    /// Come si va in rete. Le prove ne mettono una finta.
    static var rete: @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse) = { r in
        let (d, risposta) = try await sessione.data(for: r, delegate: rimandi)
        guard let h = risposta as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (d, h)
    }
    private static let rimandi = Rimandi()
    /// Un sito può rimandare altrove: vale la stessa regola dei link.
    private final class Rimandi: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest n: URLRequest) async -> URLRequest? {
            Fonti.indirizzoBuono(n.url?.absoluteString ?? "") ? n : nil
        }
    }
    private static let sessione: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 25
        c.timeoutIntervalForResource = 180
        c.httpShouldSetCookies = false
        c.httpAdditionalHeaders = ["User-Agent": "Leggio"]
        return URLSession(configuration: c)
    }()

    // MARK: Cercare

    /// `dove`: ovunque, arxiv o zenodo. Se nel testo ci sono DOI o link si cercano proprio quelli, anche dieci insieme.
    func cerca(_ testo: String, dove: String) async throws -> [Fonte] {
        let codici = Self.codici(in: testo)
        if !codici.isEmpty { return try await trova(codici) }
        let q = testo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count > 1 else { return [] }
        switch dove {
        case "arxiv": return try await arxiv(["search_query": Self.perArxiv(q), "max_results": "20"])
        case "zenodo": return try await zenodo(["q": Self.perZenodo(q), "size": "20", "sort": "bestmatch"])
        default:
            do { return try await openAlex(q) } catch { return try await crossref(q) }
        }
    }

    enum Codice: Hashable { case doi(String), arxiv(String), zenodo(String), pdf(String) }

    /// I paper indicati per nome: DOI, codici di arXiv, pagine di Zenodo e link a un PDF.
    static func codici(in testo: String) -> [Codice] {
        var trovati: [Codice] = []
        for parola in testo.split(whereSeparator: { $0.isWhitespace || "<>\"«»".contains($0) }).prefix(60) {
            let p = parola.trimmingCharacters(in: CharacterSet(charactersIn: ".,;()[]{}")), s = p.removingPercentEncoding ?? p
            func primo(_ e: String) -> String? {
                guard let r = try? NSRegularExpression(pattern: e, options: .caseInsensitive), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let q = Range(m.range(at: 1), in: s) else { return nil }
                return String(s[q])
            }
            var c: Codice?
            if let z = primo(#"zenodo\.org/(?:api/)?records?/(\d+)"#) ?? primo(#"10\.5281/zenodo\.(\d+)"#) { c = .zenodo(z) }
            else if let a = primo(#"arxiv(?:\.org/(?:abs|pdf|html)/|[:.])\s*(\d{4}\.\d{4,5}|[a-z-]+(?:\.[a-z]{2})?/\d{7})"#) ?? primo(#"^(\d{4}\.\d{4,5})(?:v\d+)?$"#) { c = .arxiv(a) }
            else if let d = primo(#"(10\.\d{4,9}/[^\s?#]+)"#) { c = .doi(d.lowercased()) }
            else if let u = primo(#"^(https://.+\.pdf)(?:[?#].*)?$"#), indirizzoBuono(u) { c = .pdf(p) }
            if let c, !trovati.contains(c) { trovati.append(c) }
        }
        return trovati
    }

    /// Quello che torna da una delle ricerche fatte insieme.
    private struct Trovata: Sendable {
        let posto: Int
        var fonte: Fonte?
        var errore: Error?
    }

    private func trova(_ codici: [Codice]) async throws -> [Fonte] {
        var fatte: [Codice: Fonte] = [:], errore: Error?
        // arXiv vuole una richiesta alla volta, ma ne accetta tanti insieme.
        let suoi = codici.compactMap { c in if case .arxiv(let a) = c { a } else { nil } }
        if !suoi.isEmpty {
            do { for f in try await arxiv(["id_list": suoi.joined(separator: ","), "max_results": "\(suoi.count)"]) { if let a = f.arxiv { fatte[.arxiv(suoi.first { $0.lowercased() == a.lowercased() } ?? a)] = f } } } catch { errore = error }
        }
        for case .pdf(let u) in codici { fatte[.pdf(u)] = Fonte(titolo: Libreria.titoloPDF(URL(string: u) ?? URL(fileURLWithPath: u)), url: u, pdf: u) }
        // Dal gruppo torna il posto nell'elenco, non il codice: con il codice l'app compilata per l'uso vero si chiudeva da sola.
        await withTaskGroup(of: Trovata.self) { g in
            for (i, c) in codici.enumerated() {
                switch c {
                case .doi(let d): g.addTask { do { return Trovata(posto: i, fonte: try await self.daDOI(d)) } catch { return Trovata(posto: i, errore: error) } }
                case .zenodo(let n): g.addTask { do { return Trovata(posto: i, fonte: try await self.daZenodo(n)) } catch { return Trovata(posto: i, errore: error) } }
                case .arxiv, .pdf: continue
                }
            }
            for await t in g { if let f = t.fonte { fatte[codici[t.posto]] = f } else { errore = t.errore } }
        }
        let trovate = codici.compactMap { fatte[$0] }
        if trovate.isEmpty, let errore { throw errore }
        return trovate
    }

    /// I dati di un PDF che si ha già: dal DOI scritto nelle prime pagine, oppure dal titolo.
    func riconosci(_ file: URL) async throws -> Fonte? {
        guard let d = PDFDocument(url: file), let prima = d.page(at: 0) else { return nil }
        let testo = (prima.string ?? "") + "\n" + (d.page(at: 1)?.string ?? "")
        let titolo = Self.titolo(prima)
        let certo = { (f: Fonte) -> Bool in
            let suo = Fonte.lettere(f.titolo)
            return suo.count > 12 && Fonte.lettere(String(testo.prefix(5000))).contains(suo)
        }
        // Nella prima pagina possono esserci DOI di altri lavori: vale solo quello il cui titolo si legge davvero nel PDF.
        for c in Self.codici(in: testo.replacingOccurrences(of: "doi:", with: " ", options: .caseInsensitive)).prefix(4) {
            if case .pdf = c { continue }
            if let f = try? await trova([c]).first, certo(f) { return f }
        }
        guard let titolo else { return nil }
        return try await cerca(titolo, dove: "ovunque").first(where: certo)
    }

    /// Il titolo è la scritta più grande della prima pagina.
    private static func titolo(_ p: PDFPage) -> String? {
        guard let a = p.attributedString, a.length > 20 else { return nil }
        var pezzi: [(quanto: Double, testo: String)] = []
        a.enumerateAttribute(.font, in: NSRange(location: 0, length: min(a.length, 6000))) { f, dove, _ in
            pezzi.append((Double((f as? NSFont)?.pointSize ?? 0), (a.string as NSString).substring(with: dove)))
        }
        for quanto in Set(pezzi.map { ($0.quanto * 2).rounded() / 2 }).sorted(by: >).prefix(4) {
            let t = pezzi.filter { abs($0.quanto - quanto) < 0.6 }.map(\.testo).joined(separator: " ").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            if t.count > 15, t.split(separator: " ").count > 2, !t.lowercased().hasPrefix("arxiv:") { return String(t.prefix(260)) }
        }
        return nil
    }

    // MARK: Scaricare

    /// Il PDF di un paper, se è libero. Un errore dice perché non si è potuto scaricare.
    func scarica(_ f: Fonte) async throws -> Data {
        guard let u = f.pdf, Self.indirizzoBuono(u) else { throw ErroreLeggio(T("Di questo paper non c’è un PDF libero.")) }
        let d: Data
        do { d = try await prendi(u) } catch let e as ErroreLeggio { throw e } catch { throw ErroreLeggio(T("Il sito non lascia scaricare il PDF da qui.")) }
        guard d.prefix(1024).range(of: Data("%PDF-".utf8)) != nil, PDFDocument(data: d) != nil else { throw ErroreLeggio(T("Il sito non lascia scaricare il PDF da qui.")) }
        return d
    }

    /// Solo siti veri e cifrati: un link non deve far bussare Leggio agli apparecchi di casa.
    static func indirizzoBuono(_ s: String) -> Bool {
        guard let u = URLComponents(string: s), u.scheme?.lowercased() == "https", let h = u.host?.lowercased(), u.user == nil else { return false }
        return h.contains(".") && !h.contains(":") && !h.hasSuffix(".local") && !h.hasSuffix(".localhost") && h.range(of: #"^[\d.]+$"#, options: .regularExpression) == nil
    }

    private var prossimaArxiv = Date.distantPast

    private func prendi(_ indirizzo: String, accetta: String? = nil) async throws -> Data {
        guard let u = URL(string: indirizzo) else { throw URLError(.badURL) }
        // arXiv chiede almeno tre secondi fra una richiesta e l'altra.
        if u.host?.hasSuffix("arxiv.org") == true {
            let quando = max(Date(), prossimaArxiv)
            prossimaArxiv = quando.addingTimeInterval(3)
            if quando.timeIntervalSinceNow > 0 { try await Task.sleep(for: .seconds(quando.timeIntervalSinceNow)) }
        }
        var r = URLRequest(url: u)
        if let accetta { r.setValue(accetta, forHTTPHeaderField: "Accept") }
        let d: Data, h: HTTPURLResponse
        do { (d, h) = try await Self.rete(r) } catch let e as URLError where [.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .dnsLookupFailed].contains(e.code) {
            throw ErroreLeggio(T("Non c’è Internet."))
        }
        if h.statusCode == 429 { throw ErroreLeggio(T("{0} per ora non risponde più: riprova fra un po’, o cerca in un altro archivio.", u.host ?? "")) }
        guard h.statusCode == 200 else { throw h.statusCode == 404 ? ErroreLeggio(T("Non trovo questo paper.")) : URLError(.badServerResponse) }
        return d
    }

    private func json(_ indirizzo: String, accetta: String? = nil) async throws -> [String: Any] {
        guard let o = try JSONSerialization.jsonObject(with: await prendi(indirizzo, accetta: accetta)) as? [String: Any] else { throw URLError(.cannotParseResponse) }
        return o
    }

    private static func con(_ base: String, _ campi: [String: String]) -> String {
        var u = URLComponents(string: base)!
        u.queryItems = campi.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // Un + in un indirizzo vale uno spazio.
        u.percentEncodedQuery = u.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return u.string!
    }

    // MARK: OpenAlex e Crossref

    private static let campiAlex = "id,doi,ids,title,authorships,publication_year,primary_location,best_oa_location,type,cited_by_count,biblio,abstract_inverted_index"

    private func openAlex(_ q: String) async throws -> [Fonte] {
        let r = try await json(Self.con("https://api.openalex.org/works", ["search": q, "per-page": "20", "select": Self.campiAlex]))
        return (r["results"] as? [[String: Any]] ?? []).compactMap(Self.daAlex)
    }

    static func daAlex(_ o: [String: Any]) -> Fonte? {
        guard let titolo = Fonte.pulito(o["title"] as? String) else { return nil }
        let prima = o["primary_location"] as? [String: Any], libera = o["best_oa_location"] as? [String: Any], sorgente = prima?["source"] as? [String: Any], b = o["biblio"] as? [String: Any]
        var f = Fonte(titolo: titolo)
        f.autori = (o["authorships"] as? [[String: Any]] ?? []).prefix(60).compactMap { Fonte.pulito(($0["author"] as? [String: Any])?["display_name"] as? String) }
        f.anno = o["publication_year"] as? Int
        f.dove = Fonte.pulito(sorgente?["display_name"] as? String)
        f.volume = b?["volume"] as? String
        f.numero = b?["issue"] as? String
        if let da = b?["first_page"] as? String { f.pagine = (b?["last_page"] as? String).map { $0 == da ? da : "\(da)-\($0)" } ?? da }
        f.doi = (o["doi"] as? String).map { $0.replacingOccurrences(of: "https://doi.org/", with: "").lowercased() }
        if let a = (o["ids"] as? [String: Any])?["arxiv"] as? String, case .arxiv(let n)? = codici(in: a).first { f.arxiv = n }
        (f.doi, f.arxiv) = senzaDOIdArxiv(f.doi, f.arxiv)
        f.url = f.doi.map { "https://doi.org/\($0)" } ?? f.arxiv.map { "https://arxiv.org/abs/\($0)" } ?? prima?["landing_page_url"] as? String
        f.pdf = libera?["pdf_url"] as? String ?? f.arxiv.map { "https://arxiv.org/pdf/\($0)" }
        f.citato = o["cited_by_count"] as? Int
        f.genere = genere((prima?["raw_type"] as? String) ?? (o["type"] as? String) ?? "", tipo: sorgente?["type"] as? String)
        if let parole = o["abstract_inverted_index"] as? [String: [Int]] {
            f.riassunto = Fonte.pulito(parole.flatMap { p, posti in posti.map { ($0, p) } }.sorted { $0.0 < $1.0 }.map(\.1).joined(separator: " "))
        }
        return f
    }

    /// arXiv dà un DOI anche ai suoi preprint: vale il codice di arXiv.
    private static func senzaDOIdArxiv(_ doi: String?, _ arxiv: String?) -> (String?, String?) {
        guard let doi, doi.lowercased().hasPrefix("10.48550/arxiv.") else { return (doi, arxiv) }
        return (nil, arxiv ?? String(doi.dropFirst("10.48550/arxiv.".count)))
    }

    private func crossref(_ q: String) async throws -> [Fonte] {
        let r = try await json(Self.con("https://api.crossref.org/works", ["query.bibliographic": q, "rows": "20"]))
        return ((r["message"] as? [String: Any])?["items"] as? [[String: Any]] ?? []).compactMap(Self.daCSL)
    }

    /// Il formato di doi.org, che è quasi quello di Crossref.
    static func daCSL(_ o: [String: Any]) -> Fonte? {
        func uno(_ k: String) -> String? { Fonte.pulito(o[k] as? String ?? (o[k] as? [String])?.first) }
        guard let titolo = uno("title") else { return nil }
        var f = Fonte(titolo: titolo)
        f.autori = (o["author"] as? [[String: Any]] ?? []).prefix(60).compactMap { a in
            if let c = Fonte.pulito(a["family"] as? String) { return Fonte.pulito(a["given"] as? String).map { "\(c), \($0)" } ?? c }
            return Fonte.pulito(a["literal"] as? String ?? a["name"] as? String)
        }
        let data = (o["issued"] as? [String: Any] ?? o["published"] as? [String: Any])?["date-parts"] as? [[Any]]
        f.anno = data?.first?.first.flatMap { $0 as? Int ?? Int("\($0)") }
        f.dove = uno("container-title")
        f.volume = uno("volume")
        f.numero = uno("issue")
        f.pagine = uno("page")
        f.editore = uno("publisher")
        f.doi = (o["DOI"] as? String)?.lowercased()
        (f.doi, f.arxiv) = senzaDOIdArxiv(f.doi, nil)
        f.url = f.doi.map { "https://doi.org/\($0)" } ?? f.arxiv.map { "https://arxiv.org/abs/\($0)" }
        f.riassunto = uno("abstract")
        f.genere = genere(o["type"] as? String ?? "", tipo: nil)
        f.citato = o["is-referenced-by-count"] as? Int
        return f
    }

    private static func genere(_ grezzo: String, tipo: String?) -> String {
        let g = grezzo.lowercased()
        if g.contains("dataset") { return "dati" }
        if g.contains("software") { return "software" }
        if g.contains("proceedings") || g.contains("conference") || tipo == "conference" { return "atti" }
        if g.contains("preprint") || g.contains("posted-content") || tipo == "repository" { return "preprint" }
        if g.contains("book") || g.contains("monograph") { return "libro" }
        return g.contains("article") || g.contains("journal") || g.contains("review") ? "articolo" : "altro"
    }

    /// I dati li dà chi ha registrato il DOI; dove trovare il PDF libero lo sa OpenAlex, che per un paper solo non fa contare la richiesta.
    private func daDOI(_ doi: String) async throws -> Fonte {
        let scritto = doi.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? doi
        async let dati = try? json("https://doi.org/\(scritto)", accetta: "application/vnd.citationstyles.csl+json")
        async let alex = try? json(Self.con("https://api.openalex.org/works/doi:\(scritto)", ["select": Self.campiAlex]))
        let a = (await dati).flatMap(Self.daCSL), b = (await alex).flatMap(Self.daAlex)
        guard var f = a.map({ x in b.map(x.completata) ?? x }) ?? b else { throw ErroreLeggio(T("Non trovo questo paper.")) }
        if let g = b?.genere, f.genere == "altro" { f.genere = g }
        return f
    }

    // MARK: arXiv

    private static func perArxiv(_ q: String) -> String {
        q.contains(":") ? q : q.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "-" }).map { "all:\($0)" }.joined(separator: " AND ")
    }

    private func arxiv(_ campi: [String: String]) async throws -> [Fonte] {
        let x = try XMLDocument(data: await prendi(Self.con("https://export.arxiv.org/api/query", campi)), options: .nodeLoadExternalEntitiesNever)
        return (x.rootElement()?.elements(forName: "entry") ?? []).compactMap(Self.daArxiv)
    }

    static func daArxiv(_ e: XMLElement) -> Fonte? {
        func uno(_ k: String) -> String? { Fonte.pulito((e.elements(forName: k).first ?? e.elements(forName: "arxiv:\(k)").first)?.stringValue) }
        guard let titolo = uno("title"), let id = uno("id"), case .arxiv(let n)? = codici(in: id).first else { return nil }
        var f = Fonte(titolo: titolo)
        f.autori = e.elements(forName: "author").prefix(60).compactMap { Fonte.pulito($0.elements(forName: "name").first?.stringValue) }
        f.anno = uno("published").flatMap { Int($0.prefix(4)) }
        f.arxiv = n
        f.doi = uno("doi")?.lowercased()
        f.dove = uno("journal_ref") ?? "arXiv"
        f.url = "https://arxiv.org/abs/\(n)"
        f.pdf = "https://arxiv.org/pdf/\(n)"
        f.riassunto = uno("summary")
        f.genere = "preprint"
        return f
    }

    // MARK: Zenodo

    /// Una parola con segni strani farebbe fallire la ricerca di Zenodo.
    private static func perZenodo(_ q: String) -> String {
        q.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { "+\($0)" }.joined(separator: " ")
    }

    private func zenodo(_ campi: [String: String]) async throws -> [Fonte] {
        let r = try await json(Self.con("https://zenodo.org/api/records", campi))
        return ((r["hits"] as? [String: Any])?["hits"] as? [[String: Any]] ?? []).compactMap(Self.daRecord)
    }

    private func daZenodo(_ n: String) async throws -> Fonte {
        guard let f = Self.daRecord(try await json("https://zenodo.org/api/records/\(n)")) else { throw ErroreLeggio(T("Non trovo questo paper.")) }
        return f
    }

    static func daRecord(_ o: [String: Any]) -> Fonte? {
        let m = o["metadata"] as? [String: Any] ?? [:], rivista = m["journal"] as? [String: Any], file = o["files"] as? [[String: Any]] ?? []
        guard let titolo = Fonte.pulito(m["title"] as? String ?? o["title"] as? String), let n = (o["id"] as? Int).map(String.init) ?? o["id"] as? String else { return nil }
        var f = Fonte(titolo: titolo)
        f.autori = (m["creators"] as? [[String: Any]] ?? []).prefix(60).compactMap { Fonte.pulito($0["name"] as? String) }
        f.anno = (m["publication_date"] as? String).flatMap { Int($0.prefix(4)) }
        f.dove = Fonte.pulito(rivista?["title"] as? String) ?? "Zenodo"
        f.volume = rivista?["volume"] as? String
        f.numero = rivista?["issue"] as? String
        f.pagine = rivista?["pages"] as? String
        f.doi = (o["doi"] as? String ?? m["doi"] as? String)?.lowercased()
        f.zenodo = n
        f.url = "https://zenodo.org/records/\(n)"
        f.riassunto = Fonte.pulito(m["description"] as? String)
        let tipo = m["resource_type"] as? [String: Any], g = tipo?["type"] as? String ?? "", sotto = tipo?["subtype"] as? String ?? ""
        f.genere = g == "dataset" ? "dati" : g == "software" ? "software" : sotto.contains("conference") ? "atti" : sotto == "article" ? "articolo" : sotto == "preprint" ? "preprint" : sotto == "book" ? "libro" : "altro"
        f.pdf = file.first { ($0["key"] as? String)?.lowercased().hasSuffix(".pdf") == true }.flatMap { ($0["links"] as? [String: Any])?["self"] as? String }
        let altri = file.compactMap { $0["key"] as? String }.filter { !$0.lowercased().hasSuffix(".pdf") }
        f.allegati = altri.isEmpty ? nil : Array(altri.prefix(20))
        return f
    }
}
