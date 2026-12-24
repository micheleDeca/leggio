import AppKit
import UniformTypeIdentifiers
import WebKit

/// Scrive fuori da Leggio quello che l'interfaccia ha preparato: un file solo, uno zip (anche Word lo è) o un PDF.
@MainActor
final class Esporta: NSObject, WKNavigationDelegate {
    private let fm = FileManager.default
    private var stampe: [ObjectIdentifier: (vista: WKWebView, poi: (Result<Void, Error>) -> Void, dove: URL?, su: NSWindow)] = [:]

    /// Chiede dove salvare. LEGGIO_SALVA serve alle prove: una cartella, senza finestre.
    func dove(_ nome: String, _ est: String, su finestra: NSWindow?) async -> URL? {
        let file = Libreria.nomeFile(nome.trimmingCharacters(in: .whitespaces)) + "." + est
        if let prova = ProcessInfo.processInfo.environment["LEGGIO_SALVA"] { return URL(fileURLWithPath: prova).appendingPathComponent(file) }
        guard let finestra else { return nil }
        let p = NSSavePanel()
        p.nameFieldStringValue = file
        p.allowedContentTypes = [UTType(filenameExtension: est) ?? .data]
        p.canCreateDirectories = true
        return await p.beginSheetModal(for: finestra) == .OK ? p.url : nil
    }

    /// `pezzi`: [{nome, testo}], [{nome, dati}] in base64, oppure [{nome, da}], dove `da` è un file della libreria.
    func scrivi(_ pezzi: [[String: Any]], comprimi: Bool, in dove: URL, trova: (String) -> URL?) throws {
        if !comprimi, let testo = pezzi.first?["testo"] as? String { return try Data(testo.utf8).write(to: dove, options: .atomic) }
        try inCartella { c in
            for p in pezzi {
                let u = c.appendingPathComponent(p["nome"] as? String ?? "").standardizedFileURL
                guard u.path.hasPrefix(c.standardizedFileURL.path + "/") else { continue }
                try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
                if let t = p["testo"] as? String { try Data(t.utf8).write(to: u) }
                else if let d = (p["dati"] as? String).flatMap({ Data(base64Encoded: $0) }) { try d.write(to: u) }
                else if let da = (p["da"] as? String).flatMap(trova), !fm.fileExists(atPath: u.path) { try? fm.copyItem(at: da, to: u) }
            }
            try comprimi_(c, in: dove)
        }
    }

    /// Una copia di Leggio, da reimportare qui o su un altro Mac.
    func copia(_ libreria: Libreria, _ id: [String], soloNote: Bool, in dove: URL) throws {
        try inCartella { c in
            try libreria.esportaCopia(id, soloNote: soloNote, in: c)
            try comprimi_(c, in: dove)
        }
    }

    private func inCartella(_ fai: (URL) throws -> Void) throws {
        let c = fm.temporaryDirectory.appendingPathComponent("leggio-esporta-\(UUID().uuidString)")
        try fm.createDirectory(at: c, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: c) }
        try fai(c)
    }

    private func comprimi_(_ cartella: URL, in dove: URL) throws {
        let pronto = fm.temporaryDirectory.appendingPathComponent("leggio-\(UUID().uuidString).zip")
        defer { try? fm.removeItem(at: pronto) }
        // Word non vuole le voci delle cartelle, che ditto invece mette: per questo c'è zip.
        let dentro = try fm.contentsOfDirectory(atPath: cartella.path).sorted().map { "./\($0)" }
        try Convertitore.esegui("/usr/bin/zip", ["-XrDq", pronto.path] + dentro, da: cartella)
        try nomiUnicode(pronto)
        if fm.fileExists(atPath: dove.path) { _ = try fm.replaceItemAt(dove, withItemAt: pronto) } else { try fm.moveItem(at: pronto, to: dove) }
    }

    /// zip scrive i nomi in UTF-8 ma non lo dichiara, e fuori dal Mac accenti ed emoji si rovinerebbero: si accende il segno che lo dice.
    private func nomiUnicode(_ zip: URL) throws {
        let f = try FileHandle(forUpdating: zip)
        defer { try? f.close() }
        func leggi(_ dove: UInt64, _ quanti: Int) throws -> [UInt8] { try f.seek(toOffset: dove); return [UInt8](try f.read(upToCount: quanti) ?? Data()) }
        func numero(_ b: ArraySlice<UInt8>) -> Int { b.reversed().reduce(0) { $0 << 8 | Int($1) } }
        let lungo = try f.seekToEnd(), coda = try leggi(lungo - min(lungo, 22), 22)
        guard coda.count == 22, coda.starts(with: [0x50, 0x4b, 5, 6]) else { return }
        let inizio = UInt64(numero(coda[16..<20])), indice = try leggi(inizio, numero(coda[12..<16]))
        var i = 0
        while i + 46 <= indice.count, indice[i..<i + 4].elementsEqual([0x50, 0x4b, 1, 2]) {
            let file = UInt64(numero(indice[i + 42..<i + 46]))
            for (dove, vecchio) in [(inizio + UInt64(i) + 9, indice[i + 9]), (file + 7, try leggi(file + 7, 1).first ?? 0)] {
                try f.seek(toOffset: dove)
                try f.write(contentsOf: Data([vecchio | 8]))
            }
            i += 46 + numero(indice[i + 28..<i + 30]) + numero(indice[i + 30..<i + 32]) + numero(indice[i + 32..<i + 34])
        }
    }

    /// Impagina l'HTML su fogli A4: in un PDF, oppure aprendo la finestra di stampa.
    func stampa(_ html: String, in dove: URL?, su finestra: NSWindow) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            let conf = WKWebViewConfiguration()
            conf.defaultWebpagePreferences.allowsContentJavaScript = false
            conf.websiteDataStore = .nonPersistent()
            let v = WKWebView(frame: NSRect(x: 0, y: 0, width: 794, height: 1123), configuration: conf)
            v.navigationDelegate = self
            stampe[ObjectIdentifier(v)] = (v, { c.resume(with: $0) }, dove, finestra)
            v.loadHTMLString(html, baseURL: nil)
        }
    }

    func webView(_ v: WKWebView, didFinish n: WKNavigation!) {
        // Prima di stampare i caratteri delle formule e le figure devono essere pronti.
        v.callAsyncJavaScript("await document.fonts.ready; await Promise.all([...document.images].map(i => i.decode().catch(() => {})))", arguments: [:], in: nil, in: .defaultClient) { [weak self] _ in
            guard let self, let s = stampe[ObjectIdentifier(v)] else { return }
            let info = NSPrintInfo()
            info.paperSize = NSSize(width: 595.28, height: 841.89)
            (info.topMargin, info.bottomMargin, info.leftMargin, info.rightMargin) = (48, 48, 48, 48)
            info.horizontalPagination = .fit
            info.isVerticallyCentered = false
            if let dove = s.dove {
                info.jobDisposition = .save
                info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = dove
            }
            let o = v.printOperation(with: info)
            o.showsPrintPanel = s.dove == nil
            o.showsProgressPanel = s.dove == nil
            o.view?.frame = NSRect(origin: .zero, size: info.paperSize)
            o.runModal(for: s.su, delegate: self, didRun: #selector(stampato(_:riuscita:contesto:)), contextInfo: Unmanaged.passUnretained(v).toOpaque())
        }
    }

    func webView(_ v: WKWebView, didFail n: WKNavigation!, withError e: Error) { stampe.removeValue(forKey: ObjectIdentifier(v))?.poi(.failure(e)) }

    @objc nonisolated private func stampato(_ o: NSPrintOperation, riuscita: Bool, contesto: UnsafeMutableRawPointer) {
        let chi = ObjectIdentifier(Unmanaged<WKWebView>.fromOpaque(contesto).takeUnretainedValue())
        DispatchQueue.main.async { [self] in
            guard let s = stampe.removeValue(forKey: chi) else { return }
            // Chiudere la finestra di stampa senza stampare non è un errore.
            s.poi(riuscita || s.dove == nil ? .success(()) : .failure(ErroreLeggio(T("Il PDF non è riuscito. Riprova."))))
        }
    }
}
