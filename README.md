# Leggio

A Mac app for studying from your own notes and comparing papers. It opens Notion exports, PDFs, Word files and more, shows them full screen in columns, and lets you highlight, annotate, translate, edit, and ask Claude about whatever isn't clear. You can also read from a tablet.

![Notes in two columns, with an explanation in the margin](docs/images/en/explain.jpg)

## How it works

| **Select a sentence** and highlight, translate or ask about it | **Get a review sheet**, with a link to each point in your notes |
| --- | --- |
| ![The bar on selected text, with a translation](docs/images/en/translate.jpg) | ![The review sheet of a page](docs/images/en/review.jpg) |

| **Ask for a drawing** and keep it in your notes | **Read on a tablet**, with the same notes |
| --- | --- |
| ![A diagram drawn by Claude inside the notes](docs/images/en/drawing.jpg) | ![The same page on a tablet](docs/images/en/tablet.jpg) |

| **Compare papers** in a table that Claude fills in | **Check the source** of every answer in the PDF |
| --- | --- |
| ![Four papers compared, with the page each answer comes from](docs/images/en/comparison.jpg) | ![The sentence an answer comes from, highlighted in the PDF](docs/images/en/source.jpg) |

**[The guide](docs/guide.md) shows how to use it, step by step.**

## Install

You need macOS 26 or later and the Command Line Tools (`xcode-select --install`). Full Xcode is not required.

```bash
git clone https://github.com/micheleDeca/leggio.git
cd leggio
bash build.sh
```

The script builds the app, runs the tests on made-up notes and puts Leggio in `~/Applications`. Run it again to update: your notes stay where they are.

## Connect Claude

Leggio works without Claude: reading, notes, translation, import and export don't need it. For explanations and edits it runs [Claude Code](https://code.claude.com/docs) on your Mac, **with your own account**.

If you already use Claude Code, there is nothing to set up. Otherwise **Settings → Claude** walks you through it:

1. **Install.** Terminal opens and runs Anthropic's official installer. You see the command before it runs.
2. **Sign in.** Terminal opens your browser on Anthropic's page. If you have a paid Claude plan, choose **Sign in with your subscription**.

You can also sign in with a Console account or use an API key, but those are billed separately, by use, even if you have a subscription. A key is stored in the Mac's Keychain and passed only to Claude Code.

The same page shows which one you are using. **Disconnect** signs Claude Code out on this Mac, in Terminal too, so you can sign in again with another account.

Leggio never sees your password. Claude receives the passage you picked and the part of the page around it, or the whole page if you ask about the whole page. It runs without tools, so it can't open files or change anything on your Mac. What it writes goes into your notes only after you accept it. One switch in Settings turns it all off.

## Bring your notes in

Drag files into the window, or press ⌘O.

| Format | What you get |
| --- | --- |
| Notion (zip) | Pages, subpages, figures, tables, formulas, attached PDFs |
| PDF | Slides or pages side by side, searchable |
| Word `.docx` | Headings, tables, figures, formulas |
| PowerPoint `.pptx` | One section per slide |
| EPUB | One page per chapter |
| Markdown, web pages, Jupyter notebooks | Text, code, formulas, figures |
| CSV, TSV, plain text, images | One page each |
| `.doc`, `.rtf`, `.odt` | Text only: figures and equations are lost, so save as `.docx` first |

From Notion: open the page, `···` → **Export**, format **Markdown & CSV**, with **Include subpages** on.

To update, export and drag again. Highlights and notes stay attached to the text. If you edited the page in Leggio too, the changes are merged, and where both sides changed the same paragraph you find both versions, marked ⚠️.

## What it does

- **Reading.** One scrolling column, or two or three to page through. The map at the bottom shows sections, notes and the time left. Click the time to hide it: it keeps counting.
- **Picking up where you left off.** Leggio reopens on the line you were reading, on the Mac or the tablet. ⌘D sets a bookmark.
- **Notes.** Four highlighters, notes in the margin, and conversations with Claude about a single passage. Drag the edge of the margin to make it wider. Its **Aa** button changes the size and font of the notes.
- **Editing.** Move the mouse over a paragraph, or tap it on a tablet: the pencil changes it, and the buttons below add something, by hand or by asking Claude. You can always go back to the original page.
- **Drawings.** Ask for a picture, a diagram or a chart and Claude draws it below the paragraph. You see it take shape, ask for changes and keep it only if you like it. Drawings are SVG files stored with the page, and they follow it in every export.
- **Review.** One button and Claude reads the whole page and writes a sheet with what to remember. You can first click the headings and sentences that must be in it, and Leggio checks that they are. Every point takes you to where it comes from. If the notes change, Leggio tells you.
- **Folders.** Group courses and projects. Drag items in the sidebar, or use the `···` menu.
- **Formulas.** Recognized even when Notion didn't convert them. Broken ones turn red and can be fixed.
- **Translation.** Done by macOS, offline. Claude can do a more careful version.
- **Export.** PDF, Word with editable equations, web page, Markdown, Anki cards, or a `.leggio` file for another Mac or a classmate. You can export only your notes.

## Papers

Make a folder for your project and press **Add a paper**.

- **Search** everywhere, or only arXiv or Zenodo. You can also paste DOIs and links, even ten at once. If there is an open PDF, Leggio downloads it. Otherwise you get a record with the abstract, and you can attach the PDF later.
- **Comparison.** Claude reads each paper in full and fills in a table: goal, method, data, results, limitations. Ask every paper something else and it becomes a new column. You can correct any cell.
- **Sources you can check.** Each answer quotes a sentence, and Leggio looks for it in the PDF. Click the page number to see it highlighted. If the sentence isn't there, the cell is marked "to check". This confirms that the quote exists, not that the answer is right.
- **Synthesis.** What the papers agree on, where they differ and what is missing. You can turn it into a page with the table and references, then export it to Word.
- **For your thesis.** Copy a BibTeX citation, or export the `.bib` file and the table as `.csv`.

## Shortcuts

| Key | |
| --- | --- |
| `→` `←` or space | Next or previous screen |
| `1` `2` `3` `4` | Highlight the selected text |
| `N` `T` `S` `C` `D` `M` `F` `R` | Note, translate, explain, ask, draw, edit, formula, must be in the review (on the selected text) |
| ⌘D, ⇧⌘D | Set the bookmark, go to it |
| ⌘E, ⌘N | Edit the notes, new page |
| ⇧⌘H | Home: your folders, and the pages you are halfway through |
| ⇧⌘N, ⇧⌘P | New folder, add a paper |
| ⌘O, ⇧⌘E | Import, export |
| ⌘F | Search every page and slide |
| ⌘1, ⌘2, ⌘3 | Outline, margin, review sheet |
| ⇧⌘T | Read from a tablet |
| ⌘, | Settings |

## From a tablet

Press ⇧⌘T, turn the switch on and scan the QR code. The tablet uses its browser (iPadOS 17.5 or Chrome 123 and later) and shares notes, bookmark, translation and Claude with the Mac. A pen highlights and selects while your finger scrolls.

- The Mac has to stay on, with Leggio open, on the same network. Away from home it works through Tailscale.
- Access is off every time the app starts, needs a code, and never answers public addresses.
- On your home network the connection is not encrypted. On public Wi-Fi use the Tailscale address.

## Your data

Everything is in `~/Library/Application Support/Leggio`, as plain Markdown and JSON files. There is no Leggio account and no tracking. Leggio never writes to Notion. What you ask Claude goes to Anthropic through Claude Code.

The only other thing that uses the internet is adding papers, and only when you ask. Your search words, or the title or DOI of a PDF, go to OpenAlex, Crossref, doi.org, arXiv or Zenodo, and the PDF is downloaded from the site that hosts it. None of them needs an account.

## Limits

- The interface is in Italian and English.
- A page with hundreds of formulas can take about half a minute to become a PDF.
- The code and its comments are in Italian.

## Add a language

Copy `Interfaccia/lingue/en.json` to a file named after your language code, such as `fr.json`, and translate the values. Set `@nome` to the language's name and `@codice` to its code. Then add a sample page in `Interfaccia/esempio/<code>/`, named after your translation of "Benvenuto in Leggio". The tests tell you if a string is missing.

## Project files

- `Sorgenti/`: the Mac side. `Libreria` keeps the notes, `Convertitore` reads the other formats, `Fusione` merges edits, `Esporta` writes files, `Fonti` searches the paper catalogues, `Claude` and `Traduttore` do what they say, `Ponte` talks to the interface, `Server` serves the tablet
- `Interfaccia/`: the web page that draws the app, with no build step
- `Interfaccia/lib/`: markdown-it, KaTeX, highlight.js and pdf.js, included so the app works offline, each with its license
- `Prove/`: the tests that `build.sh` runs
- `Strumenti/`: `schermate.sh` retakes the pictures of this page and of the guide, using Claude

To try the app on a separate library: `LEGGIO_DATI=/some/folder ~/Applications/Leggio.app/Contents/MacOS/Leggio`.

## License

[MIT](LICENSE). The libraries in `Interfaccia/lib` keep their own licenses.

Leggio is an independent project, not affiliated with or endorsed by Anthropic or Notion. Claude and Notion belong to their owners.
