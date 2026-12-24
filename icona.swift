// Disegna l'icona dell'app e la salva come set di PNG (usata da build.sh)
import AppKit

let misure: [(String, Int)] = [
    ("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64),
    ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512),
    ("512x512", 512), ("512x512@2x", 1024),
]

let cartella = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: cartella, withIntermediateDirectories: true)

func colore(_ esa: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(esa >> 16 & 255) / 255, green: CGFloat(esa >> 8 & 255) / 255, blue: CGFloat(esa & 255) / 255, alpha: 1)
}

func disegna(_ px: Int, piena: Bool = false) -> Data? {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // Si disegna su una griglia di 100 punti; sul Mac c'è un bordo vuoto intorno, sul tablet no.
    let scala = NSAffineTransform()
    scala.scale(by: CGFloat(px) / (piena ? 100 : 125))
    if !piena { scala.translateX(by: 12.5, yBy: 12.5) }
    scala.concat()

    func rett(_ x: CGFloat, _ y: CGFloat, _ l: CGFloat, _ a: CGFloat, _ r: CGFloat, _ c: Int) {
        colore(c).setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: l, height: a), xRadius: r, yRadius: r).fill()
    }

    if !piena { NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 100, height: 100), xRadius: 22.5, yRadius: 22.5).addClip() }
    NSGradient(starting: colore(0x2B7A67), ending: colore(0x144438))?.draw(in: NSRect(x: 0, y: 0, width: 100, height: 100), angle: -90)

    // L'asta e il piano del leggio
    rett(46.5, -4, 7, 34, 0, 0x0E3129)
    rett(12, 23, 76, 7, 3.5, 0x0E3129)

    // Il foglio aperto, largo, con due colonne di testo
    rett(16, 30, 68, 48, 3, 0xFCFCFA)
    let piccola = px <= 32
    let righe = piccola ? 3 : 5, passo: CGFloat = piccola ? 12 : 7.6, alta: CGFloat = piccola ? 5 : 3.2
    for colonna in 0..<2 {
        for riga in 0..<righe {
            let x: CGFloat = colonna == 0 ? 22 : 53, y = 78 - 6 - alta - CGFloat(riga) * passo
            let ultima = colonna == 1 && riga == righe - 1
            // Una riga evidenziata e una spiegazione di Claude
            if colonna == 0 && riga == 1 { rett(x - 1.5, y - 1.6, 28, alta + 3.2, 1.2, 0xFFD94A) }
            rett(x, y, ultima ? 15 : 25, alta, alta / 2, colonna == 1 && riga >= righe - 2 ? 0xD0714B : (colonna == 0 && riga == 1 ? 0x4A4014 : 0xB9C4BF))
        }
    }
    return rep.representation(using: .png, properties: [:])
}

for (nome, px) in misure {
    if let dati = disegna(px) { try dati.write(to: URL(fileURLWithPath: "\(cartella)/icon_\(nome).png")) }
}
// Quella per la schermata Home del tablet, che arrotonda gli angoli da solo.
if CommandLine.arguments.count > 2, let dati = disegna(512, piena: true) { try dati.write(to: URL(fileURLWithPath: CommandLine.arguments[2])) }
