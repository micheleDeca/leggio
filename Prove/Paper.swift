// Le prove di cartelle, paper, confronto e ripasso. La rete è finta: nessuna richiesta esce dal Mac.

import AppKit
import WebKit

extension Prove {
    /// Gli indirizzi chiesti, per controllare che cosa uscirebbe.
    final class Uscite: @unchecked Sendable {
        private let chiave = NSLock()
        private var viste: [String] = []
        func segna(_ s: String) { chiave.withLock { viste.append(s) } }
        var tutte: [String] { chiave.withLock { viste } }
    }

    static let opera = """
    {"doi":"https://doi.org/10.1234/Campioni.7","title":"Sampling a <i>very</i> long stream of events","publication_year":2021,"type":"article","cited_by_count":12,
     "authorships":[{"author":{"display_name":"Ada Rossi"}},{"author":{"display_name":"Jan van der Berg"}},{"author":{"display_name":"Li Wei"}}],
     "primary_location":{"source":{"display_name":"Journal of Streams","type":"journal"},"raw_type":"journal-article"},"best_oa_location":{"pdf_url":"https://esempio.org/campioni.pdf"},
     "biblio":{"volume":"4","issue":"2","first_page":"10","last_page":"21"},"abstract_inverted_index":{"We":[0],"sample":[1,3],"and":[2]}}
    """
    static let chiusa = #"{"doi":"https://doi.org/10.1234/chiuso","title":"A closed paper about consistency","publication_year":2019,"authorships":[{"author":{"display_name":"Bo Verdi"}}],"abstract_inverted_index":{"Only":[0],"the":[1],"abstract":[2]}}"#
    static let record = #"{"id":77,"doi":"10.5281/zenodo.77","metadata":{"title":"A dataset of streams","publication_date":"2024-05-01","creators":[{"name":"Neri, Eva"}],"resource_type":{"type":"dataset"},"description":"<p>Forty &amp; more</p>"},"files":[{"key":"dati.csv","links":{"self":"https://zenodo.org/api/records/77/files/dati.csv/content"}}]}"#
    static let voceArxiv = #"<feed xmlns="http://www.w3.org/2005/Atom" xmlns:arxiv="http://arxiv.org/schemas/atom"><entry><id>http://arxiv.org/abs/2101.00001v3</id><title>Streams  on a budget</title><published>2021-01-01T00:00:00Z</published><summary>Short.</summary><author><name>Eva Neri</name></author></entry></feed>"#

    static func cataloghi() throws {
        func oggetto(_ s: String) throws -> [String: Any] { try JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any] ?? [:] }
        let a = Fonti.daAlex(try oggetto(opera))!
        uguale(a.titolo, "Sampling a very long stream of events", "il titolo arriva senza HTML")
        uguale([a.doi, a.dove, a.volume, a.numero, a.pagine, a.genere, a.riassunto], ["10.1234/campioni.7", "Journal of Streams", "4", "2", "10-21", "articolo", "We sample and sample"], "i dati di OpenAlex")
        let z = Fonti.daRecord(try oggetto(record))!
        uguale([z.zenodo, z.genere, z.riassunto, z.allegati?.first, z.pdf], ["77", "dati", "Forty & more", "dati.csv", nil], "i dati di Zenodo")
        let x = Fonti.daArxiv(try XMLDocument(data: Data(voceArxiv.utf8)).rootElement()!.elements(forName: "entry")[0])!
        uguale([x.titolo, x.arxiv, x.pdf, x.genere], ["Streams on a budget", "2101.00001", "https://arxiv.org/pdf/2101.00001", "preprint"], "i dati di arXiv")
        let d = Fonti.daCSL(try oggetto(#"{"title":["Consistency"],"author":[{"family":"Verdi","given":"Bo"}],"issued":{"date-parts":[[2019,3]]},"DOI":"10.48550/ARXIV.1901.00002","type":"posted-content"}"#))!
        uguale([d.autori.first, d.arxiv, d.doi], ["Verdi, Bo", "1901.00002", nil], "un DOI di arXiv vale come codice di arXiv")

        uguale(Fonti.codici(in: "vedi https://doi.org/10.1234/Abc.5, arXiv:2101.00001v2 e (https://zenodo.org/records/77) oppure 10.5281/zenodo.78."),
               [.doi("10.1234/abc.5"), .arxiv("2101.00001"), .zenodo("77"), .zenodo("78")], "DOI e link si riconoscono in mezzo al testo")
        uguale(Fonti.codici(in: "retrieval augmented generation 2024").count, 0, "delle parole normali non sono codici")
        vero(!["http://esempio.org/a.pdf", "https://192.168.1.1/a.pdf", "https://localhost/a.pdf", "https://stampante.local/a.pdf", "file:///etc/hosts", "https://io@esempio.org/a.pdf"].contains(where: Fonti.indirizzoBuono), "si scarica solo da siti veri")
        vero(Fonti.indirizzoBuono("https://esempio.org/a.pdf"), "un sito vero va bene")
        var preprint = a; preprint.doi = nil; preprint.arxiv = "2101.00009"
        vero(a.stessa(preprint) && !a.stessa(z), "preprint e articolo sono lo stesso paper")
    }

    static func cartelle() throws {
        let l = try Libreria(base: base.appendingPathComponent("cartelle"))
        _ = try l.importa(try export("cartelle"))
        let uni = try l.nuovaCartella("Uni", con: [corso]), dentro = try l.nuovaCartella("Primo anno", in: uni)
        uguale(l.pagina(corso)?.genitore, uni, "il corso entra nella cartella")
        uguale(l.pagina(prima)?.genitore, corso, "le sue pagine restano con lui")
        do { try l.sposta([corso, uni], in: dentro); vero(false, "una cartella non può stare dentro sé stessa") } catch { uguale(l.pagina(corso)?.genitore, uni, "uno spostamento sbagliato non cambia niente") }
        do { try l.sposta([prima], in: corso); vero(false, "una pagina non è una cartella") } catch { vero(true, "") }
        do { _ = try l.nuovaCartella("  "); vero(false, "una cartella senza nome") } catch { vero(true, "") }
        _ = try l.importa(try export("cartelle-bis", prima: testoPrima + "\n\nRiga nuova.\n"))
        uguale(l.pagina(corso)?.genitore, uni, "reimportando gli appunti la cartella resta")

        var f = Fonte(titolo: "Un paper [strano] con un titolo lungo", autori: ["Rossi, Ada"], anno: 2021, doi: "10.1/x", riassunto: "Con *segni* strani", allegati: ["dati.csv"])
        f.url = "https://doi.org/10.1/x"
        let p = try l.aggiungiPaper(f, pdf: nil, in: uni)
        vero(l.pagina(p)?.tipo == "nota" && l.markdown(p).contains(#"\*segni\*"#) && l.markdown(p).contains("dati.csv"), "senza PDF resta una scheda con il riassunto")
        uguale(try l.aggiungiPaper(f, pdf: pdf(["Uno"]), in: nil), p, "lo stesso paper non si aggiunge due volte")
        vero(l.pagina(p)?.tipo == "pdf" && l.pagina(p)?.genitore == uni, "quando arriva il PDF la scheda diventa il PDF, dove stava")
        do { try l.allega(Data("<html>".utf8), a: p); vero(false, "una pagina web non è un PDF") } catch { vero(true, "") }

        let cella: [String: Any] = ["testo": "40", "pagina": 2, "passo": "forty", "dubbio": false]
        _ = try l.cambiaConfronto(uni, ["colonne": [["id": "dati1", "nome": "Dati", "domanda": "Quanti?"], ["id": "meto1", "nome": "Metodo", "domanda": "Come?"], ["id": "../x", "nome": "No", "domanda": ""]]])
        _ = try l.cambiaConfronto(uni, ["celle": [p: ["dati1": cella, "../y": cella]]])
        var c = try l.cambiaConfronto(uni, ["celle": [p: ["meto1": cella]]])
        uguale((c["colonne"] as? [Any])?.count, 2, "un identificativo strano non entra")
        uguale((c["celle"] as? [String: [String: Any]])?[p]?.count, 2, "due schermi riempiono la stessa tabella")
        c = try l.cambiaConfronto(uni, ["colonne": [["id": "dati1", "nome": "Dati", "domanda": "Quanti?"]]])
        uguale((c["celle"] as? [String: [String: Any]])?[p]?.keys.sorted(), ["dati1"], "togliendo una colonna se ne vanno le sue caselle")

        let copia = base.appendingPathComponent("copia-cartelle"), z = base.appendingPathComponent("cartelle.leggio")
        try fm.createDirectory(at: copia, withIntermediateDirectories: true)
        try l.esportaCopia(l.conSottopagine([uni]).map(\.id), soloNote: false, in: copia)
        try comprimi(copia, in: z)
        let altra = try Libreria(base: base.appendingPathComponent("cartelle-altra"))
        _ = try altra.importa(z)
        vero(altra.pagina(uni)?.tipo == "cartella" && altra.pagina(corso)?.genitore == uni && altra.pagina(prima)?.genitore == corso, "la copia porta con sé le cartelle")
        vero(altra.fonti()[p]?.doi == "10.1/x" && (altra.confronto(uni)["celle"] as? [String: Any])?.count == 1, "e i dati dei paper e il confronto")

        try l.cambiaNote(prima, cambiate: [["id": "nota1", "nota": "ciao"]], tolte: [])
        let butta = Libreria.butta
        Libreria.butta = { _ in throw CocoaError(.fileWriteNoPermission) }
        do { try l.rimuovi(corso); vero(false, "senza Cestino non si toglie niente") } catch { vero(l.pagina(prima) != nil && l.markdown(prima).contains("Riga nuova.") && (try? l.note(prima).count) == 1, "se il Cestino non risponde, pagine e note tornano al loro posto") }
        Libreria.butta = butta
        try l.rimuovi(uni)
        vero(l.pagina(uni) == nil && l.pagina(corso) != nil && l.pagina(corso)?.genitore == nil && l.pagina(dentro)?.genitore == nil, "togliendo una cartella quello che c'era dentro resta")
    }

    /// Più codici insieme, con risposte che arrivano dopo un po' come da Internet: è qui che l'app si chiudeva da sola, e solo compilata con -O.
    static func codiciInsieme() async throws {
        let risposte = ["https://api.openalex.org/works/doi:10.1234/campioni.7": opera, "https://api.openalex.org/works/doi:10.1234/chiuso": chiusa, "https://zenodo.org/api/records/77": record, "https://export.arxiv.org/api/query": voceArxiv,
                        "https://doi.org/10.1234/chiuso": #"{"title":"A closed paper about consistency","author":[{"family":"Verdi","given":"Bo"}],"issued":{"date-parts":[[2019]]},"DOI":"10.1234/chiuso","type":"article-journal"}"#]
        Fonti.rete = { r in
            let u = r.url!.absoluteString
            try await Task.sleep(for: .milliseconds(Int.random(in: 1...6)))
            let d = risposte.first { u.hasPrefix($0.key) }?.value
            return (Data((d ?? "").utf8), HTTPURLResponse(url: r.url!, statusCode: d == nil ? 404 : 200, httpVersion: nil, headerFields: nil)!)
        }
        let catalogo = Fonti()
        var giuste = 0
        for _ in 0..<20 {
            let r = try await catalogo.cerca("10.1234/Campioni.7 https://zenodo.org/records/77 10.1234/nonesiste https://doi.org/10.1234/chiuso https://esempio.org/a.pdf", dove: "ovunque")
            if r.map(\.anno) == [2021, 2024, 2019, nil], r[2].autori == ["Verdi, Bo"], r[2].riassunto == "Only the abstract" { giuste += 1 }
        }
        uguale(giuste, 20, "più codici incollati insieme si trovano tutti, nell'ordine in cui sono scritti")
        uguale(try await catalogo.cerca("2101.00001 10.1234/chiuso", dove: "ovunque").map(\.titolo), ["Streams on a budget", "A closed paper about consistency"], "anche arXiv e DOI mescolati")
        do { _ = try await catalogo.cerca("10.1234/nonesiste", dove: "ovunque"); vero(false, "un DOI che non esiste dà un errore") } catch { uguale(error.localizedDescription, T("Non trovo questo paper."), "un DOI che non esiste dà un errore") }
    }

    static func paper() async throws {
        let finto = base.appendingPathComponent("finto-paper"), salvati = base.appendingPathComponent("salvati-paper"), uscite = Uscite()
        try fm.createDirectory(at: salvati, withIntermediateDirectories: true)
        setenv("LEGGIO_CLAUDE", try claudeFinto(finto).path, 1)
        setenv("LEGGIO_SALVA", salvati.path, 1)
        let documento = pdf(["Sampling a very long stream of events", "Reservoir sampling keeps a uniform sample", "The end of this long paper"] + (1...12).map { "Page \($0) talks about nodes, copies and samples" })
        let risposte = ["https://api.openalex.org/works?": Data("{\"results\":[\(opera),\(chiusa)]}".utf8), "https://esempio.org/campioni.pdf": documento, "https://zenodo.org/api/records/77": Data(record.utf8)]
        Fonti.rete = { r in
            let u = r.url!.absoluteString
            uscite.segna(u + " " + (r.allHTTPHeaderFields ?? [:]).description)
            let d = risposte.first { u.hasPrefix($0.key) }?.value
            return (d ?? Data(), HTTPURLResponse(url: r.url!, statusCode: d == nil ? 404 : 200, httpVersion: nil, headerFields: nil)!)
        }
        let lib = try Libreria(base: base.appendingPathComponent("paper"))
        _ = try lib.cambiaImpostazioni(["lingua": "it"])
        _ = try lib.importa(try export("paper"))
        let ponte = Ponte(libreria: lib, interfaccia: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Interfaccia"))
        let finestra = NSWindow(contentRect: NSRect(x: -6000, y: 0, width: 1200, height: 760), styleMask: [.borderless], backing: .buffered, defer: false)
        finestra.contentView = ponte.vista
        // La finestra è fuori dallo schermo: senza questo, dopo un po' WebKit fa scattare i timer una volta al secondo.
        ponte.vista.configuration.preferences.setValue(false, forKey: "hiddenPageDOMTimerThrottlingEnabled")
        finestra.orderBack(nil)
        func js(_ codice: String) async -> Any? { await esegui(codice, in: ponte.vista) }
        func aspetta(_ codice: String, _ nome: String) async {
            for _ in 0..<160 {
                if (try? await ponte.vista.callAsyncJavaScript("return !!(\(codice))", arguments: [:], in: nil, contentWorld: .page)) as? Bool == true { return vero(true, nome) }
                try? await Task.sleep(for: .milliseconds(50))
            }
            vero(false, nome)
        }
        func testo(_ codice: String) async -> String { await js("return String(\(codice))") as? String ?? "(niente)" }
        await aspetta("document.body.classList.contains('pronta')", "l'interfaccia si apre")

        // Il ripasso
        _ = await js("await Leggio.apri('\(prima)'); document.querySelector('#cima [data-comando=ripasso]').click()")
        uguale(await testo("document.querySelector('.comincia .primario')?.textContent + '|' + document.querySelector('.comincia .pillola')?.textContent"), "Prepara il ripasso|Scegli prima i punti", "prima di prepararlo si può scegliere che cosa metterci")
        _ = await js("document.querySelector('.comincia .primario').click()")
        await aspetta("document.querySelectorAll('#ripasso .fonte').length === 2", "il ripasso ha un rimando per ogni punto")
        let chiesto = (try? String(contentsOf: finto.appendingPathComponent("domanda"), encoding: .utf8)) ?? ""
        vero(chiesto.contains("[§2]") && chiesto.contains("riga che verrà tolta del tutto"), "Claude riceve tutta la pagina, a pezzi numerati")
        await aspetta("document.querySelector('[data-ripasso=\"\(prima)\"]')", "nella barra c'è il segno del ripasso")
        vero((lib.ripasso(prima)?["testo"] as? String ?? "").contains("Replica"), "il ripasso è salvato")
        _ = await js("document.querySelector('#ripasso .fonte').click(); await pausa(150)")
        vero(await testo("document.querySelector('#ripasso').hidden + document.querySelector('#avviso').textContent").hasPrefix("true"), "un rimando chiude il foglio e porta al testo")
        vero(!(lib.ripasso(prima)?["testo"] as? String ?? "!").contains("!"), "un numero che non corrisponde a nessuna scelta si toglie")

        // Scegliere che cosa non deve mancare: un clic su un titolo o su una frase
        let clicca = "const clicca = (n, dx = 6) => { const r = n.getClientRects()[0]; n.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, clientX: r.left + dx, clientY: r.top + r.height / 2 })); }; const titolo = [...document.querySelectorAll('#testo > :is(h1, h2, h3)')].find(h => h.dataset.b >= 0), frase = [...document.querySelectorAll('#testo > p')].find(p => p.textContent.includes('tolta del tutto'));"
        _ = await js("document.querySelector('#cima [data-comando=ripasso]').click(); await pausa(60); document.querySelector('#ripasso [data-comando=scegliRipasso]').click(); await pausa(60)")
        uguale(await testo("[document.querySelector('#ripasso').hidden, document.querySelector('#scegli').hidden].join()"), "true,false", "«Scegli i punti» torna al testo e cambia la barra in alto")
        uguale(await testo("[...document.querySelectorAll('#scegli > *')].map(n => n.textContent).join('|') + document.querySelector('#scegli').childNodes.length"), "Clicca i titoli e le frasi che non devono mancare||Fine3", "senza scelte la barra dice solo che cosa fare")
        _ = await js("\(clicca) Leggio.lettore.vaiA(titolo, { forza: true, subito: true }); await pausa(80); clicca(titolo); clicca(frase); await pausa(60)")
        uguale(await testo("Leggio.app.segni.filter(s => s.ripasso).map(s => s.ripasso).join()"), "titolo,frase", "un titolo e una frase si scelgono con un clic")
        uguale(await testo("document.querySelector('#scegli .quanti').textContent + '|' + document.querySelector('#scegli .pieno').textContent + '|' + document.querySelector('#conta').textContent"), "2 scelti|Aggiungili al ripasso|", "la barra li conta, e nel margine non compaiono come note")
        _ = await js("\(clicca) clicca(frase); await pausa(60)")
        uguale(await testo("Leggio.app.segni.filter(s => s.ripasso).length + ' ' + document.querySelectorAll('#testo mark.scelto').length"), "1 1", "un altro clic lo toglie")
        _ = await js("\(clicca) clicca(frase); await pausa(60); document.querySelector('#scegli .pieno').click(); await pausa(100); await finche(() => !document.querySelector('#ripasso .attende'))")
        let obbligo = (try? String(contentsOf: finto.appendingPathComponent("domanda"), encoding: .utf8)) ?? ""
        vero(obbligo.contains("<obbligatori>\\n!1 titolo [§") && obbligo.contains("!2 frase [§") && obbligo.contains("che ancora mancano: !1, !2"), "Claude riceve le scelte numerate, e sa quali mancano")
        let foglio = lib.ripasso(prima)?["testo"] as? String ?? ""
        vero(foglio.contains("[§3 !1]") && foglio.contains("## Scelti da te\n- ") && foglio.contains("tolta del tutto. [§") && foglio.hasSuffix("!2]"), "quello che Claude salta lo mette Leggio, con le parole degli appunti")
        uguale((lib.ripasso(prima)?["scelti"] as? [String])?.count, 2, "il foglio ricorda quali scelte contiene")
        uguale(await testo("document.querySelectorAll('#ripasso .tuo').length + ' ' + document.querySelectorAll('#ripasso .stato').length"), "2 0", "nel foglio si vede che cosa hai scelto tu")
        vero(await testo("document.querySelector('#avviso').textContent").contains("saltato un punto"), "e che Claude ne aveva saltato uno")
        _ = await js("Leggio.ripasso.chiudi(); const p = [...document.querySelectorAll('#testo > p')].find(p => p.textContent.includes('tolta del tutto')), r = document.createRange(); r.selectNodeContents(p); getSelection().removeAllRanges(); getSelection().addRange(r); Leggio.bolla.apriSelezione(); await pausa(50)")
        uguale(await testo("document.querySelector('#bolla .breve').getAttribute('aria-pressed')"), "true", "dalla barretta si vede che la frase è già scelta")
        _ = await js("Leggio.bolla.azioni.ripasso(); await pausa(50); Leggio.scegli.accendi(); await Leggio.apri('casa'); await Leggio.salvaTutto()")
        uguale(await testo("document.querySelector('#scegli').hidden"), "true", "cambiando pagina si smette di scegliere")
        uguale(String(data: try lib.segni(prima) ?? Data(), encoding: .utf8)!.components(separatedBy: "\"ripasso\"").count - 1, 1, "le scelte si salvano con le note")

        // Una cartella, scegliendo che cosa metterci
        _ = await js("document.querySelector('#barra [data-comando=nuovaCartella]').click(); await pausa(60); const n = document.querySelector('#scrivi input'); n.value = 'Tesi'; document.querySelector('.da-mettere input').click(); document.querySelector('#scrivi form').requestSubmit()")
        await aspetta("Leggio.app.cartella && document.querySelector('#cartella h1')?.textContent === 'Tesi'", "la cartella si crea e si apre")
        let tesi = await testo("Leggio.app.cartella")
        uguale(lib.pagina(corso)?.genitore, tesi, "il corso scelto è dentro")
        uguale(await testo("document.querySelector('#scaffale .cartella .nome').textContent"), "Tesi", "e si vede nella barra laterale")

        // Cercare e aggiungere
        _ = await js("document.querySelector('#cartella [data-comando=aggiungiPaper]').click(); await pausa(60); const q = document.querySelector('#paper input'); q.value = 'long streams'; q.dispatchEvent(new Event('input')); q.form.requestSubmit()")
        await aspetta("document.querySelectorAll('.trovato-paper').length === 2", "la ricerca trova due paper")
        vero(uscite.tutte.count == 1 && uscite.tutte[0].contains("search=long%20streams") && !uscite.tutte[0].contains("Tesi"), "escono solo le parole cercate")
        uguale(await testo("[...document.querySelectorAll('.trovato-paper button:last-of-type')].at(-1).textContent"), "Aggiungi la scheda", "di un paper chiuso si aggiunge la scheda")
        _ = await js("for (const b of [...document.querySelectorAll('.trovato-paper')].map(a => a.lastElementChild)) b.click()")
        await aspetta("Object.keys(Leggio.app.fonti).length === 2 && document.querySelectorAll('.trovato-paper > .pillola').length === 2", "si aggiungono tutti e due")
        let libero = lib.fonti().first { $0.value.anno == 2021 }?.key ?? "", chiuso = lib.fonti().first { $0.value.anno == 2019 }?.key ?? ""
        vero(lib.pagina(libero)?.tipo == "pdf" && lib.pagina(libero)?.genitore == tesi, "quello libero è un PDF nella cartella")
        uguale(lib.pagina(chiuso)?.tipo, "nota", "quello chiuso è una scheda")
        _ = await js("Leggio.paper.chiudi()")
        vero(await testo("document.querySelector('#cartella').innerText").contains("Rossi, van der Berg, Wei · 2021 · Journal of Streams"), "la cartella dice chi, quando e dove")
        vero(await testo("Leggio.paper.bibtex([{ id: '\(libero)' }])").contains("@article{rossi2021sampling,\n  title = {{Sampling a very long stream of events}},\n  author = {Ada Rossi and Jan van der Berg and Li Wei}"), "la citazione BibTeX")

        // Il confronto
        _ = await js("[...document.querySelectorAll('#cartella .scelta button')][1].click(); await pausa(60); document.querySelector('.invito-tabella .primario').click()")
        await aspetta("document.querySelectorAll('.confronto .dice').length === 10 && !document.querySelector('#cartella .attende')", "la tabella si riempie: due paper per cinque domande")
        let celle = (lib.confronto(tesi)["celle"] as? [String: [String: [String: Any]]]) ?? [:]
        uguale(celle[libero]?.values.filter { $0["pagina"] as? Int == 2 }.count, 1, "la pagina sbagliata da Claude si corregge cercando la frase")
        uguale(celle[libero]?.values.filter { $0["dubbio"] as? Bool == true }.count, 4, "una frase che nel PDF non c'è si segna")
        uguale(celle[chiuso]?.values.filter { $0["pagina"] != nil }.count, 0, "senza PDF non ci sono pagine")
        _ = await js("document.querySelector('.scorre').scrollLeft = 60; document.querySelector('.confronto .fonte-paper').click()")
        await aspetta("Leggio.app.pagina?.id === '\(libero)' && [...document.querySelectorAll('mark.trovato')].map(x => x.textContent).join('').includes('Reservoir sampling')", "dalla casella si arriva alla frase nel PDF")
        vero(await testo("document.querySelector('.foglio').dataset.nome") == "Pagina 1", "in un paper ci sono pagine, non slide")
        _ = await js("document.querySelector('#avviso button').click()")
        await aspetta("Leggio.app.cartella === '\(tesi)' && document.querySelector('.scorre')?.scrollLeft === 60", "si torna alla tabella, dove si era")

        // Una casella corretta a mano resta anche rifacendo la riga
        _ = await js("document.querySelector('.confronto td .scrivi').click(); const c = document.querySelector('.confronto textarea'); c.value = 'Lo dico io'; c.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', metaKey: true })); await finche(() => document.querySelector('.mia')); document.querySelector('.confronto .rifai').click(); await finche(() => document.querySelector('#cartella .attende'))")
        await aspetta("document.querySelectorAll('.confronto .dice').length === 10 && !document.querySelector('#cartella .attende')", "la riga si rifà")
        vero(await testo("document.querySelector('.confronto').innerText").contains("Lo dico io"), "quello che ho scritto io non si tocca")
        _ = await js("const q = document.querySelector('.nuova-domanda input'); q.value = 'Usa dati aperti?'; q.form.requestSubmit()")
        await aspetta("document.querySelectorAll('.confronto thead th').length === 7 && document.querySelectorAll('.confronto .dice').length === 12", "una domanda a tutti diventa una colonna")

        // La sintesi e la pagina
        _ = await js("await finche(() => !document.querySelector('#cartella .attende')); [...document.querySelectorAll('#cartella .scelta button')][2].click(); await pausa(60); document.querySelector('.invito-tabella .primario').click()")
        await aspetta("document.querySelectorAll('.sintesi .fonte-paper').length === 3 && !document.querySelector('#cartella .attende')", "la sintesi ha le sue fonti")
        uguale(await testo("[...document.querySelectorAll('.sintesi .fonte-paper')].map(x => x.textContent).join('|')"), "Verdi 2019, p. 2|p. 2|Rossi e altri 2021", "un autore già nominato non si ripete")
        _ = await js("document.querySelector('.sotto-tabella .primario').click()")
        await aspetta("Leggio.app.pagina?.md?.includes('## Bibliografia')", "la sintesi diventa una pagina")
        let pagina = await testo("Leggio.app.pagina.md")
        vero(pagina.contains("(Verdi 2019, p. 2)") && pagina.contains("| **Verdi 2019** | Lo dico io") && pagina.contains("https://doi.org/10.1234/campioni.7"), "con la tabella e la bibliografia")
        uguale(lib.pagina(await testo("Leggio.app.pagina.id"))?.genitore, tesi, "e sta nella cartella")
        vero(await testo("document.querySelectorAll('#testo table').length") == "1", "la tabella si vede come tabella")

        // Un PDF importato a mano: autori e anno si trovano dal titolo
        try scrivi(documento, "2023.strano-main.7.pdf", in: base.appendingPathComponent("a-mano"))
        try lib.salvaFonte(libero, nil)
        let mano = try lib.importa(base.appendingPathComponent("a-mano/2023.strano-main.7.pdf"), nelCorso: tesi).apri ?? ""
        uguale(lib.pagina(mano)?.genitore, tesi, "un PDF si importa nella cartella")
        _ = await js("location.reload()")
        await aspetta("document.body.classList.contains('pronta') && Object.keys(Leggio.app.fonti).length === 1", "senza dati resta un PDF come gli altri")
        _ = await js("await Leggio.apri('\(tesi)'); await pausa(80); [...document.querySelectorAll('#cartella .scelta button')][0].click(); await pausa(80); [...document.querySelectorAll('.sotto-tabella .pillola')].find(b => b.textContent.includes('(2)')).click()")
        await aspetta("Object.keys(Leggio.app.fonti).length === 3", "dal titolo si trovano autori e anno")
        vero(lib.fonti()[mano]?.anno == 2021 && lib.pagina(mano)?.titolo == "Sampling a very long stream of events", "e il PDF prende il nome del paper")
        try lib.rimuovi(mano)
        _ = await js("location.reload()")
        await aspetta("document.body.classList.contains('pronta') && Object.keys(Leggio.app.fonti).length === 2", "riaprendo c'è ancora tutto")

        // Fuori dall'app
        _ = await js("await Leggio.apri('\(tesi)'); await pausa(80); [...document.querySelectorAll('#cartella .scelta button')][1].click(); await pausa(80); [...document.querySelectorAll('.sotto-tabella .pillola')].at(-1).click(); await pausa(200); [...document.querySelectorAll('#cartella .scelta button')][0].click(); await pausa(80); [...document.querySelectorAll('.sotto-tabella .pillola')].at(-1).click(); await pausa(200)")
        let file = try fm.contentsOfDirectory(at: salvati, includingPropertiesForKeys: nil)
        let csv = try file.first { $0.pathExtension == "csv" }.map { try Data(contentsOf: $0) } ?? Data(), bib = try file.first { $0.pathExtension == "bib" }.map { try String(contentsOf: $0, encoding: .utf8) } ?? ""
        vero(csv.starts(with: [0xEF, 0xBB, 0xBF]) && String(decoding: csv, as: UTF8.self).contains("\"Verdi 2019\";\"A closed paper about consistency\";\"2019\";\"10.1234/chiuso\";\"Lo dico io\""), "la tabella si apre con Excel")
        uguale(bib.components(separatedBy: "@").count - 1, 2, "la bibliografia ha i due paper")
        uguale(await testo("await Leggio.esporta.esporta({ cosa: 'cartella', note: true, formato: 'md' })"), "true", "si esporta tutta la cartella")

        // Togliere la cartella: si chiede prima, perché c'è un confronto
        _ = await js("document.querySelector('#scaffale .cartella .altro').click(); await pausa(60); [...document.querySelectorAll('#menu-voce button')].at(-1).click(); await pausa(80)")
        vero(lib.pagina(tesi) != nil, "con un confronto dentro si chiede prima")
        _ = await js("document.querySelector('#avviso button').click()")
        await aspetta("!Leggio.app.indice.some(p => p.id === '\(tesi)') && Leggio.app.casa", "la cartella si toglie e si torna alla Home")
        vero(lib.pagina(libero) != nil && lib.pagina(corso)?.genitore == nil, "i paper e gli appunti restano")

        // La Home, e dove va una cartella nuova
        _ = await js("await Leggio.apri('\(prima)'); Leggio.app.letture['\(prima)'].qui = { quanto: .4, sezione: 'Replica', quando: Date.now() }; document.querySelector('#cima [data-comando=casa]').click(); await pausa(150)")
        vero(await testo("Leggio.app.casa && !Leggio.app.pagina && document.querySelector('.elenco-cartella .riga-voce [data-pagina]').dataset.pagina") == prima, "il tasto Home mostra per prima la pagina lasciata a metà")
        vero(await testo("[...document.querySelectorAll('.elenco-cartella [data-pagina]')].map(b => b.dataset.pagina).join(' ')").contains(corso), "e quello che sta fuori dalle cartelle")
        let crea = { (nome: String, dove: String) in "document.querySelector('#cartella [data-comando=nuovaCartella]').click(); await pausa(60); const d = document.querySelector('#scrivi .dove select'); if (d && '\(dove)' !== 'qui') { d.value = '\(dove)'; d.dispatchEvent(new Event('change')); } document.querySelector('#scrivi input').value = '\(nome)'; document.querySelector('#scrivi form').requestSubmit(); await finche(() => document.querySelector('#cartella h1')?.textContent === '\(nome)')" }
        _ = await js(crea("Uni", "qui"))
        let uni = await testo("Leggio.app.cartella")
        _ = await js(crea("Primo anno", "qui"))
        let dentro = await testo("Leggio.app.cartella")
        _ = await js(crea("Progetti", ""))
        let fuori = await testo("Leggio.app.cartella")
        vero(lib.pagina(uni) != nil && lib.pagina(uni)?.genitore == nil, "dalla Home una cartella nasce fuori dalle altre")
        uguale(lib.pagina(dentro)?.genitore, uni, "da una cartella aperta nasce lì dentro")
        vero(lib.pagina(fuori) != nil && lib.pagina(fuori)?.genitore == nil, "ma si può scegliere di metterla in Home")
        _ = await js("await Leggio.apri('\(dentro)')")
        uguale(await testo("document.querySelector('.sopra-di-lei').textContent"), "Home›Uni", "sopra il titolo c'è la strada per tornare su")
        _ = await js("document.querySelector('.sopra-di-lei button').click(); await finche(() => Leggio.app.casa); await Leggio.salvaTutto(); location.reload()")
        await aspetta("document.body.classList.contains('pronta') && Leggio.app.casa && !!document.querySelector('.elenco-cartella')", "chiudendo dalla Home si riapre la Home")
        ponte.chiudi()
        finestra.orderOut(nil)
    }
}
