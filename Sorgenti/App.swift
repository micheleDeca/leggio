import AppKit
import WebKit

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private var finestra: NSWindow!
    private var ponte: Ponte!
    private var daAprire: [URL] = []
    private var chiusura: DispatchSourceSignal?

    static func main() {
        let app = NSApplication.shared
        let delegato = App()
        app.delegate = delegato
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegato) { app.run() }
    }

    /// Dove stanno i dati. LEGGIO_DATI serve a provare l'app senza toccare la libreria vera.
    static var cartellaDati: URL {
        if let altra = ProcessInfo.processInfo.environment["LEGGIO_DATI"] { return URL(fileURLWithPath: altra) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Leggio")
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        let libreria: Libreria
        do {
            libreria = try Libreria(base: Self.cartellaDati)
        } catch {
            let a = NSAlert()
            a.messageText = T("Leggio non riesce ad aprire la libreria")
            a.informativeText = "\(error.localizedDescription)\n\n" + T("I file sono in {0}. Non è stato cancellato niente.", Self.cartellaDati.path)
            a.runModal()
            NSApp.terminate(nil)
            return
        }
        ponte = Ponte(libreria: libreria, interfaccia: Bundle.main.resourceURL!.appendingPathComponent("Interfaccia"))

        let schermo = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        finestra = Finestra(vista: ponte.vista, area: schermo)
        finestra.delegate = self
        finestra.setFrameAutosaveName("Leggio")
        if !finestra.setFrameUsingName("Leggio") { finestra.setFrame(schermo, display: false) }
        NSApp.mainMenu = menu()
        ponte.suLingua = { [weak self] in NSApp.mainMenu = self?.menu() }
        finestra.makeKeyAndOrderFront(nil)
        finestra.makeFirstResponder(ponte.vista)
        NSApp.activate()
        if !daAprire.isEmpty { ponte.importa(daAprire); daAprire = [] }

        // build.sh chiude l'app con un segnale: anche così prima si salva.
        signal(SIGTERM) { _ in }
        chiusura = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        chiusura?.setEventHandler { NSApp.terminate(nil) }
        chiusura?.resume()
    }

    func application(_ a: NSApplication, open url: [URL]) {
        if ponte == nil { daAprire += url } else { ponte.importa(url) }
    }

    /// Con il tablet collegato chiudere la finestra non chiude l'app: si riapre dal Dock.
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { ponte?.server.attivo != true }

    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows visibili: Bool) -> Bool {
        if !visibili { finestra?.makeKeyAndOrderFront(nil) }
        return true
    }

    /// Prima di uscire si aspetta che l'interfaccia salvi le ultime modifiche.
    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply {
        guard ponte?.pronto == true else { return .terminateNow }
        var risposto = false
        let esci = { if !risposto { risposto = true; self.ponte.chiudi(); a.reply(toApplicationShouldTerminate: true) } }
        ponte.vista.callAsyncJavaScript("await window.Leggio.salvaTutto()", arguments: [:], in: nil, in: .page) { _ in esci() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { esci() }
        return .terminateLater
    }

    func windowDidEnterFullScreen(_ n: Notification) { ponte.manda("schermoIntero", true) }
    func windowWillExitFullScreen(_ n: Notification) { ponte.manda("schermoIntero", false) }

    // MARK: Menu

    @objc private func comando(_ voce: NSMenuItem) { ponte.manda("comando", voce.representedObject as? String ?? "") }

    func validateMenuItem(_ voce: NSMenuItem) -> Bool { true }

    private func menu() -> NSMenu {
        let barra = NSMenu()
        func sezione(_ titolo: String, _ voci: [NSMenuItem]) {
            let m = NSMenu(title: T(titolo))
            voci.forEach(m.addItem)
            let voce = NSMenuItem()
            voce.submenu = m
            barra.addItem(voce)
        }
        func di(_ titolo: String, _ azione: Selector?, _ tasto: String = "", _ mod: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let v = NSMenuItem(title: T(titolo), action: azione, keyEquivalent: tasto)
            v.keyEquivalentModifierMask = mod
            return v
        }
        func js(_ titolo: String, _ nome: String, _ tasto: String = "", _ mod: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let v = di(titolo, #selector(comando(_:)), tasto, mod)
            v.target = self
            v.representedObject = nome
            return v
        }
        sezione("Leggio", [
            di("Informazioni su Leggio", #selector(NSApplication.orderFrontStandardAboutPanel(_:))), .separator(),
            js("Impostazioni…", "impostazioni", ","), .separator(),
            di("Nascondi Leggio", #selector(NSApplication.hide(_:)), "h"),
            di("Nascondi altre", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]), .separator(),
            di("Esci da Leggio", #selector(NSApplication.terminate(_:)), "q"),
        ])
        sezione("File", [
            js("Nuova pagina…", "nuovaPagina", "n"),
            js("Nuova cartella…", "nuovaCartella", "n", [.command, .shift]),
            js("Aggiungi un paper…", "aggiungiPaper", "p", [.command, .shift]),
            js("Importa…", "importa", "o"),
            js("Esporta…", "esporta", "e", [.command, .shift]),
            js("Copia note e spiegazioni", "copiaNote", "c", [.command, .shift]), .separator(),
            js("Stampa…", "stampa", "p"),
            js("Leggi dal tablet…", "tablet", "t", [.command, .shift]), .separator(),
            di("Chiudi", #selector(NSWindow.performClose(_:)), "w"),
        ])
        sezione("Modifica", [
            di("Annulla", Selector(("undo:")), "z"), di("Ripristina", Selector(("redo:")), "z", [.command, .shift]), .separator(),
            di("Taglia", #selector(NSText.cut(_:)), "x"), di("Copia", #selector(NSText.copy(_:)), "c"),
            di("Incolla", #selector(NSText.paste(_:)), "v"), di("Seleziona tutto", #selector(NSText.selectAll(_:)), "a"), .separator(),
            js("Cambia il testo qui…", "modifica", "e"),
            js("Cerca negli appunti…", "cerca", "f"),
        ])
        sezione("Vista", [
            js("Barra laterale", "barra", "1"), js("Note e spiegazioni", "margine", "2"), js("Ripasso", "ripasso", "3"), js("Mappa del capitolo", "mappa", "4"), .separator(),
            js("Scorri in una colonna", "colonne-1"), js("Due colonne", "colonne-2"), js("Tre colonne", "colonne-3"),
            js("Colonne automatiche", "colonne-auto"), .separator(),
            js("Testo più grande", "piu", "+"), js("Testo più piccolo", "meno", "-"), js("Dimensione normale", "normale", "0"), .separator(),
            di("Schermo intero", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
        sezione("Vai", [
            js("Home", "casa", "h", [.command, .shift]), .separator(),
            js("Segnalibro qui", "segnalibro", "d"), js("Vai al segnalibro", "vaiSegnalibro", "d", [.command, .shift]), .separator(),
            js("Inizio della pagina", "inizio"), js("Fine della pagina", "fine"),
        ])
        let finestre = NSMenu(title: T("Finestra"))
        finestre.addItem(di("Contrai", #selector(NSWindow.performMiniaturize(_:)), "m"))
        finestre.addItem(di("Ridimensiona", #selector(NSWindow.performZoom(_:))))
        let voce = NSMenuItem()
        voce.submenu = finestre
        barra.addItem(voce)
        NSApp.windowsMenu = finestre
        return barra
    }
}
