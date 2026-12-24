import Foundation
import NaturalLanguage
import Translation

/// Traduzione fatta dal Mac, senza Internet: nella lingua scelta, oppure nell'altra se il testo è già in quella.
actor Traduttore {
    struct Risultato {
        var testo: String
        var da: String
        var a: String
    }

    private var sessioni: [String: TranslationSession] = [:]

    func traduci(_ testo: String, in arrivo: String, altra: String) async throws -> Risultato {
        let da = Self.lingua(testo, arrivo: arrivo, altra: altra)
        let a = da == arrivo ? altra : arrivo
        let sessione = try await sessione(da: da, a: a)
        let risposta = try await sessione.translate(testo)
        return Risultato(testo: risposta.targetText, da: da, a: a)
    }

    private func sessione(da: String, a: String) async throws -> TranslationSession {
        if let pronta = sessioni[da + a] { return pronta }
        let origine = Locale.Language(identifier: da), arrivo = Locale.Language(identifier: a)
        switch await LanguageAvailability().status(from: origine, to: arrivo) {
        case .installed:
            let nuova = TranslationSession(installedSource: origine, target: arrivo)
            sessioni[da + a] = nuova
            return nuova
        case .supported:
            throw ErroreLeggio(T("Per tradurre senza Internet scarica la lingua in Impostazioni di Sistema → Generali → Lingua e Zona → Lingue di traduzione."))
        default:
            throw ErroreLeggio(T("Il Mac non sa tradurre da questa lingua."))
        }
    }

    /// Le lingue che il Mac sa tradurre, e se quella che serve è già scaricata ("pronta", "da scaricare", "no").
    func lingue(in arrivo: String, altra: String) async -> [String: Any] {
        let d = LanguageAvailability()
        let codici = Set(await d.supportedLanguages.compactMap { $0.languageCode?.identifier }).sorted()
        let stato = await d.status(from: Locale.Language(identifier: altra), to: Locale.Language(identifier: arrivo))
        return ["lingue": codici, "stato": arrivo == altra ? "uguali" : stato == .installed ? "pronta" : stato == .supported ? "da scaricare" : "no"]
    }

    /// Su poche parole il riconoscimento sbaglia facilmente: nel dubbio è la lingua da cui si traduce di solito.
    static func lingua(_ testo: String, arrivo: String, altra: String) -> String {
        let r = NLLanguageRecognizer()
        var attese: [NLLanguage: Double] = [.english: 0.05, .italian: 0.03, .french: 0.03, .german: 0.03, .spanish: 0.03]
        attese[NLLanguage(arrivo)] = 0.2
        attese[NLLanguage(altra)] = 0.7
        r.languageHints = attese
        r.processString(testo)
        guard let (lingua, quanto) = r.languageHypotheses(withMaximum: 1).first, quanto > 0.6 else { return altra }
        // Il riconoscimento distingue il cinese semplificato dal tradizionale, qui basta la lingua.
        return Locale.Language(identifier: lingua.rawValue).languageCode?.identifier ?? altra
    }
}
