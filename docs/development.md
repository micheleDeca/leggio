# Working on Leggio

[Back to the README](../README.md)

## Project files

- `Sorgenti/`: the Mac side. `Libreria` keeps the notes, `Convertitore` reads the other formats, `Fusione` merges edits, `Esporta` writes files, `Fonti` searches the paper catalogues, `Claude` and `Traduttore` do what they say, `Ponte` talks to the interface, `Server` serves the tablet
- `Interfaccia/`: the web page that draws the app, with no build step
- `Interfaccia/lib/`: markdown-it, KaTeX, highlight.js and pdf.js, included so the app works offline, each with its license
- `Prove/`: the tests that `build.sh` runs
- `Strumenti/`: `schermate.sh` retakes the pictures of the README and of the guide, using Claude

To try the app on a separate library: `LEGGIO_DATI=/some/folder ~/Applications/Leggio.app/Contents/MacOS/Leggio`.

## Add a language

Copy `Interfaccia/lingue/en.json` to a file named after your language code, such as `fr.json`, and translate the values. Set `@nome` to the language's name and `@codice` to its code. Then add a sample page in `Interfaccia/esempio/<code>/`, named after your translation of "Benvenuto in Leggio". The tests tell you if a string is missing.
