// Apre Leggio fuori dallo schermo, su una libreria a parte, segue un copione e salva le immagini. Lo usa schermate.sh.
import AppKit
import WebKit

@main @MainActor struct Foto {
    /// foto <libreria> <interfaccia> <copione.json> <cartella delle immagini> [file da importare…]
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do { try await vai(CommandLine.arguments) } catch { print("✗", error.localizedDescription); exit(1) }
            exit(0)
        }
        app.run()
    }

    static func vai(_ a: [String]) async throws {
        let libreria = try Libreria(base: URL(fileURLWithPath: a[1]))
        for f in a.dropFirst(5) { _ = try libreria.importa(URL(fileURLWithPath: f)) }
        let ponte = Ponte(libreria: libreria, interfaccia: URL(fileURLWithPath: a[2]))
        var v: WKWebView = ponte.vista
        let finestra = NSWindow(contentRect: NSRect(x: -6000, y: 0, width: 1000, height: 660), styleMask: [.borderless], backing: .buffered, defer: false)
        finestra.contentView = v
        v.configuration.preferences.setValue(false, forKey: "hiddenPageDOMTimerThrottlingEnabled")
        finestra.orderBack(nil)
        try await aspetta(v)
        for passo in try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: a[3]))) as? [[String: String]] ?? [] {
            if let misura = passo["finestra"]?.split(separator: "x").compactMap({ Double($0) }), misura.count == 2 {
                finestra.setContentSize(NSSize(width: misura[0], height: misura[1]))
                try await Task.sleep(for: .milliseconds(400))
            }
            // Lo stesso Leggio come lo vede un tablet o un telefono, dal server del Mac.
            if let misura = passo["schermo"]?.split(separator: "x").compactMap({ Double($0) }), misura.count == 2 {
                finestra.setContentSize(NSSize(width: misura[0], height: misura[1]))
                if ponte.server.porta == 0 { ponte.server.accendi(porta: 0) }
                for _ in 0..<100 where ponte.server.porta == 0 { try await Task.sleep(for: .milliseconds(20)) }
                let come = WKWebViewConfiguration()
                come.websiteDataStore = .nonPersistent()
                v = WKWebView(frame: finestra.contentLayoutRect, configuration: come)
                finestra.contentView = v
                v.load(URLRequest(url: URL(string: "http://127.0.0.1:\(ponte.server.porta)/#codice=\(ponte.server.stato()["codice"] as? String ?? "")")!))
                try await aspetta(v)
            }
            do { if let r = try await v.callAsyncJavaScript(passo["js"] ?? "", arguments: [:], in: nil, contentWorld: .page) { print("  ", r) } } catch {
                print("✗ \(passo["foto"] ?? "un passo"):", (error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error.localizedDescription)
            }
            guard let nome = passo["foto"] else { continue }
            try await Task.sleep(for: .milliseconds(500))
            let come = WKSnapshotConfiguration()
            come.afterScreenUpdates = true
            guard let dati = try await v.takeSnapshot(configuration: come).tiffRepresentation, let png = NSBitmapImageRep(data: dati)?.representation(using: .png, properties: [:]) else { continue }
            try png.write(to: URL(fileURLWithPath: a[4]).appendingPathComponent("\(nome).png"))
            print("✓", nome)
        }
    }

    static func aspetta(_ v: WKWebView) async throws {
        for _ in 0..<200 {
            try await Task.sleep(for: .milliseconds(50))
            if (try? await v.evaluateJavaScript("document.body.classList.contains('pronta')")) as? Bool == true { break }
        }
        // Fuori dallo schermo WebKit ferma le animazioni: qui si tolgono.
        _ = try await v.callAsyncJavaScript("const s = document.createElement('style'); s.textContent = '*, *::before, *::after { animation: none !important; transition: none !important }'; document.head.append(s); window.requestAnimationFrame = f => setTimeout(() => f(performance.now()), 16);", arguments: [:], in: nil, contentWorld: .page)
    }
}
