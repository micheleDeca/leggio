import AppKit

/// La finestra dell'app: l'interfaccia arriva fino al bordo in alto e i tre pulsanti di sistema stanno dentro la sua barra.
final class Finestra: NSWindow {
    /// Altezza della barra in alto: è `--cima` in stile.css.
    static let cima: CGFloat = 46

    init(vista: NSView, area: NSRect) {
        super.init(contentRect: area, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "Leggio"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        minSize = NSSize(width: 760, height: 520)
        isReleasedWhenClosed = false
        collectionBehavior = [.fullScreenPrimary]
        backgroundColor = NSColor(name: nil) { aspetto in
            aspetto.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: 0.078, green: 0.090, blue: 0.086, alpha: 1) : NSColor(srgbRed: 0.988, green: 0.988, blue: 0.980, alpha: 1)
        }
        contentView = vista
        for nome in [NSWindow.didResizeNotification, NSWindow.didExitFullScreenNotification, NSWindow.didBecomeKeyNotification,
                     NSWindow.didResignKeyNotification, NSWindow.didChangeBackingPropertiesNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(centraPulsanti), name: nome, object: self)
        }
        centraPulsanti()
    }

    /// macOS li mette in una barra più bassa di quella di Leggio: qui si allineano alle icone.
    @objc func centraPulsanti() {
        guard !styleMask.contains(.fullScreen), let chiudi = standardWindowButton(.closeButton), let riduci = standardWindowButton(.miniaturizeButton),
              let ingrandisci = standardWindowButton(.zoomButton), let titolo = chiudi.superview, let contenitore = titolo.superview else { return }
        contenitore.frame = NSRect(x: 0, y: frame.height - Self.cima, width: frame.width, height: Self.cima)
        titolo.frame = contenitore.bounds
        let passo = riduci.frame.minX - chiudi.frame.minX
        for (i, b) in [chiudi, riduci, ingrandisci].enumerated() {
            b.setFrameOrigin(NSPoint(x: 16 + CGFloat(i) * passo, y: ((Self.cima - b.frame.height) / 2).rounded()))
        }
    }
}
