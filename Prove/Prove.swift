// Prove automatiche, eseguite da build.sh prima di installare l'app.
// Usano appunti inventati, una libreria temporanea e un Claude finto: la libreria vera e il piano Claude non vengono toccati.

import AppKit
import Network
import PDFKit
import WebKit

@main
@MainActor
struct Prove {
    static var fallite = 0
    static var riuscite = 0
    static let loquace = ProcessInfo.processInfo.environment["PROVE_TUTTE"] != nil   // scrive anche quelle che riescono
    static let fm = FileManager.default
    static let base = fm.temporaryDirectory.appendingPathComponent("leggio-prove-\(UUID().uuidString)")

    static func vero(_ condizione: Bool, _ nome: String) {
        if loquace { print("  · \(nome)") }
        if condizione { riuscite += 1 } else {
            fallite += 1
            print("  ✗ \(nome)")
        }
    }

    static func uguale<T: Equatable>(_ a: T, _ b: T, _ nome: String) {
        if a == b { riuscite += 1 } else {
            fallite += 1
            print("  ✗ \(nome): trovato \(a), atteso \(b)")
        }
    }

    /// Esegue del JavaScript nella pagina. Se dopo quindici secondi non ha finito lo dice, invece di fermare tutto.
    static func esegui(_ codice: String, in vista: WKWebView) async -> Any? {
        await withCheckedContinuation { (c: CheckedContinuation<Any?, Never>) in
            var fatto = false
            func fine(_ r: Any?, _ guaio: String? = nil) {
                if fatto { return }
                fatto = true
                if let guaio { print("  ! JavaScript: \(guaio)") }
                c.resume(returning: r)
            }
            vista.callAsyncJavaScript(aiuti + codice, arguments: [:], in: nil, in: .page) { r in
                switch r {
                case .success(let v): fine(v)
                case .failure(let e): fine(nil, "\((e as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? e)")
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { if !fatto { fallite += 1; fine(nil, "bloccato in «\(codice.prefix(160))»") } }
        }
    }

    static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)   // se una prova si blocca, si vede dove
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Libreria.butta = { try FileManager.default.removeItem(at: $0) }
        Task { @MainActor in
            do {
                try fm.createDirectory(at: base, withIntermediateDirectories: true)
                // build.sh lancia i gruppi insieme, per aspettare meno.
                let gruppo = CommandLine.arguments.dropFirst().first
                if gruppo == nil || gruppo == "app" {
                    try nomi()
                    try importazione()
                    try reimportazione()
                    try altriFile()
                    try await interfaccia()
                }
                if gruppo == nil || gruppo == "tablet" {
                    indirizzi()
                    try await tablet()
                }
                if gruppo == nil || gruppo == "chat" { try await chat() }
                if gruppo == nil || gruppo == "mappa" { try await mappa() }
                if gruppo == nil || gruppo == "novita" {
                    try lingue()
                    try formati()
                    try modifiche()
                    try copie()
                    try await accesso()
                    try await novita()
                }
                if gruppo == nil || gruppo == "paper" {
                    try cataloghi()
                    try await codiciInsieme()
                    try cartelle()
                    try await paper()
                }
            } catch {
                fallite += 1
                print("  ✗ Le prove si sono interrotte: \(error)")
            }
            try? fm.removeItem(at: base)
            print(fallite == 0 ? "  ✓ \(riuscite) prove riuscite" : "  \(riuscite) prove riuscite, \(fallite) no")
            exit(fallite == 0 ? 0 : 1)
        }
        app.run()
    }

    // MARK: Appunti inventati

    static let corso = "11111111111111111111111111111111", prima = "22222222222222222222222222222222"
    static let seconda = "33333333333333333333333333333333", assente = "44444444444444444444444444444444"

    nonisolated static let testoPrima = """
    # Città e reti

    # 🎯 Inizio

    Every node keeps a copy of the data, so a single failure is never fatal.

    The second paragraph talks about consistency and why it costs latency.

    ![schema.png](Citt%C3%A0%20e%20reti/schema.png)

    # 📖 Formule

    > The posterior is P(h | D) = 1/6 for each one.

    La media è $\\bar{x} = 3$ e poi c'è una riga che verrà tolta del tutto.

    <img src="x" onerror="window.bucato = 1"><script>window.bucato = 2</script>

    [fuori](../../../../etc/hosts)
    """

    static func pdf(_ slide: [String]) -> Data {
        let dati = NSMutableData()
        var foglio = CGRect(x: 0, y: 0, width: 640, height: 480)
        let c = CGContext(consumer: CGDataConsumer(data: dati)!, mediaBox: &foglio, nil)!
        for t in slide {
            c.beginPDFPage(nil)
            c.textPosition = CGPoint(x: 60, y: 300)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: t, attributes: [.font: NSFont(name: "Helvetica", size: 24)!])), c)
            c.endPDFPage()
        }
        c.closePDF()
        return dati as Data
    }

    static func png() -> Data {
        let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 60, pixelsHigh: 40, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                 isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        return r.representation(using: .png, properties: [:])!
    }

    static func scrivi(_ dati: Data, _ percorso: String, in cartella: URL) throws {
        let u = cartella.appendingPathComponent(percorso)
        try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try dati.write(to: u)
    }

    static func comprimi(_ cartella: URL, in zip: URL) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-c", "-k", cartella.path, zip.path]
        try p.run()
        p.waitUntilExit()
    }

    /// Un export come lo fa Notion quando è grande: uno zip che contiene un altro zip.
    static func export(_ nome: String, prima testo: String = testoPrima) throws -> URL {
        let dentro = base.appendingPathComponent("\(nome)-dentro"), fuori = base.appendingPathComponent("\(nome)-fuori")
        let indice = """
        # Corso di prova

        [Seconda](Corso%20di%20prova/Seconda%20\(seconda).md)

        [Città e reti](Corso%20di%20prova/Citt%C3%A0%20e%20reti%20\(prima).md)

        [Rimasta](https://www.notion.so/Rimasta-\(assente)?pvs=21)

        [slide.pdf](Corso%20di%20prova/slide.pdf)
        """
        try scrivi(Data(indice.utf8), "Corso di prova \(corso).md", in: dentro)
        // macOS e Notion possono scrivere le lettere accentate in due modi: qui si usa quello scomposto.
        try scrivi(Data(testo.utf8), "Corso di prova/Città e reti \(prima).md".decomposedStringWithCanonicalMapping, in: dentro)
        try scrivi(png(), "Corso di prova/Città e reti/schema.png".decomposedStringWithCanonicalMapping, in: dentro)
        try scrivi(Data("# Seconda\n\nUn testo breve.\n".utf8), "Corso di prova/Seconda \(seconda).md", in: dentro)
        try scrivi(pdf(["Prima slide", "Reservoir sampling keeps a uniform sample"]), "Corso di prova/slide.pdf", in: dentro)
        try fm.createDirectory(at: fuori, withIntermediateDirectories: true)
        try comprimi(dentro, in: fuori.appendingPathComponent("ExportBlock-Part-1.zip"))
        let zip = base.appendingPathComponent("\(nome).zip")
        try comprimi(fuori, in: zip)
        return zip
    }

    // MARK: Libreria

    static func nomi() throws {
        let (nome, id) = Libreria.separaId("KDD process \(prima)")
        uguale(nome, "KDD process", "nome senza identificativo")
        uguale(id, prima, "identificativo nel nome")
        uguale(Libreria.separaId("Appunti di marzo").id, nil, "nome senza identificativo di Notion")
        uguale(Libreria.idNotion(inURL: "https://www.notion.so/Titolo-\(prima)?pvs=21"), prima, "identificativo in un indirizzo")
        uguale(Libreria.collegamenti("[a](b%20(1).md) ![x](y.png)").count, 2, "collegamenti con parentesi")
        vero(!Libreria.idValido("../../etc"), "un identificativo con un percorso va rifiutato")
        vero(!Libreria.nomeFile("../a/b").contains("/"), "un nome di file non contiene barre")
    }

    static func importazione() throws {
        let l = try Libreria(base: base.appendingPathComponent("lib1"))
        let e = try l.importa(try export("uno"))
        uguale(e.nuove, 4, "pagine nuove (tre di testo e un PDF)")
        uguale(e.mancanti, 1, "sottopagine rimaste su Notion")
        uguale(e.apri, corso, "si apre la pagina del corso")
        uguale(l.pagina(prima)?.titolo, "Città e reti", "titolo con l'accento")
        uguale(l.pagina(prima)?.genitore, corso, "la sottopagina sta nel corso")
        vero(l.pagina(seconda)!.ordine < l.pagina(prima)!.ordine, "l'ordine è quello della pagina madre")
        uguale(l.pagine.first { $0.tipo == "pdf" }?.genitore, corso, "il PDF sta nel corso")
        vero(l.legami(prima).values.contains { $0.file == "schema.png" }, "la figura è copiata anche con il nome scomposto")
        vero(!l.legami(prima).values.contains { $0.file == "hosts" }, "un percorso con .. non copia file da fuori")
        uguale(try Libreria(base: base.appendingPathComponent("lib1")).pagine.count, 4, "la libreria si rilegge dal disco")
    }

    static func reimportazione() throws {
        let l = try Libreria(base: base.appendingPathComponent("lib1"))
        try l.cambiaNote(prima, cambiate: [["id": "x"], ["id": "y"]], tolte: [])
        try l.cambiaNote(prima, cambiate: [["id": "x", "nota": "ciao"]], tolte: ["y"])
        let e = try l.importa(try export("due", prima: testoPrima + "\n\nRiga nuova.\n"))
        uguale(e.nuove, 0, "reimportare non crea doppioni")
        uguale(e.aggiornate, 4, "reimportare aggiorna le pagine")
        vero(l.markdown(prima).contains("Riga nuova."), "il testo è quello nuovo")
        uguale(try l.note(prima) as? [[String: String]], [["id": "x", "nota": "ciao"]], "le note cambiate e tolte sono giuste, e restano dopo la reimportazione")
        let file = base.appendingPathComponent("lib1/Segni/\(prima).json")
        try Data("rovinato".utf8).write(to: file)
        do { try l.cambiaNote(prima, cambiate: [["id": "z"]], tolte: []); vero(false, "un file di note rovinato non va sovrascritto") } catch {
            uguale(try String(contentsOf: file, encoding: .utf8), "rovinato", "un file di note rovinato resta com'è")
        }
    }

    static func altriFile() throws {
        let l = try Libreria(base: base.appendingPathComponent("lib2"))
        let slide = base.appendingPathComponent("Lezioni")
        try scrivi(pdf(["Uno"]), "02 Seconda.pdf", in: slide)
        try scrivi(pdf(["Due"]), "01 Prima.pdf", in: slide)
        uguale(try l.importa(slide).nuove, 2, "una cartella di soli PDF")
        let rotto = base.appendingPathComponent("rotto.zip")
        try Data("non sono uno zip".utf8).write(to: rotto)
        do { _ = try l.importa(rotto); vero(false, "uno zip rotto va rifiutato") } catch { vero(true, "") }
        uguale(l.pagine.count, 2, "un'importazione fallita non lascia niente")
    }

    // MARK: Interfaccia

    /// Risponde come `claude`, e scrive che cosa ha ricevuto. Se esiste il file "guasto" risponde con un errore.
    static func claudeFinto(_ cartella: URL) throws -> URL {
        try fm.createDirectory(at: cartella, withIntermediateDirectories: true)
        let u = cartella.appendingPathComponent("claude")
        try """
        #!/bin/sh
        if [ "$1" = auth ]; then echo 'non so'; exit 0; fi
        printf '%s\\n' "$@" > '\(cartella.path)/argomenti'
        sua='\(cartella.path)/domanda-'$$   # due domande possono arrivare insieme
        cat > "$sua"
        cp "$sua" '\(cartella.path)/domanda'
        if [ -f '\(cartella.path)/guasto' ]; then
          echo '{"type":"result","is_error":true,"result":"Claude AI usage limit reached"}'
          exit 1
        fi
        if [ -f '\(cartella.path)/risposta' ]; then cat '\(cartella.path)/risposta'; exit 0; fi   # decisa dalla prova
        case "$*" in *"Sistemi le formule"*)
          printf '%s\\n' '{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"$\\\\frac{1}{N-1}$"}}}' '{"type":"result","is_error":false,"result":""}'
          exit 0;;
        esac
        case "$*" in *"mappa di un capitolo"*)
          printf '%s\\n' '{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"# 🧭 Le basi | Dove finiscono i dati\\n- 1 | La chiave decide il nodo\\n-- 3 | Metà delle copie più una.\\n- 1 | doppione\\n- 77 | non esiste\\n# 2 | Se un nodo cade i dati restano\\n"}}}' '{"type":"result","is_error":false,"result":""}'
          exit 0;;
        esac
        case "$*" in *"foglio di ripasso"*)
          printf '%s\\n' '{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"Si parla di **nodi**.\\n\\n## Le copie\\n- **Replica**: ogni nodo ha una copia. [§2]\\n- **Coerenza**: costa latenza. [§3 !1]\\n"}}}' '{"type":"result","is_error":false,"result":""}'
          exit 0;;
        esac
        case "$*" in *"confrontando la letteratura"*)
          p=1; frase='Reservoir sampling keeps a uniform sample'
          for i in $(grep -o 'domanda id=[^>]*' "$sua" | grep -o '[0-9]\\{1,2\\}'); do
            printf '{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"<casella id=\\\\"%s\\\\"><risposta>Un **campione** di 40 nodi</risposta><passo pagina=\\\\"%s\\\\">%s</passo></casella>"}}}\\n' "$i" "$p" "$frase"
            frase='Questa frase nel paper non esiste proprio da nessuna parte'
          done
          echo '{"type":"result","is_error":false,"result":""}'
          exit 0;;
        esac
        case "$*" in *"parte sulla letteratura"*)
          printf '%s\\n' '{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"## Il quadro\\nI campioni bastano [P1 p. 2]. Verdi lo mostra [P1 p. 2][P2].\\n"}}}' '{"type":"result","is_error":false,"result":""}'
          exit 0;;
        esac
        case "$*" in *"Fai i disegni"*)
          printf '%s\\n' '{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"```svg\\n<svg viewBox=\\"0 0 640 300\\" onload=\\"alert(1)\\"><title>Due [scatole]</title><script>alert(2)</script><rect x=\\"40\\" y=\\"40\\" width=\\"120\\" height=\\"50\\" fill=\\"#E3EFEA\\"/>"}}}' '{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"<text x=\\"100\\" y=\\"70\\" font-size=\\"17\\" text-anchor=\\"middle\\">una scritta larga</text><text x=\\"560\\" y=\\"200\\" font-size=\\"17\\">fuori dal foglio</text></svg>\\n```"}}}' '{"type":"result","is_error":false,"result":""}'
          exit 0;;
        esac
        echo '{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"Risposta **finta** con "}}}'
        echo '{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"$x^2$."}}}'
        echo '{"type":"result","is_error":false,"result":""}'
        """.write(to: u, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: u.path)
        return u
    }

    static func interfaccia() async throws {
        let finto = base.appendingPathComponent("finto")
        setenv("LEGGIO_CLAUDE", try claudeFinto(finto).path, 1)
        let lib = try Libreria(base: base.appendingPathComponent("lib3"))
        _ = try lib.cambiaImpostazioni(["lingua": "it"])   // le prove leggono i testi in italiano, qualunque sia la lingua del Mac
        let ponte = Ponte(libreria: lib, interfaccia: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Interfaccia"))
        let finestra = Finestra(vista: ponte.vista, area: NSRect(x: -6000, y: 0, width: 1440, height: 900))
        finestra.orderBack(nil)

        func js(_ codice: String) async -> Any? {
            do { return try await ponte.vista.callAsyncJavaScript(aiuti + codice, arguments: [:], in: nil, contentWorld: .page) } catch {
                print("  ! JavaScript: \((error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error)")
                return nil
            }
        }
        /// Aspetta che una condizione diventi vera, al massimo cinque secondi.
        func aspetta(_ codice: String, _ nome: String) async {
            for _ in 0..<100 {
                if (try? await ponte.vista.callAsyncJavaScript("return !!(\(codice))", arguments: [:], in: nil, contentWorld: .page)) as? Bool == true {
                    return vero(true, nome)
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
            vero(false, nome)
        }
        func testo(_ codice: String) async -> String { await js("return String(\(codice))") as? String ?? "(niente)" }
        func numero(_ codice: String) async -> Int { await js("return Number(\(codice))") as? Int ?? -1 }

        await aspetta("document.body.classList.contains('pronta')", "l'interfaccia si apre")
        vero(await testo("document.querySelector('#testo').innerText").contains("Porta qui i tuoi appunti"), "senza appunti c'è il benvenuto")

        ponte.importa([try export("tre")])
        await aspetta("Leggio.app.pagina?.id === '\(corso)'", "dopo l'importazione si apre il corso")
        vero(await testo("document.querySelector('#testo').innerText").contains("Una sottopagina è rimasta su Notion"), "si dice che manca una pagina")

        _ = await js("await Leggio.apri('\(prima)')")
        uguale(await testo("document.querySelector('#testo h1').textContent"), "Città e reti", "titolo della pagina")
        vero(await numero("Leggio.lettore.misure().colonne") >= 2, "a 1440 punti ci sono almeno due colonne")
        uguale(await numero("document.querySelectorAll('#testo figure img').length"), 1, "la figura si vede")
        uguale(await numero("document.querySelectorAll('#testo .katex').length"), 2, "le formule sono composte, anche quella senza dollari")
        uguale(await testo("window.bucato"), "undefined", "il codice dentro gli appunti non viene eseguito")

        // La barra in alto: i pulsanti di sistema non coprono le icone, e i clic arrivano all'interfaccia
        finestra.setFrame(NSRect(x: -6000, y: 0, width: 1440, height: 940), display: true)
        finestra.setFrame(NSRect(x: -6000, y: 0, width: 1440, height: 900), display: true)
        await aspetta("innerHeight === 900", "l'interfaccia riempie la finestra fino al bordo in alto")
        let cornice = finestra.contentView!.superview!
        let zoom = finestra.standardWindowButton(.zoomButton)!, rett = zoom.convert(zoom.bounds, to: nil)
        uguale(Int((900 - rett.midY).rounded()), 23, "i pulsanti di sistema sono centrati nella barra")
        uguale(await numero("document.querySelector('[data-comando=barra]').getBoundingClientRect().left > \(rett.maxX + 8)"), 1, "le icone stanno a destra dei pulsanti di sistema")
        for x in [100, 720, 1300] {
            vero(cornice.hitTest(cornice.convert(NSPoint(x: x, y: 900 - 12), from: nil)) is VistaWeb, "un clic in alto a \(x) punti arriva all'interfaccia")
        }

        // Evidenziare, annotare
        _ = await js("scegli('so a single failure is never fatal'); Leggio.bolla.azioni.colore(0); await Leggio.salvaTutto()")
        uguale(await testo("document.querySelector('mark.c-giallo').textContent"), "so a single failure is never fatal", "l'evidenziazione è sul testo giusto")
        _ = await js("scegli('una riga che verrà tolta'); Leggio.bolla.azioni.nota(); await pausa(50); const n = document.querySelector('.scheda.sola .nota'); n.value = 'mia nota'; n.dispatchEvent(new Event('input')); await Leggio.salvaTutto()")
        let salvati = String(decoding: try lib.segni(prima) ?? Data(), as: UTF8.self)
        vero(salvati.contains("mia nota") && salvati.contains("giallo"), "evidenziazione e nota sono sul disco")

        // Claude
        _ = await js("scegli('why it costs latency'); Leggio.bolla.azioni.spiega()")
        await aspetta("Leggio.app.segni.some(s => s.dialogo.at(-1)?.ruolo === 'claude')", "la spiegazione arriva")
        let domanda = (try? String(contentsOf: finto.appendingPathComponent("domanda"), encoding: .utf8)) ?? ""
        vero(domanda.contains("why it costs latency") && domanda.contains("Every node keeps a copy"), "Claude riceve il passaggio e la sua sezione")
        let argomenti = (try? String(contentsOf: finto.appendingPathComponent("argomenti"), encoding: .utf8)) ?? ""
        vero(argomenti.contains("--tools\n\n") && argomenti.contains("--no-session-persistence"), "Claude parte senza strumenti e senza lasciare sessioni")
        uguale(await numero("document.querySelectorAll('.scheda .risposta strong, .scheda .risposta .katex').length >= 2"), 1, "la risposta è impaginata")
        _ = await js("document.querySelector('.scheda.con-claude [title^=\"Mostra la spiegazione\"]').click()")
        uguale(await numero("document.querySelectorAll('#testo .innesto').length"), 1, "la spiegazione entra nel testo")

        // Il margine: tutte le note, oppure solo quella di un punto
        uguale(await js("return Leggio.app.preferenze.vista + document.querySelectorAll('.scheda').length") as? String, "una1", "chiedendo una spiegazione si vede solo quella nota")
        _ = await js("document.querySelector('[data-comando=noteTutte]').click()")
        uguale(await js("return document.querySelectorAll('.scheda').length === Leggio.app.segni.length && document.querySelectorAll('.pillola.vai').length") as? Int, 3, "in Tutte ci sono tutte, con Portami al testo")
        // Le evidenziazioni senza niente di scritto si possono togliere dall'elenco
        let elenco = "return [document.querySelectorAll('.scheda').length, document.querySelector('#conta').textContent, document.querySelector('#filtro').hidden ? '-' : document.querySelector('#filtro').textContent, document.querySelectorAll('mark.c-giallo').length].join(' ')"
        uguale(await js(elenco) as? String, "3 3 Nascondi le evidenziazioni1 1", "le evidenziazioni di base ci sono, col tasto per toglierle")
        _ = await js("document.querySelector('[data-comando=soloNote]').click(); await Leggio.salvaTutto()")
        uguale(await js(elenco) as? String, "2 2 Mostra le evidenziazioni1 1", "un clic le toglie dall'elenco, non dal testo")
        vero(await js("return [...document.querySelectorAll('.scheda')].every(n => { const s = Leggio.segni.segno(n.dataset.id); return s.nota || s.dialogo.length })") as? Bool == true, "restano le note e le spiegazioni")
        vero(String(decoding: lib.stato() ?? Data(), as: UTF8.self).contains("\"soloNote\" : true"), "la scelta resta anche riaprendo Leggio")
        _ = await js("Leggio.segni.colora(Leggio.app.segni.find(s => s.nota === 'mia nota'), 'verde')")
        uguale(await js(elenco) as? String, "2 2 Mostra le evidenziazioni1 1", "una frase colorata che ha una nota resta in elenco")
        _ = await js("Leggio.segni.colora(Leggio.app.segni.find(s => s.nota === 'mia nota'), 'verde'); document.querySelector('mark.c-giallo').click()")
        uguale(await js("return document.querySelector('.scheda.sola .cita')?.textContent + ' ' + document.querySelector('#filtro').hidden") as? String, "so a single failure is never fatal true", "cliccandola nel testo si apre lo stesso")
        _ = await js("document.querySelector('[data-comando=noteTutte]').click()")
        uguale(await js(elenco) as? String, "2 2 Mostra le evidenziazioni1 1", "e tornando a Tutte resta nascosta")
        _ = await js("document.querySelector('[data-comando=soloNote]').click()")
        uguale(await js(elenco) as? String, "3 3 Nascondi le evidenziazioni1 1", "un altro clic le rimette")
        // Con la stella un'evidenziazione resta nell'elenco
        _ = await js("window.cartella = () => [...document.querySelectorAll('.scheda')].find(n => n.textContent.includes('so a single')); cartella().querySelector('.stella').click(); document.querySelector('[data-comando=soloNote]').click(); await Leggio.salvaTutto()")
        uguale(await js(elenco) as? String, "3 3 - 1", "quella con la stella resta, e non c'è altro da nascondere")
        vero(String(decoding: try lib.segni(prima) ?? Data(), as: UTF8.self).contains("importante"), "la stella è sul disco")
        uguale(await js("return document.querySelectorAll('.scheda .stella').length") as? Int, 1, "le note non hanno la stella: ci sono sempre")
        _ = await js("scegli('Every node keeps'); Leggio.bolla.azioni.importante(); scegli('talks about'); Leggio.bolla.azioni.colore(2)")
        uguale(await js("const s = Leggio.app.segni.find(s => s.ancora?.testo === 'Every node keeps'); return [s?.colore, s?.importante, document.querySelectorAll('.scheda').length, document.querySelector('#filtro').textContent].join(' ')") as? String, "giallo true 4 Mostra le evidenziazioni1", "dalla barretta si evidenzia e si mette la stella insieme")
        _ = await js("cartella().querySelector('.stella').click()")
        uguale(await js("return !cartella() && document.querySelector('#avviso').textContent.includes('Annulla') && document.querySelector('#filtro').textContent") as? String, "Mostra le evidenziazioni2", "senza stella si nasconde con le altre")
        _ = await js("document.querySelector('#avviso button').click()")
        uguale(await js("return !!cartella()") as? Bool, true, "e Annulla la rimette")
        uguale(await js("const s = Leggio.app.segni.find(s => s.ancora?.testo === 'Every node keeps'), n = Leggio.segni.evidenzia({ ini: s.ancora.ini, fine: s.ancora.fine + 7 }, 'giallo'); return [n.ancora.testo.length > 20, n.importante, Leggio.app.segni.includes(s)].join(' ')") as? String, "true true false", "allungandola con la penna la stella resta")
        _ = await js("for (const s of [...Leggio.app.segni]) if (s.ancora?.testo.startsWith('Every node') || s.ancora?.testo === 'talks about') Leggio.segni.elimina(s); cartella().querySelector('.stella').click(); document.querySelector('[data-comando=soloNote]').click()")
        uguale(await js(elenco) as? String, "3 3 Nascondi le evidenziazioni1 1", "tutto torna com'era")
        _ = await js("[...document.querySelectorAll('.scheda')].find(n => n.textContent.includes('mia nota')).querySelector('.tocca').click(); const c = document.querySelector('#chiedi textarea'); c.value = 'e quindi?'; document.querySelector('#chiedi').requestSubmit()")
        await aspetta("Leggio.app.segni.find(s => s.nota === 'mia nota')?.dialogo.length === 2", "dal campo in fondo si chiede a Claude su quella nota")
        let seguito = (try? String(contentsOf: finto.appendingPathComponent("domanda"), encoding: .utf8)) ?? ""
        vero(seguito.contains("mia nota") && seguito.contains("e quindi?"), "e Claude legge anche la nota")
        uguale(await js("return Leggio.app.segni.length") as? Int, 3, "senza crearne un'altra")
        vero((await testo("document.querySelector('#resta').textContent")).range(of: "min|h|ultima", options: .regularExpression) != nil, "in basso c'è quanto manca alla fine")

        try Data().write(to: finto.appendingPathComponent("guasto"))
        _ = await js("scegli('talks about consistency'); Leggio.bolla.azioni.spiega()")
        await aspetta("document.querySelector('.guasto')?.textContent.includes('limite')", "il limite del piano è spiegato in italiano")
        try fm.removeItem(at: finto.appendingPathComponent("guasto"))

        // Nuova esportazione con il testo cambiato
        _ = await js("await Leggio.salvaTutto()")
        let cambiato = testoPrima.replacingOccurrences(of: "Every node", with: "Un paragrafo nuovo prima.\n\nIn a cluster every node")
            .replacingOccurrences(of: " e poi c'è una riga che verrà tolta del tutto", with: "")
        ponte.importa([try export("quattro", prima: cambiato)])
        await aspetta("Leggio.app.pagina?.id === '\(corso)'", "dopo la reimportazione si apre il corso")
        _ = await js("await Leggio.apri('\(prima)')")
        uguale(await testo("document.querySelector('mark.c-giallo')?.textContent"), "so a single failure is never fatal", "l'evidenziazione segue il testo spostato")
        _ = await js("Leggio.segni.vista('tutte')")
        vero(await testo("document.querySelector('#schede').innerText").contains("non c’è più"), "la nota rimasta senza testo si vede ancora")

        // Formule scritte in tutti i modi in cui arrivano
        let composta = #"return ((await import('/js/testo.js')).rendi(testo).length, (() => { const d = document.createElement('div'); d.append(...rendi(testo)); return [d.querySelectorAll('.mate.blocco .katex').length, d.querySelectorAll('.mate:not(.blocco) .katex').length, d.querySelectorAll('.errore').length, d.querySelectorAll('code').length].join(' ') })())"#
            .replacingOccurrences(of: "return (", with: "const { rendi } = await import('/js/testo.js'); return (")
        for (testo, atteso, nome) in [
            ("**[formula block]**\n\n`$\\frac{a}{b}$`", "1 0 0 0", "etichetta e codice coi dollari"),
            ("### **[formula block]**\n`\\bar{x} = 3`", "1 0 0 0", "etichetta in un titolo e codice senza dollari"),
            ("## `$(1-\\varepsilon)\\,q \\le \\hat{q}$`", "1 0 0 0", "formula come codice dentro un titolo"),
            ("> **[formula block]**\n>\n> `$\\Pr[x] \\ge 1$`", "1 0 0 0", "formula in un riquadro"),
            ("$$\n\\sum_{i=1}^n x_i\n$$", "1 0 0 0", "dollari doppi su più righe"),
            ("\\[ \\sum_i x_i \\]", "1 0 0 0", "parentesi quadre di LaTeX"),
            ("```latex\n\\frac{a}{b}\n```", "1 0 0 0", "blocco di codice LaTeX"),
            ("La media `$\\bar{x}$` e $x_1$ e \\(x_2\\)", "0 3 0 0", "formule in riga"),
            ("Costa $500 oppure $25, non di più", "0 0 0 0", "le cifre in dollari restano testo"),
            ("Il comando `SELECT * FROM t` e `$HOME`", "0 0 0 2", "il codice resta codice"),
            ("| |r| | $P(A|B)$ | P(6 | $h$)·P(h) |\n| --- | --- | --- |\n| 0.8 | High | 1 |", "0 2 0 0", "barre del valore assoluto e della probabilità in una tabella"),
            ("**[formula block]**\n\n`$\\frac{TP}{TP + FN}$\\`", "1 0 0 0", "una barra di troppo in fondo non rompe la formula"),
            ("`$\\frac{1}{N-1 \\sum x$`", "0 0 1 0", "una formula rotta resta una formula, da aggiustare"),
        ] {
            let r = try await ponte.vista.callAsyncJavaScript(composta, arguments: ["testo": testo], in: nil, contentWorld: .page) as? String
            uguale(r, atteso, nome)
        }

        // Formule scritte come testo semplice, senza dollari
        let scritte = "const { formuleIn } = await import('/js/scritte.js'); return formuleIn(testo).map(f => { katex.renderToString(f.tex, { throwOnError: true, strict: 'ignore' }); return testo.slice(f.ini, f.fine) }).join(' ; ')"
        for (testo, atteso) in [
            ("a running average, updated as μₙ = μₙ₋₁ + (xₙ − μₙ₋₁)/n.", "μₙ = μₙ₋₁ + (xₙ − μₙ₋₁)/n"),
            ("so P(6) = P(6 | h₁)P(h₁) + P(6 | h₂)P(h₂) = 1/3, the same", "P(6) = P(6 | h₁)P(h₁) + P(6 | h₂)P(h₂) = 1/3"),
            ("No pattern → they cancel, σ_XY ≈ 0.", "σ_XY ≈ 0"),
            ("Y = β₀ + β₁X₁ + … + β_pX_p + ε, the coefficients", "Y = β₀ + β₁X₁ + … + β_pX_p + ε"),
            ("With h = ⟨Sunny, ?, ?, Strong, ?, ?⟩:", "h = ⟨Sunny, ?, ?, Strong, ?, ?⟩"),
            ("variables X₁, …, Xₙ, for every pair (Xᵢ, Xⱼ).", "X₁, …, Xₙ ; (Xᵢ, Xⱼ)"),
            ("the bound (μ = 0) and |x̂ − x| ≤ ε‖x‖₁", "μ = 0 ; |x̂ − x| ≤ ε‖x‖₁"),
            ("ε = √(R² ln(1/δ)/(2n)) is small", "ε = √(R² ln(1/δ)/(2n))"),
            ("P(Play = yes | Outlook = sunny) = 2/9", "P(Play = yes | Outlook = sunny) = 2/9"),
            ("h is an ε-approximation in O(n log n)", "ε ; O(n log n)"),
            ("I/O and A/B tests, k-means, the x-axis, 5 GB, 10ms, 3rd, C++ and T-shirt", ""),
            ("sum_ratings / num_ratings, max_depth = 5, n_jobs = 3, EACH_QUORUM, user_id", ""),
            ("Slide 47–48 (a → 12 nodes), stage 1 → stage 2, 0 → 12, 24/7, $500 + $3", ""),
            ("Se X e Y crescono, a volte E no. I dati (a, b) e l'attributo A.", ""),
            ("the closest node(s), other class(es), map(func), take(n)", ""),
        ] {
            let r = try await ponte.vista.callAsyncJavaScript(scritte, arguments: ["testo": testo], in: nil, contentWorld: .page) as? String
            uguale(r, atteso, "formule in «\(testo)»")
        }
        let tex = try await ponte.vista.callAsyncJavaScript("const { inTex } = await import('/js/scritte.js'); return inTex('Σ_x max_y f_xy')", arguments: [:], in: nil, contentWorld: .page) as? String
        uguale(tex, "\\sum_{x} \\max_{y} f_{xy}", "una formula convertita a metà si legge come andava scritta")

        // Note, ricerca e copia vedono quello che c'era scritto, non la formula composta
        let intorno = #"const { impagina } = await import('/js/testo.js'), a = await import('/js/ancora.js'); const d = document.createElement('div'); impagina(d, { id: 'x', md: '# T\nThe mean μₙ = μₙ₋₁ + (xₙ − μₙ₋₁)/n is **updated** each time.\n\nσ_XY = E(XY) − E(X)E(Y)', legami: {} }, () => null); "#
        uguale(await testo("(await (async () => { \(intorno) return [d.querySelectorAll('.mate').length, d.querySelectorAll('.mate.blocco').length, a.mappa(d).testo.includes('The mean μₙ = μₙ₋₁ + (xₙ − μₙ₋₁)/n is updated each time.'), a.leggibile(d).includes('σ_XY = E(XY)')].join(' ') })())"),
               "2 1 true true", "la formula si compone, ma il testo della pagina resta quello degli appunti")
        uguale(await testo("(await (async () => { \(intorno) const t = a.mappa(d).testo, i = t.indexOf('mean'), f = t.indexOf(' each'); a.avvolgi(d, i, f, () => document.createElement('mark'), n => n.classList.add('preso')); const p = a.ritrova(a.mappa(d).testo, { ini: i + 3, fine: f + 3, testo: t.slice(i, f), prima: t.slice(0, i), dopo: t.slice(f, f + 40) }); return [d.querySelectorAll('mark').length, d.querySelectorAll('.mate.preso').length, p.ini === i && p.fine === f].join(' ') })())"),
               "3 1 true", "un'evidenziazione passa attraverso la formula e si ritrova")

        _ = await js("Leggio.cerca.apri(); await pausa(300); const c = document.querySelector('#cerca input'); c.value = 'P(h | D) = 1/6'; c.dispatchEvent(new Event('input')); document.querySelector('#risultati button').click(); await pausa(400)")
        uguale(await testo("document.querySelector('.mate.trovato')?.dataset.testo"), "P(h | D) = 1/6", "la ricerca trova una formula e la mostra")
        _ = await js("Leggio.cerca.pulisci()")

        // Aggiustare una formula, con Claude e a mano
        _ = await js("const m = document.querySelector('#testo .mate:not(.innesto *)'); m.dataset.tex = '\\\\frac{1}{N-1'; m.innerHTML = '<span class=errore>rotta</span>'; m.click()")
        await aspetta("document.querySelector('.banco textarea')?.value === '\\\\frac{1}{N-1}'", "un clic su una formula rotta la fa sistemare a Claude")
        _ = await js("document.querySelector('.banco .primario').click(); await Leggio.salvaTutto()")
        uguale(await numero("document.querySelectorAll('#testo .mate .frac-line').length"), 1, "la formula aggiustata prende il posto di quella rotta")
        uguale(await numero("document.querySelectorAll('#testo .mate .errore').length"), 0, "quella rotta non si vede più")
        _ = await js("scegli('costs latency'); Leggio.bolla.azioni.nota(); await pausa(50); getSelection().removeAllRanges(); await Leggio.apri('\(corso)'); await Leggio.apri('\(prima)')")
        uguale(await numero("document.querySelectorAll('#testo .mate .frac-line').length"), 1, "la formula resta aggiustata quando si riapre la pagina")
        _ = await js("document.querySelector('#testo .mate:not(.innesto *)').click(); await pausa(50); [...document.querySelectorAll('#lente button')].find(b => b.textContent === 'Aggiusta').click(); await pausa(50); [...document.querySelectorAll('.banco button')].find(b => b.textContent.startsWith('Rimetti')).click(); await Leggio.salvaTutto()")
        uguale(await numero("document.querySelectorAll('#testo .mate .frac-line').length"), 0, "si può rimettere la formula com'era")
        _ = await js("scegli('a single failure'); Leggio.lente.aggiusta({ ancora: Leggio.bolla.daSelezione().ancora, testo: 'a single failure', blocco: document.querySelector('#testo p') }); const c = document.querySelector('.banco textarea'); c.value = 'x_1 = 2'; c.dispatchEvent(new Event('input', { bubbles: true })); document.querySelector('.banco .primario').click()")
        uguale(await numero("document.querySelectorAll('.composta .katex').length"), 1, "un pezzo di testo diventa una formula")
        uguale(await testo("document.querySelector('mark.c-giallo')?.textContent.startsWith('so ')"), "true", "le evidenziazioni intorno restano al loro posto")

        // Un clic su un'evidenziazione apre la bolla, e la bolla resta
        _ = await js("const m = document.querySelector('mark.c-giallo'); getSelection().removeAllRanges(); for (const t of ['mousedown', 'mouseup', 'click']) m.dispatchEvent(new MouseEvent(t, { bubbles: true })); await pausa(60)")
        uguale(await testo("document.querySelector('#bolla').hidden"), "false", "la bolla di un'evidenziazione non si richiude da sola")
        _ = await js("Leggio.bolla.chiudi()")

        // Slide
        _ = await js("Leggio.cerca.apri(); await finche(() => document.querySelector('#cerca input')); await pausa(300); const i = document.querySelector('#cerca input'); i.value = 'uniform sample'; i.dispatchEvent(new Event('input')); document.querySelector('#risultati button')?.click()")
        await aspetta("document.querySelector('.strato mark.trovato')", "la ricerca trova una parola dentro le slide e ci arriva")
        uguale(await numero("document.querySelector('.strato mark.trovato')?.closest('.foglio').dataset.n"), 2, "la slide trovata è quella giusta")
        ponte.chiudi()
        finestra.orderOut(nil)
    }

    // MARK: Accesso dal tablet

    static func indirizzi() {
        for (ip, atteso) in [("192.168.1.5", true), ("10.0.0.2", true), ("172.31.0.1", true), ("100.64.0.65", true), ("127.0.0.1", true),
                             ("8.8.8.8", false), ("172.32.0.1", false), ("100.128.0.1", false), ("192.169.0.1", false)] {
            uguale(Server.diCasa(.ipv4(IPv4Address(ip)!)), atteso, "l'indirizzo \(ip) è di casa")
        }
        uguale(Server.diCasa(.ipv6(IPv6Address("fd7a::1")!)), true, "un indirizzo IPv6 privato è di casa")
        uguale(Server.diCasa(.ipv6(IPv6Address("2001:4860:4860::8888")!)), false, "un indirizzo IPv6 pubblico no")
        uguale(Server.diCasa(.ipv6(IPv6Address("::ffff:8.8.8.8")!)), false, "un IPv4 pubblico scritto in IPv6 no")
        for (host, atteso) in [("192.168.1.5:8347", true), ("mac.local:8347", true), ("mac.rete.ts.net", true), ("[::1]:8347", true), ("cattivo.com:8347", false), ("", false)] {
            uguale(Server.hostValido(host), atteso, "l'host «\(host)»")
        }
    }

    static func curl(_ argomenti: String...) async -> (stato: Int, corpo: String) {
        let p = Process(), u = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        p.arguments = ["-s", "--path-as-is", "-w", "\n%{http_code}"] + argomenti
        p.standardOutput = u
        await withCheckedContinuation { c in
            p.terminationHandler = { _ in c.resume() }
            do { try p.run() } catch { c.resume() }
        }
        let righe = String(decoding: u.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).components(separatedBy: "\n")
        return (Int(righe.last ?? "") ?? -1, righe.dropLast().joined(separator: "\n"))
    }

    static func tablet() async throws {
        let finto = base.appendingPathComponent("finto-tablet")
        setenv("LEGGIO_CLAUDE", try claudeFinto(finto).path, 1)
        let lib = try Libreria(base: base.appendingPathComponent("lib4"))
        _ = try lib.cambiaImpostazioni(["lingua": "it"])
        _ = try lib.importa(try export("tablet"))
        let ponte = Ponte(libreria: lib, interfaccia: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Interfaccia"))
        let finestra = NSWindow(contentRect: NSRect(x: -6000, y: 0, width: 1300, height: 860), styleMask: [.borderless], backing: .buffered, defer: false)
        finestra.contentView = ponte.vista
        finestra.orderBack(nil)
        let server = ponte.server!

        func js(_ vista: WKWebView, _ codice: String) async -> Any? {
            do { return try await vista.callAsyncJavaScript(aiuti + codice, arguments: [:], in: nil, contentWorld: .page) } catch {
                print("  ! JavaScript: \((error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error)")
                return nil
            }
        }
        func aspetta(_ vista: WKWebView, _ codice: String, _ nome: String) async {
            for _ in 0..<160 {
                if (try? await vista.callAsyncJavaScript("return !!(\(codice))", arguments: [:], in: nil, contentWorld: .page)) as? Bool == true { return vero(true, nome) }
                try? await Task.sleep(for: .milliseconds(50))
            }
            vero(false, nome)
        }
        func accendi(_ porta: UInt16) async {
            server.accendi(porta: porta)
            for _ in 0..<100 where server.porta == 0 { try? await Task.sleep(for: .milliseconds(20)) }
        }
        await aspetta(ponte.vista, "document.body.classList.contains('pronta')", "l'interfaccia del Mac si apre")
        uguale(server.attivo, false, "il server parte spento")
        await accendi(0)
        let porta = server.porta, casa = "http://127.0.0.1:\(server.porta)"
        let codice = server.stato()["codice"] as! String
        let biscotti = base.appendingPathComponent("biscotti").path, json = "Content-Type: application/json", origine = "Origin: \(casa)"

        // Chi non ha il codice vede solo l'interfaccia vuota
        uguale(await curl("\(casa)/").stato, 200, "l'interfaccia si carica")
        uguale(await curl("\(casa)/pagine/\(prima)/schema.png").stato, 401, "le figure chiedono il codice")
        uguale(await curl("\(casa)/eventi?cliente=x").stato, 401, "gli avvisi chiedono il codice")
        uguale(await curl("-H", json, "-H", origine, "-d", #"{"azione":"avvio","cliente":"x"}"#, "\(casa)/ponte").stato, 401, "gli appunti chiedono il codice")
        uguale(await curl("-H", json, "-H", origine, "-H", "Cookie: leggio=\(String(repeating: "a", count: 64))", "-d", #"{"azione":"avvio","cliente":"x"}"#, "\(casa)/ponte").stato, 401, "un cookie inventato non vale")
        uguale(await curl("-H", json, "-H", origine, "-d", #"{"codice":"AAAA-AAAA"}"#, "\(casa)/accedi").stato, 403, "un codice sbagliato non entra")
        uguale(await curl("-H", "Host: cattivo.com", "\(casa)/").stato, 421, "un altro dominio che punta qui viene rifiutato")
        for p in ["/../Sorgenti/Server.swift", "/%2e%2e/Sorgenti/Server.swift", "/..%2fPonte.swift", "//etc/hosts"] {
            uguale(await curl("\(casa)\(p)").stato, 404, "il percorso \(p) non esce dall'interfaccia")
        }

        // Con il codice
        uguale(await curl("-c", biscotti, "-H", json, "-H", origine, "-d", #"{"codice":"\#(codice.lowercased())"}"#, "\(casa)/accedi").stato, 200, "il codice giusto entra, anche in minuscolo")
        vero(!((try? String(contentsOf: lib.base.appendingPathComponent("tablet.json"), encoding: .utf8)) ?? "").contains(((try? String(contentsOfFile: biscotti, encoding: .utf8)) ?? "x").suffix(65).prefix(64)), "sul disco non resta il cookie")
        uguale(try fm.attributesOfItem(atPath: lib.base.appendingPathComponent("tablet.json").path)[.posixPermissions] as? Int, 0o600, "il file del codice lo legge solo l'utente")
        func chiede(_ corpo: String, _ altra: String? = nil) async -> (stato: Int, corpo: String) {
            await curl("-b", biscotti, "-H", json, "-H", altra ?? origine, "-d", corpo, "\(casa)/ponte")
        }
        vero(await chiede(#"{"azione":"avvio","cliente":"x"}"#).corpo.contains("Città e reti"), "con il codice si leggono gli appunti")
        for azione in ["claudeEsci", "rimuovi", "scegliFile", "apriFile", "tablet", "schermoIntero"] {
            uguale(await chiede(#"{"azione":"\#(azione)","cliente":"x","id":"\#(prima)"}"#).stato, 403, "dal tablet non si può: \(azione)")
        }
        vero(lib.pagina(prima) != nil, "la pagina è ancora nella libreria")
        uguale(await chiede(#"{"azione":"avvio","cliente":"x"}"#, "Origin: http://cattivo.com").stato, 403, "un altro sito non può mandare comandi")
        uguale(await curl("-b", biscotti, "\(casa)/pagine/\(prima)/schema.png").stato, 200, "con il codice le figure si vedono")
        for p in ["..%2Fpagina.md", "..%2F..%2F..%2Findice.json", "%2e%2e"] {
            uguale(await curl("-b", biscotti, "\(casa)/pagine/\(prima)/\(p)").stato, 404, "il file \(p) non esce dalla pagina")
        }
        vero(await curl("-b", biscotti, "-m", "0.6", "\(casa)/eventi?cliente=y").corpo.contains("benvenuto"), "gli avvisi arrivano")

        // Il browser del tablet, con il codice preso dal QR
        let conf = WKWebViewConfiguration()
        conf.websiteDataStore = .nonPersistent()
        let vista = WKWebView(frame: NSRect(x: 0, y: 0, width: 820, height: 1180), configuration: conf)
        let altra = NSWindow(contentRect: NSRect(x: -9000, y: 0, width: 820, height: 1180), styleMask: [.borderless], backing: .buffered, defer: false)
        altra.contentView = vista
        altra.orderBack(nil)
        vista.load(URLRequest(url: URL(string: "\(casa)/#codice=\(codice.replacingOccurrences(of: "-", with: ""))")!))
        await aspetta(vista, "document.body?.classList.contains('pronta')", "il tablet si apre")
        uguale(await js(vista, "return location.href") as? String, "\(casa)/", "il codice sparisce dall'indirizzo")
        uguale(await js(vista, "return [...document.querySelectorAll('#importa, [data-comando=tablet]')].every(n => n.hidden)") as? Bool, true, "sul tablet non c'è quello che si fa solo dal Mac")
        for v in [vista, ponte.vista] { _ = await js(v, "await Leggio.apri('\(prima)')") }

        // La stessa pagina annotata da due schermi
        _ = await js(vista, "scegli('Every node keeps'); Leggio.bolla.azioni.colore(1); await Leggio.salvaTutto()")
        await aspetta(ponte.vista, "document.querySelector('mark.c-verde')?.textContent === 'Every node keeps'", "l'evidenziazione fatta sul tablet compare sul Mac")
        _ = await js(ponte.vista, "scegli('it costs latency'); Leggio.bolla.azioni.colore(2); await Leggio.salvaTutto()")
        await aspetta(vista, "document.querySelector('mark.c-rosa')?.textContent === 'it costs latency'", "e quella fatta sul Mac compare sul tablet")
        uguale(try lib.note(prima).count, 2, "sul disco ci sono tutte e due")
        _ = await js(vista, "Leggio.segni.elimina(Leggio.app.segni.find(s => s.colore === 'verde')); await Leggio.salvaTutto()")
        await aspetta(ponte.vista, "!document.querySelector('mark.c-verde') && document.querySelector('mark.c-rosa')", "togliendola dal tablet sparisce anche dal Mac")

        // Claude e traduzione passano dal Mac
        _ = await js(vista, "scegli('about consistency'); Leggio.bolla.azioni.spiega()")
        await aspetta(vista, "Leggio.app.segni.some(s => s.dialogo.at(-1)?.ruolo === 'claude')", "la spiegazione di Claude arriva sul tablet")
        await aspetta(ponte.vista, "Leggio.app.segni.some(s => s.dialogo.at(-1)?.ruolo === 'claude')", "e resta anche sul Mac")

        // Si scorre in verticale, la penna lavora sul testo
        _ = await js(vista, "Leggio.segni.margine(false); Leggio.app.preferenze.colonne = '2'; document.querySelector('#testo').append(...Array.from({ length: 40 }, (_, i) => { const p = document.createElement('p'); p.textContent = `riga${i} di prova `.repeat(30); return p; })); Leggio.lettore.disponi(); await pausa(300)")
        uguale(await js(vista, "return Leggio.lettore.modo()") as? String, "scorri", "sul tablet si scorre anche se erano scelte due colonne")
        uguale(await js(vista, "const L = document.querySelector('#lettore'); return L.scrollHeight > L.clientHeight + 500 && L.scrollWidth <= L.clientWidth") as? Bool, true, "il testo va in giù e non di lato")
        uguale(await js(vista, "return ['#colonne', '#piede > button'].every(s => !document.querySelector(s).offsetWidth) && document.querySelector('#astuccio').hidden") as? Bool, true, "niente frecce né colonne, e senza penna niente strumenti")
        let gesto = "const g = (t, x, y, tipo = 'pen', altro = {}) => { const n = t === 'pointerdown' ? document.elementFromPoint(x, y) : document.querySelector('#testo'); n.dispatchEvent(new PointerEvent(t, { bubbles: true, isPrimary: true, pointerId: 7, pointerType: tipo, clientX: x, clientY: y, ...altro })); }; const passa = async (x0, x1, y, altro) => { g('pointerdown', x0, y, 'pen', altro); for (let i = 1; i <= 8; i++) g('pointermove', x0 + (x1 - x0) * i / 8, y, 'pen', altro); g('pointerup', x1, y, 'pen'); await pausa(60); }; const riga = n => { const p = [...document.querySelectorAll('#testo > p')].find(p => p.textContent.startsWith(`riga${n} `)); p.scrollIntoView({ block: 'center' }); const r = document.createRange(); r.selectNodeContents(p); return r.getClientRects()[0]; }; const scegliStrumento = s => document.querySelector(`[data-strumento=${s}]`).click(); const mie = () => Leggio.app.segni.filter(s => /riga\\d/.test(s.ancora?.testo)); "
        uguale(await js(vista, gesto + "const r = riga(5); await passa(r.left + 3, r.left + 150, r.top + 9); return !document.querySelector('#bolla').hidden && /^riga5 di prova/.test(String(getSelection()))") as? Bool, true, "trascinando la penna si seleziona")
        uguale(await js(vista, "return !document.querySelector('#astuccio').hidden && document.querySelector('[data-strumento=testo]').ariaPressed") as? String, "true", "e compaiono gli strumenti")
        uguale(await js(vista, gesto + "scegliStrumento('rosa'); const r = riga(5); await passa(r.left + 3, r.left + 120, r.top + 9); return document.querySelector('#bolla').hidden && mie().length === 1 && mie()[0].colore") as? String, "rosa", "l'evidenziatore colora senza aprire la bolla")
        uguale(await js(vista, gesto + "const r = riga(5); await passa(r.left + 100, r.left + 300, r.top + 9); return mie().length") as? Int, 1, "due passate dello stesso colore diventano una")
        uguale(await js(vista, gesto + "const r = riga(8); await passa(r.left + 3, r.left + 150, r.top + 9, { buttons: 2 }); return mie().length === 1 && !document.querySelector('#bolla').hidden") as? Bool, true, "col tasto della penna premuto si seleziona")
        uguale(await js(vista, gesto + "scegliStrumento('gomma'); const r = riga(5); await passa(r.left + 3, r.left + 90, r.top + 9); return mie().length") as? Int, 0, "la gomma toglie l'evidenziazione")
        uguale(await js(vista, gesto + "scegliStrumento('giallo'); const r = riga(9); g('pointerdown', r.left + 5, r.top + 9, 'touch'); for (let i = 1; i < 8; i++) g('pointermove', r.left + 5 + i * 20, r.top + 9, 'touch'); g('pointerup', r.left + 150, r.top + 9, 'touch'); await pausa(60); return mie().length") as? Int, 0, "il dito non evidenzia")

        // Il Mac non risponde: le note aspettano sul tablet
        _ = await js(vista, "getSelection().removeAllRanges(); Leggio.bolla.chiudi(); await Leggio.apri('\(prima)')")
        server.spegni()
        uguale(await curl("\(casa)/").stato, 0, "spento, il server non risponde più")
        _ = await js(vista, "scegli('The second paragraph'); Leggio.bolla.azioni.colore(3); await Leggio.salvaTutto()")
        vero(!(try lib.note(prima)).contains { $0["colore"] as? String == "azzurro" }, "a server spento sul Mac non arriva niente")
        await accendi(porta)
        await aspetta(ponte.vista, "document.querySelector('mark.c-azzurro')?.textContent === 'The second paragraph'", "quando il Mac torna le note arrivano da sole")
        // Il Mac ha la nota un attimo prima che al tablet arrivi la conferma.
        await aspetta(vista, "localStorage.getItem('leggio-da-salvare') === '{}'", "sul tablet non resta niente in sospeso")

        // Troppi tentativi, e il codice cambiato
        var ultimo = 0
        for _ in 0..<6 { ultimo = await curl("-H", json, "-H", origine, "-d", #"{"codice":"AAAA-AAAA"}"#, "\(casa)/accedi").stato }
        uguale(ultimo, 429, "dopo cinque codici sbagliati bisogna aspettare")
        uguale(await curl("-H", json, "-H", origine, "-d", #"{"codice":"\#(codice)"}"#, "\(casa)/accedi").stato, 429, "anche con quello giusto")
        uguale(await chiede(#"{"azione":"avvio","cliente":"x"}"#).stato, 200, "chi era già dentro continua")
        try server.codiceDaCapo()
        uguale(await chiede(#"{"azione":"avvio","cliente":"x"}"#).stato, 401, "cambiando il codice chi era dentro esce")
        await aspetta(vista, "document.querySelector('#accesso input')", "e il tablet chiede quello nuovo")

        // Una porta già occupata
        let secondo = Server(archivio: base.appendingPathComponent("altro.json"), file: { _ in nil }) { _, _, _, _ in }
        secondo.accendi(porta: porta)
        for _ in 0..<50 where secondo.attivo { try? await Task.sleep(for: .milliseconds(20)) }
        vero((secondo.stato()["errore"] as? String)?.contains("già usata") == true, "se la porta è occupata si dice")
        secondo.spegni()
        ponte.chiudi()
        for f in [finestra, altra] { f.orderOut(nil) }
    }

    /// Funzioni per le prove. Fuori schermo WebKit ferma requestAnimationFrame: qui lo si sostituisce.
    static let aiuti = """
    window.requestAnimationFrame = f => setTimeout(() => f(performance.now()), 8);
    window.cancelAnimationFrame = clearTimeout;
    const pausa = ms => new Promise(r => setTimeout(r, ms));
    const finche = async c => { for (let i = 0; i < 100 && !c(); i++) await pausa(20); };
    const scegli = frase => {
      const w = document.createTreeWalker(document.querySelector('#testo'), NodeFilter.SHOW_TEXT);
      while (w.nextNode()) {
        const i = w.currentNode.data.indexOf(frase);
        if (i < 0) continue;
        const r = document.createRange();
        r.setStart(w.currentNode, i);
        r.setEnd(w.currentNode, i + frase.length);
        getSelection().removeAllRanges();
        getSelection().addRange(r);
        return Leggio.bolla.apriSelezione();
      }
      throw new Error('Frase non trovata: ' + frase);
    };

    """
}
