import Foundation

/// Unisce due versioni dello stesso testo partite da una comune: quella cambiata in Leggio e quella nuova che arriva da fuori.
/// Va paragrafo per paragrafo, e dentro un paragrafo riga per riga. Se la stessa riga è cambiata da tutte e due le parti si
/// tengono entrambi i paragrafi: il proprio al suo posto, l'altro subito sotto in un riquadro.
enum Fusione {
    static func fondi(base: String, mio: String, nuovo: String) -> (testo: String, contrasti: Int) {
        if mio == base { return (nuovo, 0) }
        if nuovo == base || nuovo == mio { return (mio, 0) }
        var contrasti = 0
        let blocchi = unisci(paragrafi(base), paragrafi(mio), paragrafi(nuovo)) { b, m, n in
            let righe = { (p: String) in p.components(separatedBy: "\n") }
            var scontro = false
            let r = unisci(righe(b), righe(m), righe(n)) { _, _, _ in scontro = true; return [] }
            if !scontro { return [r.joined(separator: "\n")] }
            contrasti += 1
            let suo = n.replacingOccurrences(of: "</?aside>", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
            return [m, "<aside>\n⚠️ " + T("Nel file nuovo qui c’è scritto:") + "\n\n\(suo)\n\n</aside>"]
        }
        return (blocchi.joined(separator: "\n\n") + "\n", contrasti)
    }

    /// I pezzi separati da righe vuote. Quelle dentro un blocco di codice o un riquadro non separano.
    static func paragrafi(_ testo: String) -> [String] {
        var fuori: [String] = [], ora: [String] = [], recinto: String?
        for riga in testo.components(separatedBy: "\n") {
            let r = riga.trimmingCharacters(in: .whitespaces)
            if let chiude = recinto { if r.hasPrefix(chiude) || r.hasSuffix(chiude) { recinto = nil } }
            else if r.hasPrefix("```") || r.hasPrefix("~~~") { recinto = String(r.prefix(3)) }
            else if r.hasPrefix("<aside>"), !r.hasSuffix("</aside>") { recinto = "</aside>" }
            else if r.isEmpty { if !ora.isEmpty { fuori.append(ora.joined(separator: "\n")); ora = [] }; continue }
            ora.append(riga)
        }
        if !ora.isEmpty { fuori.append(ora.joined(separator: "\n")) }
        return fuori
    }

    private static func unisci(_ base: [String], _ mio: [String], _ nuovo: [String], scontro: (String, String, String) -> [String]) -> [String] {
        let m = Versione(di: base, in: mio), n = Versione(di: base, in: nuovo)
        var fuori: [String] = []
        for k in 0...base.count {
            fuori += m.aggiunti[k] + n.aggiunti[k].filter { !m.aggiunti[k].contains($0) }
            guard k < base.count else { break }
            // Se da una parte il pezzo è stato tolto e dall'altra cambiato, resta quello cambiato.
            switch (m.resta[k], n.resta[k]) {
            case let (a?, b?): fuori += a == b || b == base[k] ? [a] : a == base[k] ? [b] : scontro(base[k], a, b)
            case let (a?, nil), let (nil, a?): if a != base[k] { fuori.append(a) }
            case (nil, nil): break
            }
        }
        return fuori
    }

    /// Che cosa è diventato, in un'altra versione, ogni pezzo di quella di partenza.
    private struct Versione {
        var resta: [String?]        // com'è adesso ogni pezzo, o nil se è stato tolto
        var aggiunti: [[String]]    // i pezzi nuovi che stanno prima di ognuno, e in fondo

        init(di base: [String], in altro: [String]) {
            resta = Array(repeating: nil, count: base.count)
            aggiunti = Array(repeating: [], count: base.count + 1)
            var tolti: Set<Int> = [], messi: Set<Int> = []
            for c in altro.difference(from: base) {
                switch c {
                case .remove(let i, _, _): tolti.insert(i)
                case .insert(let j, _, _): messi.insert(j)
                }
            }
            var i = 0, j = 0
            while i < base.count || j < altro.count {
                let i0 = i, j0 = j
                while tolti.contains(i) { i += 1 }
                while messi.contains(j) { j += 1 }
                // Fra due pezzi rimasti uguali: quelli che si somigliano sono lo stesso pezzo, cambiato.
                var a = i0, b = j0
                for (x, y) in Fusione.simili(Array(base[i0..<i]), Array(altro[j0..<j])) + [(i - i0, j - j0)] {
                    aggiunti[a] += altro[b..<(j0 + y)]
                    if i0 + x < i { resta[i0 + x] = altro[j0 + y] }
                    (a, b) = (i0 + x + 1, j0 + y + 1)
                }
                if i < base.count { resta[i] = base[i]; i += 1; j += 1 }
            }
        }
    }

    /// Le coppie, in ordine, di pezzi che hanno in comune buona parte delle parole.
    private static func simili(_ a: [String], _ b: [String]) -> [(Int, Int)] {
        guard !a.isEmpty, !b.isEmpty, a.count * b.count <= 40_000 else { return [] }
        let parole = { (t: String) in Set(t.lowercased().split { !$0.isLetter && !$0.isNumber }) }
        let pa = a.map(parole), pb = b.map(parole)
        var meglio = Array(repeating: Array(repeating: 0.0, count: b.count + 1), count: a.count + 1)
        var quanto = Array(repeating: Array(repeating: 0.0, count: b.count), count: a.count)
        for i in a.indices.reversed() {
            for j in b.indices.reversed() {
                let tutte = pa[i].count + pb[j].count, s = tutte == 0 ? 0 : 2 * Double(pa[i].intersection(pb[j]).count) / Double(tutte)
                quanto[i][j] = s >= 0.4 ? s : 0
                meglio[i][j] = max(meglio[i + 1][j], meglio[i][j + 1], quanto[i][j] > 0 ? quanto[i][j] + meglio[i + 1][j + 1] : 0)
            }
        }
        var coppie: [(Int, Int)] = [], i = 0, j = 0
        while i < a.count, j < b.count, meglio[i][j] > 0 {
            if quanto[i][j] > 0, meglio[i][j] == quanto[i][j] + meglio[i + 1][j + 1] { coppie.append((i, j)); i += 1; j += 1 }
            else if meglio[i][j] == meglio[i + 1][j] { i += 1 } else { j += 1 }
        }
        return coppie
    }
}
