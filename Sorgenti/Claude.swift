import Foundation

/// Parla con il programma `claude` già installato sul Mac (Claude Code), con l'accesso di chi usa Leggio: l'abbonamento, la
/// Console o una chiave API. Leggio non vede l'accesso: lo fa Claude Code, nel Terminale. Può solo chiedergli di uscire.
/// Claude riceve solo il testo mandato da Leggio: niente strumenti, file o impostazioni personali.
final class Claude {
    enum Evento {
        case testo(String)
        case fine
        case errore(String)
    }

    static let modelli = ["opus", "sonnet", "haiku"]

    private var aperti: [String: Process] = [:]
    private let blocco = NSLock()
    private let cartella: URL

    init(cartella: URL) {
        self.cartella = cartella
        signal(SIGPIPE, SIG_IGN)
    }

    static func trova() -> URL? {
        let casa = FileManager.default.homeDirectoryForCurrentUser.path
        // LEGGIO_CLAUDE serve alle prove: c'è solo quello, e il Claude vero non si tocca.
        let posti = ProcessInfo.processInfo.environment["LEGGIO_CLAUDE"].map { [$0] }
            ?? ["\(casa)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "\(casa)/.claude/local/claude"]
        return posti.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    /// Quello che serve a Claude Code per partire, e i modi di accedere che chi usa il Mac può avere impostato.
    private static func ambiente(conChiave: Bool = true) -> [String: String] {
        let mio = ProcessInfo.processInfo.environment, casa = FileManager.default.homeDirectoryForCurrentUser.path
        var a = mio.filter { k, _ in k.hasPrefix("ANTHROPIC_") || k.hasPrefix("CLAUDE_CODE_USE_") || ["CLAUDE_CODE_OAUTH_TOKEN", "CLAUDE_CONFIG_DIR", "HTTPS_PROXY", "HTTP_PROXY", "NO_PROXY", "AWS_PROFILE", "AWS_REGION", "CLOUD_ML_REGION"].contains(k) }
        a.merge(["HOME": casa, "USER": NSUserName(), "LANG": "en_US.UTF-8", "TMPDIR": mio["TMPDIR"] ?? "/tmp",
                 "PATH": "\(casa)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"]) { _, n in n }
        if conChiave, let chiave = Portachiavi.leggi() { a["ANTHROPIC_API_KEY"] = chiave }
        return a
    }

    // MARK: Accesso

    /// {installato, dentro, metodo, piano}. Niente di quello che dice chi è la persona esce da qui.
    static func stato() async -> [String: Any] {
        guard let programma = trova() else { return ["installato": false, "dentro": false, "chiave": Portachiavi.piena] }
        if Portachiavi.piena { return ["installato": true, "dentro": true, "metodo": "chiave", "chiave": true] }
        return await withCheckedContinuation { c in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process(), uscita = Pipe()
                p.executableURL = programma
                p.arguments = ["auth", "status"]
                p.environment = ambiente(conChiave: false)
                p.standardOutput = uscita
                p.standardError = FileHandle.nullDevice
                p.standardInput = FileHandle.nullDevice
                guard (try? p.run()) != nil else { return c.resume(returning: ["installato": true, "dentro": false, "chiave": false]) }
                DispatchQueue.global().asyncAfter(deadline: .now() + 20) { if p.isRunning { p.terminate() } }
                let dati = uscita.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                let o = (try? JSONSerialization.jsonObject(with: dati) as? [String: Any]) ?? [:]
                // Le versioni vecchie non hanno questo comando: se il programma c'è si prova lo stesso.
                let dentro = o["loggedIn"] as? Bool ?? (p.terminationStatus == 0 || o.isEmpty)
                c.resume(returning: ["installato": true, "dentro": dentro, "metodo": metodo(o), "piano": o["subscriptionType"] as? String ?? "", "chiave": false])
            }
        }
    }

    /// Abbonamento o a consumo: chi ha un abbonamento ed entra con la Console paga a parte, e deve potersene accorgere.
    private static func metodo(_ o: [String: Any]) -> String {
        switch o["authMethod"] as? String {
        case "claude.ai", "oauth_token": return "abbonamento"
        case "third_party": return "altrove"
        case nil, "none": return "altro"
        // La Console, le chiavi, e i modi che ancora non si conoscono: se c'è un piano lo si vede da lì.
        default: return (o["subscriptionType"] as? String ?? "").isEmpty ? "consumo" : "abbonamento"
        }
    }

    /// Esce dall'account in Claude Code. Vale per tutto il Mac: l'accesso è uno solo, anche per il Terminale.
    static func esci() async throws {
        guard let programma = trova() else { return }
        let riuscito = await withCheckedContinuation { c in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = programma
                p.arguments = ["auth", "logout"]
                p.environment = ambiente(conChiave: false)
                p.standardOutput = FileHandle.nullDevice
                p.standardError = FileHandle.nullDevice
                p.standardInput = FileHandle.nullDevice
                guard (try? p.run()) != nil else { return c.resume(returning: false) }
                DispatchQueue.global().asyncAfter(deadline: .now() + 20) { if p.isRunning { p.terminate() } }
                p.waitUntilExit()
                c.resume(returning: p.terminationStatus == 0)
            }
        }
        guard riuscito else { throw ErroreLeggio(T("Claude Code non è riuscito a uscire. Apri il Terminale e scrivi: claude auth logout")) }
    }

    /// I comandi ufficiali, da eseguire nel Terminale davanti a chi usa il Mac. Leggio non vede password né codici.
    static func comando(_ cosa: String) -> String? {
        let programma = trova().map { "'\($0.path)'" } ?? "claude"
        return ["installa": "curl -fsSL https://claude.ai/install.sh | bash", "accedi": "\(programma) auth login --claudeai", "accediConsole": "\(programma) auth login --console"][cosa]
    }

    static func copione(_ cosa: String) throws -> URL {
        guard let comando = comando(cosa) else { throw ErroreLeggio(T("Azione sconosciuta: {0}", cosa)) }
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("leggio-\(cosa).command")
        // Dopo l'installazione si passa subito all'accesso.
        let poi = cosa == "installa" ? "\n[ -x \"$HOME/.local/bin/claude\" ] && \"$HOME/.local/bin/claude\" auth login --claudeai" : ""
        try "#!/bin/bash\nclear\necho '$ \(comando.replacingOccurrences(of: "'", with: ""))'\n\(comando)\(poi)\necho\necho '\(T("Fatto: puoi chiudere questa finestra e tornare su Leggio.").replacingOccurrences(of: "'", with: "’"))'\n"
            .write(to: f, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: f.path)
        return f
    }

    /// Le chiavi API di Anthropic hanno tutte la stessa forma: un errore di copia si vede subito.
    static func chiaveValida(_ c: String) -> Bool { c.range(of: "^sk-ant-[A-Za-z0-9_-]{20,}$", options: .regularExpression) != nil }

    // MARK: Domande

    /// `contenuto` è un messaggio nel formato di Claude: blocchi di testo e immagini.
    /// `evento` arriva da un thread qualsiasi; dopo `.fine` o `.errore` non ne arrivano altri.
    func chiedi(id: String, sistema: String, contenuto: [[String: Any]], modello: String, impegno: String,
                evento: @escaping (Evento) -> Void) {
        guard let programma = Self.trova() else {
            evento(.errore(T("Claude Code non è installato su questo Mac. Apri le Impostazioni di Leggio, sezione Claude.")))
            return
        }
        let messaggio: [String: Any] = ["type": "user", "message": ["role": "user", "content": contenuto]]
        guard var riga = try? JSONSerialization.data(withJSONObject: messaggio) else {
            evento(.errore(T("Non riesco a preparare la domanda.")))
            return
        }
        riga.append(0x0A)

        let p = Process()
        p.executableURL = programma
        p.arguments = ["-p", "--model", Self.modelli.contains(modello) ? modello : "opus", "--effort", impegno,
                       "--system-prompt", sistema, "--tools", "", "--strict-mcp-config", "--disable-slash-commands",
                       "--setting-sources", "", "--no-session-persistence", "--input-format", "stream-json",
                       "--output-format", "stream-json", "--include-partial-messages", "--verbose"]
        p.environment = Self.ambiente()
        try? FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        p.currentDirectoryURL = cartella
        let entrata = Pipe(), uscita = Pipe(), errori = Pipe()
        p.standardInput = entrata
        p.standardOutput = uscita
        p.standardError = errori

        do { try p.run() } catch {
            evento(.errore(T("Claude non parte: {0}", error.localizedDescription)))
            return
        }
        blocco.withLock { aperti[id] = p }

        DispatchQueue.global().async {
            try? entrata.fileHandleForWriting.write(contentsOf: riga)
            try? entrata.fileHandleForWriting.close()
        }
        var testoErrori = Data()
        let lettoErrori = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            testoErrori = errori.fileHandleForReading.readDataToEndOfFile()
            lettoErrori.signal()
        }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            var resto = Data()
            var esito: Evento?
            var arrivato = false
            while case let dati = uscita.fileHandleForReading.availableData, !dati.isEmpty {
                resto.append(dati)
                while let acapo = resto.firstIndex(of: 0x0A) {
                    let r = resto[resto.startIndex..<acapo]
                    resto = Data(resto[resto.index(after: acapo)...])
                    switch Self.leggi(Data(r)) {
                    case .testo(let t): arrivato = true; evento(.testo(t))
                    case let altro?: esito = altro
                    case nil: break
                    }
                }
            }
            p.waitUntilExit()
            lettoErrori.wait()
            let fermato = blocco.withLock { aperti.removeValue(forKey: id) == nil }
            if fermato { evento(.fine); return }
            if case .errore(let m)? = esito { evento(.errore(Self.spiega(m))); return }
            if p.terminationStatus == 0 && (esito != nil || arrivato) { evento(.fine); return }
            evento(.errore(Self.spiega(String(decoding: testoErrori, as: UTF8.self))))
        }
    }

    func ferma(_ id: String) {
        blocco.withLock { aperti.removeValue(forKey: id) }?.terminate()
    }

    func fermaTutto() {
        let tutti = blocco.withLock { () -> [Process] in defer { aperti = [:] }; return Array(aperti.values) }
        tutti.forEach { $0.terminate() }
    }

    private static func leggi(_ riga: Data) -> Evento? {
        guard let o = try? JSONSerialization.jsonObject(with: riga) as? [String: Any] else { return nil }
        switch o["type"] as? String {
        case "stream_event":
            guard let e = o["event"] as? [String: Any], let d = e["delta"] as? [String: Any],
                  d["type"] as? String == "text_delta", let t = d["text"] as? String else { return nil }
            return .testo(t)
        case "result":
            if o["is_error"] as? Bool == true { return .errore(o["result"] as? String ?? "") }
            return .fine
        default:
            return nil
        }
    }

    /// Traduce gli errori più comuni in qualcosa su cui si può agire.
    private static func spiega(_ m: String) -> String {
        let basso = m.lowercased()
        if basso.contains("/login") || basso.contains("authenticat") || basso.contains("401") || basso.contains("api key") {
            return T("Claude non ha più l’accesso. Apri le Impostazioni di Leggio, sezione Claude, e collegalo di nuovo.")
        }
        if basso.contains("credit") { return T("Il credito della tua chiave API è finito. Puoi ricaricarlo nella Console di Anthropic.") }
        if basso.contains("limit") { return T("Hai raggiunto il limite di utilizzo del tuo piano Claude. Riprova più tardi. ({0})", m.prefix(160)) }
        if basso.contains("connect") || basso.contains("network") || basso.contains("enotfound") {
            return T("Claude non è raggiungibile: controlla la connessione a Internet.")
        }
        let breve = m.trimmingCharacters(in: .whitespacesAndNewlines).prefix(240)
        return breve.isEmpty ? T("Claude si è interrotto senza dire perché. Riprova.") : T("Claude ha risposto con un errore: {0}", breve)
    }
}
