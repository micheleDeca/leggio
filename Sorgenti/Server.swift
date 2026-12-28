import AppKit
import CoreImage.CIFilterBuiltins
import CryptoKit
import Network
import SystemConfiguration
import UniformTypeIdentifiers

/// Chi riceve gli eventi: la finestra del Mac o un tablet collegato.
@MainActor
protocol Ascoltatore: AnyObject {
    func manda(_ evento: String, _ dati: Any)
}

/// Un tablet collegato. Gli eventi restano da parte per un po': se la connessione cade, quando torna riceve quelli persi.
@MainActor
final class Tablet: Ascoltatore {
    fileprivate var ultimo = 0
    fileprivate var recenti: [(n: Int, riga: Data)] = []
    fileprivate var linea: Connessione?
    fileprivate var visto = Date()

    func manda(_ evento: String, _ dati: Any) {
        guard let json = try? JSONSerialization.data(withJSONObject: ["evento": evento, "dati": dati]) else { return }
        ultimo += 1
        let riga = Data("id: \(ultimo)\ndata: ".utf8) + json + Data("\n\n".utf8)
        recenti.append((ultimo, riga))
        if recenti.count > 3000 { recenti.removeFirst(1000) }
        linea?.scrivi(riga)
    }
}

/// Fa vedere Leggio nel browser di un tablet. È spento finché non lo si accende dall'app.
///
/// Risponde solo a chi sta sulla stessa rete o su Tailscale. L'interfaccia è pubblica, ma appunti, note e Claude
/// si raggiungono solo dopo aver dato il codice: chi lo dà riceve un cookie, di cui sul Mac resta soltanto l'impronta.
@MainActor
final class Server {
    nonisolated static let portaSolita: UInt16 = 8347
    /// Quello che un tablet può chiedere. Importare, esportare, togliere pagine, collegare Claude e tutto ciò che riguarda i file del Mac resta al Mac.
    private static let permesse: Set = ["avvio", "pagina", "testi", "salvaSegni", "salvaStato", "salvaLettura", "salvaRipasso", "salvaMappa", "salvaConfronto", "cartella", "fuoriCartella", "nuovaCartella", "sposta", "rinomina",
                                         "cercaPaper", "aggiungiPaper", "trovaDati", "testoPDF", "salvaImpostazioni", "modifica", "nuovaPagina", "traduci",
                                         "lingueTraduzione", "claudeStato", "chiedi", "ferma", "errore"]

    typealias Esito = (Any?, String?) -> Void
    private let esegui: (String, [String: Any], Ascoltatore, @escaping Esito) -> Void
    private let file: (String) -> URL?
    private let archivio: URL
    var suCambio: (() -> Void)?

    private struct Memoria: Codable {
        var codice: String
        var sessioni: [String]     // impronte SHA-256 dei cookie
    }
    private var memoria: Memoria
    private var ascolto: NWListener?
    private var connessioni: [ObjectIdentifier: Connessione] = [:]
    private var tablet: [String: Tablet] = [:]
    private var errore: String?
    private var sbagli = 0
    private var bloccatoFino = Date.distantPast
    private var battito: Timer?
    private var attivita: (sveglio: Bool, token: NSObjectProtocol)?
    private let istanza = UUID().uuidString
    private(set) var porta: UInt16 = 0

    var attivo: Bool { ascolto != nil }
    var collegati: [Tablet] { tablet.values.filter { $0.linea != nil } }

    init(archivio: URL, file: @escaping (String) -> URL?, esegui: @escaping (String, [String: Any], Ascoltatore, @escaping Esito) -> Void) {
        self.archivio = archivio
        self.file = file
        self.esegui = esegui
        memoria = (try? JSONDecoder().decode(Memoria.self, from: Data(contentsOf: archivio))) ?? Memoria(codice: Self.codiceNuovo(), sessioni: [])
    }

    // MARK: Accendere e spegnere

    func accendi(porta richiesta: UInt16 = portaSolita) {
        guard ascolto == nil else { return }
        errore = nil
        let parametri = NWParameters.tcp
        parametri.allowLocalEndpointReuse = true
        do {
            let a = try NWListener(using: parametri, on: NWEndpoint.Port(rawValue: richiesta) ?? .any)
            a.newConnectionHandler = { [weak self] c in MainActor.assumeIsolated { self?.accogli(c) } }
            a.stateUpdateHandler = { [weak self, weak a] stato in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    switch stato {
                    case .ready:
                        self.porta = a?.port?.rawValue ?? richiesta
                    case .failed(let e), .waiting(let e):
                        let occupata = if case .posix(.EADDRINUSE) = e { true } else { false }
                        self.spegni()
                        self.errore = occupata ? T("La porta {0} è già usata da un altro programma.", richiesta) : T("Il server non parte: {0}", e.localizedDescription)
                    default: return
                    }
                    self.suCambio?()
                }
            }
            porta = richiesta
            ascolto = a
            try? salva()
            a.start(queue: .main)
        } catch {
            errore = T("Il server non parte: {0}", error.localizedDescription)
        }
        battito = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.batti() } }
        restaSveglio()
        suCambio?()
    }

    func spegni() {
        ascolto?.cancel()
        ascolto = nil
        battito?.invalidate()
        battito = nil
        connessioni.values.forEach { $0.chiudi() }
        connessioni = [:]
        tablet = [:]
        restaSveglio()
        suCambio?()
    }

    /// Cambia il codice e scollega tutti i dispositivi entrati finora.
    func codiceDaCapo() throws {
        memoria = Memoria(codice: Self.codiceNuovo(), sessioni: [])
        try salva()
        tablet.values.forEach { $0.manda("scollegato", NSNull()) }
        for c in connessioni.values { c.chiudiDopoAverScritto() }
        tablet = [:]
        suCambio?()
    }

    private func salva() throws {
        try JSONEncoder().encode(memoria).write(to: archivio, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: archivio.path)
    }

    /// Senza 0, O, 1, I e L, che si confondono.
    private static func codiceNuovo() -> String { String((0..<8).map { _ in "ABCDEFGHJKMNPQRSTUVWXYZ23456789".randomElement()! }) }

    /// Con un tablet collegato il Mac non va in stop da solo.
    private func restaSveglio() {
        let serve = attivo ? !collegati.isEmpty : nil
        guard attivita?.sveglio != serve else { return }
        if let attivita { ProcessInfo.processInfo.endActivity(attivita.token) }
        attivita = serve.map { ($0, ProcessInfo.processInfo.beginActivity(options: $0 ? .userInitiated : .userInitiatedAllowingIdleSystemSleep, reason: T("Leggio è aperto su un tablet"))) }
    }

    private func batti() {
        for t in tablet.values { t.linea?.scrivi(Data(": \n\n".utf8)) }
        tablet = tablet.filter { $0.value.linea != nil || $0.value.visto.timeIntervalSinceNow > -900 }
    }

    // MARK: Che cosa mostrare nell'app

    func stato() -> [String: Any] {
        let codice = "\(memoria.codice.prefix(4))-\(memoria.codice.suffix(4))"
        return ["attivo": attivo, "errore": errore as Any? ?? NSNull(), "codice": codice, "collegati": collegati.count,
                "indirizzi": attivo ? Self.indirizzi().map { i -> [String: Any] in
                    let url = "http://\(i.host):\(porta)"
                    // Il codice sta dopo #: il browser non lo manda in rete insieme all'indirizzo.
                    return ["nome": i.nome, "url": url, "qr": Self.qr("\(url)/#codice=\(memoria.codice)")]
                } : []]
    }

    static func indirizzi() -> [(nome: String, host: String)] {
        var casa: [String] = [], tailscale: [String] = []
        var lista: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&lista) == 0 else { return [] }
        defer { freeifaddrs(lista) }
        for i in sequence(first: lista!, next: { $0.pointee.ifa_next }) {
            guard let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), Int32(i.pointee.ifa_flags) & IFF_UP != 0 else { continue }
            var nome = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(a, socklen_t(a.pointee.sa_len), &nome, socklen_t(nome.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let ip = String(cString: nome)
            guard let v4 = IPv4Address(ip), diCasa(.ipv4(v4)), !ip.hasPrefix("127."), !ip.hasPrefix("169.254.") else { continue }
            if v4.rawValue[0] == 100 { tailscale.append(ip) } else if String(cString: i.pointee.ifa_name).hasPrefix("en") { casa.append(ip) }
        }
        return casa.map { (T("Stessa rete"), $0) } + tailscale.map { ("Tailscale", $0) }
    }

    private static var qrFatti: [String: String] = [:]
    private static func qr(_ testo: String) -> String {
        if let gia = qrFatti[testo] { return gia }
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(testo.utf8)
        f.correctionLevel = "M"
        guard let i = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)), let c = CIContext().createCGImage(i, from: i.extent),
              let png = NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:]) else { return "" }
        qrFatti[testo] = "data:image/png;base64,\(png.base64EncodedString())"
        return qrFatti[testo]!
    }

    // MARK: Richieste

    /// Reti private, Tailscale e il Mac stesso. Un indirizzo pubblico non viene nemmeno ascoltato.
    static func diCasa(_ h: NWEndpoint.Host) -> Bool {
        switch h {
        case .ipv4(let a):
            let b = [UInt8](a.rawValue)
            return b[0] == 10 || b[0] == 127 || (b[0] == 172 && 16...31 ~= b[1]) || (b[0] == 192 && b[1] == 168)
                || (b[0] == 169 && b[1] == 254) || (b[0] == 100 && 64...127 ~= b[1])
        case .ipv6(let a):
            if let v4 = a.asIPv4 { return diCasa(.ipv4(v4)) }
            let b = [UInt8](a.rawValue)
            return a == .loopback || b[0] & 0xFE == 0xFC || (b[0] == 0xFE && b[1] & 0xC0 == 0x80)
        default: return false
        }
    }

    /// L'indirizzo scritto nel browser: un IP, il nome del Mac o quello di Tailscale. Un dominio qualsiasi che punta qui viene rifiutato.
    static func hostValido(_ host: String) -> Bool {
        let nome = (host.hasPrefix("[") ? String(host.dropFirst().prefix { $0 != "]" }) : String(host.prefix { $0 != ":" })).lowercased()
        if nome.isEmpty { return false }
        return IPv4Address(nome) != nil || IPv6Address(nome) != nil || !nome.contains(".") || nome.hasSuffix(".local") || nome.hasSuffix(".ts.net")
    }

    private func accogli(_ c: NWConnection) {
        guard connessioni.count < 80, case .hostPort(let host, _) = c.endpoint, Self.diCasa(host) else { return c.cancel() }
        let nuova = Connessione(c)
        connessioni[ObjectIdentifier(nuova)] = nuova
        nuova.suFine = { [weak self, weak nuova] in
            guard let self, let nuova else { return }
            self.connessioni[ObjectIdentifier(nuova)] = nil
            if let t = self.tablet.values.first(where: { $0.linea === nuova }) {
                t.linea = nil
                t.visto = Date()
                self.restaSveglio()
                self.suCambio?()
            }
        }
        nuova.entrato = { [weak self] in self?.entrato($0) ?? false }
        nuova.suRichiesta = { [weak self, weak nuova] r in if let self, let nuova { self.rispondi(a: r, su: nuova) } }
        nuova.avvia()
    }

    private static func impronta(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }

    private func entrato(_ r: Richiesta) -> Bool {
        guard let c = r.cookie["leggio"], c.count == 64 else { return false }
        return memoria.sessioni.contains(Self.impronta(c))
    }

    private func rispondi(a r: Richiesta, su c: Connessione) {
        guard let host = r.testate["host"], Self.hostValido(host) else { return c.rispondi(421, testo: "Indirizzo non riconosciuto") }
        switch r.metodo {
        case "GET", "HEAD":
            if r.percorso == "/eventi" { return apriEventi(r, su: c) }
            manda(r, su: c)
        case "POST":
            // Solo la pagina di Leggio può mandare comandi, non un altro sito aperto nello stesso browser.
            guard r.testate["origin"] == "http://\(host)", r.testate["content-type"]?.hasPrefix("application/json") == true,
                  let corpo = try? JSONSerialization.jsonObject(with: r.corpo) as? [String: Any] else { return c.rispondi(403, testo: "Richiesta rifiutata") }
            if r.percorso == "/accedi" { return accedi(corpo, su: c) }
            guard r.percorso == "/ponte" else { return c.rispondi(404, testo: "Non trovato") }
            guard entrato(r) else { return c.rispondi(401, json: ["errore": "Serve il codice"]) }
            guard let azione = corpo["azione"] as? String, Self.permesse.contains(azione), let id = corpo["cliente"] as? String, !id.isEmpty, id.count <= 64 else {
                return c.rispondi(403, json: ["errore": T("Questo si può fare solo dal Mac.")])
            }
            esegui(azione, corpo, cliente(id)) { [weak c] valore, errore in
                if let errore { c?.rispondi(400, json: ["errore": errore]) } else { c?.rispondi(200, json: ["valore": valore ?? NSNull()]) }
            }
        default:
            c.rispondi(405, testo: "Metodo non ammesso")
        }
    }

    private func cliente(_ id: String) -> Tablet {
        if let t = tablet[id] { t.visto = Date(); return t }
        let t = Tablet()
        tablet[id] = t
        return t
    }

    private func accedi(_ corpo: [String: Any], su c: Connessione) {
        let attesa = bloccatoFino.timeIntervalSinceNow
        guard attesa <= 0 else { return c.rispondi(429, json: ["errore": T("Troppi tentativi. Riprova fra {0} secondi.", Int(attesa.rounded(.up)))]) }
        let dato = (corpo["codice"] as? String ?? "").uppercased().filter { $0.isLetter || $0.isNumber }
        guard Self.impronta(dato) == Self.impronta(memoria.codice) else {
            sbagli += 1
            if sbagli >= 5 { bloccatoFino = Date().addingTimeInterval(min(3600, 30 * pow(2, Double(sbagli - 5)))) }
            return c.rispondi(403, json: ["errore": T("Il codice non è giusto. Lo trovi su Leggio, nel Mac.")])
        }
        sbagli = 0
        let segreto = SymmetricKey(size: .bits256).withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
        memoria.sessioni = Array((memoria.sessioni + [Self.impronta(segreto)]).suffix(20))
        do { try salva() } catch { return c.rispondi(500, json: ["errore": T("Il Mac non riesce a salvare l’accesso: {0}", error.localizedDescription)]) }
        c.rispondi(200, json: ["valore": true], testate: ["Set-Cookie": "leggio=\(segreto); Path=/; HttpOnly; SameSite=Strict; Max-Age=15552000"])
    }

    /// Gli eventi dal Mac al tablet (Server-Sent Events): la connessione resta aperta.
    private func apriEventi(_ r: Richiesta, su c: Connessione) {
        guard entrato(r) else { return c.rispondi(401, testo: "Serve il codice") }
        guard let id = r.domande["cliente"], !id.isEmpty, id.count <= 64 else { return c.rispondi(400, testo: "Manca il dispositivo") }
        let t = cliente(id), chiesto = Int(r.testate["last-event-id"] ?? "") ?? Int(r.domande["da"] ?? "") ?? 0
        // Se è stato via così a lungo da essere dimenticato, il conto è ripartito da zero.
        let da = chiesto > t.ultimo ? 0 : chiesto
        let vecchia = t.linea
        t.linea = nil
        vecchia?.chiudi()
        c.apriFlusso()
        let benvenuto = "retry: 1500\ndata: {\"evento\":\"benvenuto\",\"dati\":\"\(istanza)\"}\n\n"
        c.scrivi(t.recenti.reduce(Data(benvenuto.utf8)) { $1.n > da ? $0 + $1.riga : $0 })
        t.linea = c
        restaSveglio()
        suCambio?()
    }

    /// L'interfaccia, uguale per tutti, e i file delle pagine, solo per chi è entrato.
    private func manda(_ r: Richiesta, su c: Connessione) {
        let privato = r.percorso.hasPrefix("/pagine/")
        if privato && !entrato(r) { return c.rispondi(401, testo: "Serve il codice") }
        guard let f = file(r.percorso), let info = try? FileManager.default.attributesOfItem(atPath: f.path), info[.type] as? FileAttributeType == .typeRegular,
              let del = info[.modificationDate] as? Date, let peso = info[.size] as? Int else { return c.rispondi(404, testo: "Non trovato") }
        let tipo = Servitore.tipo(f)
        var testate = ["ETag": "\"\(Int(del.timeIntervalSince1970 * 1000))-\(peso)\"", "Cache-Control": privato ? "private, no-cache" : "no-cache"]
        if privato && tipo != "application/pdf" {
            // Un allegato non deve poter eseguire codice con i permessi di Leggio.
            testate["Content-Security-Policy"] = "sandbox; default-src 'none'; style-src 'unsafe-inline'; img-src data:"
            if !tipo.hasPrefix("image/") { testate["Content-Disposition"] = "attachment" }
        }
        if r.testate["if-none-match"] == testate["ETag"] { return c.rispondi(304, tipo: tipo, corpo: Data(), testate: testate) }
        guard let dati = try? Data(contentsOf: f) else { return c.rispondi(404, testo: "Non trovato") }
        c.rispondi(200, tipo: tipo, corpo: dati, testate: testate, soloTestate: r.metodo == "HEAD")
    }
}

struct Richiesta {
    var metodo: String
    var percorso: String
    var domande: [String: String]
    var testate: [String: String]
    var corpo = Data()

    var cookie: [String: String] {
        Dictionary((testate["cookie"] ?? "").split(separator: ";").compactMap { c in
            let p = c.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            return p.count == 2 ? (p[0], p[1]) : nil
        }, uniquingKeysWith: { a, _ in a })
    }

    init?(testa: Data) {
        guard let testo = String(data: testa, encoding: .utf8) else { return nil }
        let righe = testo.components(separatedBy: "\r\n"), prima = righe[0].split(separator: " ")
        guard prima.count == 3, prima[2].hasPrefix("HTTP/1."), prima[1].hasPrefix("/"), let u = URLComponents(string: "http://x\(prima[1])") else { return nil }
        metodo = String(prima[0])
        percorso = u.path
        domande = Dictionary((u.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        testate = [:]
        for r in righe.dropFirst() {
            guard let due = r.firstIndex(of: ":") else { return nil }
            testate[r[..<due].lowercased()] = r[r.index(after: due)...].trimmingCharacters(in: .whitespaces)
        }
    }
}

/// Una connessione HTTP/1.1: legge le richieste una alla volta e scrive le risposte.
@MainActor
final class Connessione {
    private static let massimoTesta = 16_384, massimoCorpo = 24_000_000, massimoEstraneo = 4_096
    private let c: NWConnection
    private var letti = Data()
    private var occupata = false
    private var flusso = false
    private var chiusa = false
    private var ultimaRisposta = false
    private var scadenza: DispatchWorkItem?
    var suRichiesta: ((Richiesta) -> Void)?
    var suFine: (() -> Void)?
    var entrato: ((Richiesta) -> Bool)?

    init(_ c: NWConnection) { self.c = c }

    func avvia() {
        c.stateUpdateHandler = { [weak self] s in
            MainActor.assumeIsolated {
                switch s {
                case .failed, .cancelled: self?.chiudi()
                default: break
                }
            }
        }
        c.start(queue: .main)
        aspetta(20)
        leggi()
    }

    func chiudi() {
        guard !chiusa else { return }
        chiusa = true
        scadenza?.cancel()
        c.cancel()
        suFine?()
    }

    func chiudiDopoAverScritto() {
        c.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] _ in MainActor.assumeIsolated { self?.chiudi() } })
    }

    private func aspetta(_ secondi: Double) {
        scadenza?.cancel()
        let s = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.chiudi() } }
        scadenza = s
        DispatchQueue.main.asyncAfter(deadline: .now() + secondi, execute: s)
    }

    private func leggi() {
        c.receive(minimumIncompleteLength: 1, maximumLength: 262_144) { [weak self] dati, _, finito, errore in
            MainActor.assumeIsolated {
                guard let self, !self.chiusa else { return }
                if let dati, !self.flusso { self.letti.append(dati) }
                if self.letti.count > Self.massimoCorpo + Self.massimoTesta { return self.chiudi() }
                self.prossima()
                if finito || errore != nil { self.chiudi() } else { self.leggi() }
            }
        }
    }

    private func prossima() {
        guard !occupata, !flusso, !chiusa, !letti.isEmpty else { return }
        guard let fine = letti.range(of: Data("\r\n\r\n".utf8)) else {
            if letti.count > Self.massimoTesta { rifiuta(431) }
            return
        }
        guard fine.lowerBound - letti.startIndex <= Self.massimoTesta, var r = Richiesta(testa: letti[..<fine.lowerBound]) else { return rifiuta(400) }
        guard r.testate["transfer-encoding"] == nil, let quanto = Int(r.testate["content-length"] ?? "0"), quanto >= 0 else { return rifiuta(411) }
        // Chi non ha dato il codice può mandare solo il codice.
        guard quanto <= (entrato?(r) == true ? Self.massimoCorpo : Self.massimoEstraneo) else { return rifiuta(413) }
        guard letti.endIndex - fine.upperBound >= quanto else { return aspetta(30) }
        r.corpo = Data(letti[fine.upperBound..<fine.upperBound + quanto])
        letti = Data(letti[(fine.upperBound + quanto)...])
        ultimaRisposta = r.testate["connection"]?.lowercased() == "close"
        occupata = true
        scadenza?.cancel()
        suRichiesta?(r)
    }

    private func rifiuta(_ stato: Int) {
        occupata = true
        ultimaRisposta = true
        rispondi(stato, testo: "Richiesta non valida")
    }

    private static let nomi = [200: "OK", 304: "Not Modified", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed",
                               411: "Length Required", 413: "Content Too Large", 421: "Misdirected Request", 429: "Too Many Requests", 431: "Request Header Fields Too Large", 500: "Internal Server Error"]

    func rispondi(_ stato: Int, testo: String) { rispondi(stato, tipo: "text/plain; charset=utf-8", corpo: Data(testo.utf8)) }

    func rispondi(_ stato: Int, json: [String: Any], testate: [String: String] = [:]) {
        let corpo = (try? JSONSerialization.data(withJSONObject: json)) ?? Data("{}".utf8)
        rispondi(stato, tipo: "application/json; charset=utf-8", corpo: corpo, testate: ["Cache-Control": "no-store"].merging(testate) { $1 })
    }

    func rispondi(_ stato: Int, tipo: String, corpo: Data, testate: [String: String] = [:], soloTestate: Bool = false) {
        guard !chiusa else { return }
        var t = ["Content-Type": tipo, "Content-Length": "\(corpo.count)", "X-Content-Type-Options": "nosniff", "Referrer-Policy": "no-referrer",
                 "X-Frame-Options": "DENY", "Cross-Origin-Resource-Policy": "same-origin", "Connection": ultimaRisposta ? "close" : "keep-alive"]
        if stato == 304 { t["Content-Length"] = nil }
        t.merge(testate) { $1 }
        let testa = "HTTP/1.1 \(stato) \(Self.nomi[stato] ?? "")\r\n" + t.map { "\($0): \($1)\r\n" }.joined() + "\r\n"
        c.send(content: Data(testa.utf8) + (soloTestate ? Data() : corpo), completion: .contentProcessed { [weak self] errore in
            MainActor.assumeIsolated {
                guard let self else { return }
                if errore != nil || self.ultimaRisposta { return self.chiudi() }
                self.occupata = false
                self.aspetta(75)
                self.prossima()
            }
        })
    }

    func apriFlusso() {
        flusso = true
        scadenza?.cancel()
        scrivi(Data("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: keep-alive\r\n\r\n".utf8))
    }

    func scrivi(_ dati: Data) {
        guard !chiusa else { return }
        c.send(content: dati, completion: .contentProcessed { [weak self] e in if e != nil { MainActor.assumeIsolated { self?.chiudi() } } })
    }
}
