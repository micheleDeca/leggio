import Foundation

/// I testi dell'app sono in italiano nel codice; le altre lingue stanno in Interfaccia/lingue/<codice>.json, uguali per Mac e interfaccia.
enum Lingua {
    private static let blocco = NSLock()
    private static var voci: [String: String] = [:]
    private(set) static var codice = "it"
    static var cartella: URL?

    /// Codice e nome delle lingue presenti: per aggiungerne una basta un file.
    static func disponibili() -> [[String: String]] {
        guard let cartella, let file = try? FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: nil) else { return [] }
        return file.filter { $0.pathExtension == "json" }.compactMap { f in
            leggi(f)["@nome"].map { ["codice": f.deletingPathExtension().lastPathComponent, "nome": $0] }
        }.sorted { $0["nome"]! < $1["nome"]! }
    }

    /// `scelta` è un codice oppure "sistema": la prima lingua del Mac che c'è, altrimenti l'inglese.
    static func scegli(_ scelta: String?) {
        let ci = Set(disponibili().compactMap { $0["codice"] })
        let nuovo = scelta.flatMap { ci.contains($0) ? $0 : nil }
            ?? Locale.preferredLanguages.lazy.map { String($0.prefix(2)) }.first(where: ci.contains) ?? (ci.contains("en") ? "en" : "it")
        let lette = cartella.map { leggi($0.appendingPathComponent("\(nuovo).json")) } ?? [:]
        blocco.withLock { codice = nuovo; voci = lette }
    }

    private static func leggi(_ f: URL) -> [String: String] {
        (try? JSONSerialization.jsonObject(with: Data(contentsOf: f)) as? [String: String]) ?? [:]
    }

    fileprivate static func voce(_ s: String) -> String { blocco.withLock { voci[s] ?? s } }
}

/// Il testo nella lingua scelta. `{0}`, `{1}`… sono i valori da mettere dentro.
func T(_ testo: String, _ valori: Any...) -> String {
    var s = Lingua.voce(testo)
    for (i, v) in valori.enumerated() { s = s.replacingOccurrences(of: "{\(i)}", with: "\(v)") }
    return s
}
