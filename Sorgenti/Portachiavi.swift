import Foundation
import Security

/// La chiave API, per chi usa Claude con quella: sta nel Portachiavi del Mac, mai nei file di Leggio.
enum Portachiavi {
    /// LEGGIO_PORTACHIAVI serve alle prove, per non toccare la chiave vera.
    private static var voce: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: ProcessInfo.processInfo.environment["LEGGIO_PORTACHIAVI"] ?? "Leggio: chiave API di Claude", kSecAttrAccount: "ANTHROPIC_API_KEY"]
    }

    static func leggi() -> String? {
        var o: CFTypeRef?
        guard SecItemCopyMatching(voce.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { a, _ in a } as CFDictionary, &o) == errSecSuccess,
              let d = o as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    /// Dice se c'è senza leggerla: così macOS non deve chiedere il permesso.
    static var piena: Bool { SecItemCopyMatching(voce as CFDictionary, nil) == errSecSuccess }

    static func scrivi(_ chiave: String?) throws {
        SecItemDelete(voce as CFDictionary)
        guard let chiave else { return }
        let esito = SecItemAdd(voce.merging([kSecValueData: Data(chiave.utf8), kSecAttrLabel: "Leggio"]) { a, _ in a } as CFDictionary, nil)
        guard esito == errSecSuccess else { throw ErroreLeggio(T("Il Portachiavi non ha accettato la chiave ({0}).", esito)) }
    }
}
