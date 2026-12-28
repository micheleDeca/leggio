# Leggio

**A Mac app for studying from your own notes, with Claude beside the text.**

Open your Notion pages, PDFs and Word files full screen. Highlight them, ask about any sentence, see a whole chapter as a map, get a review sheet before the exam, and compare papers for your thesis. It uses the Claude subscription you already have: no API key needed.

![Notes with highlights, and Claude explaining one sentence in the margin](docs/images/en/explain.jpg)

**What you can do**

- [Work on any sentence](#work-on-any-sentence): highlight, note, translate, explain, ask
- [Change your notes from the conversation](#change-your-notes-from-the-conversation)
- [See a chapter as a map](#see-a-chapter-as-a-map) and jump to any point
- [Get a review sheet](#get-a-review-sheet) with the points you can't miss
- [Add text and drawings](#add-text-and-drawings) to your notes with Claude
- [Fix broken formulas](#fix-broken-formulas)
- [Compare papers](#compare-papers) and check every answer in the PDF
- [Read on a tablet or phone](#read-on-a-tablet-or-phone), with a pen too
- [Import and export](#import-and-export) almost anything

**[Install it](#install)** or read **[the guide](docs/guide.md)**, step by step.

## Work on any sentence

Select it and choose what to do. Translation works offline. **Explain** and **Ask** open a conversation in the margin that stays attached to that sentence, so you find it again when you come back.

![The bar on a selected sentence, with its translation](docs/images/en/translate.jpg)

## Change your notes from the conversation

Tell Claude what to do with your notes: "put this drawing below the warning", "rewrite this paragraph", "move it further down". It shows you the change, and nothing happens until you accept it.

![Claude proposing to add its drawing to the notes](docs/images/en/propose.jpg)

You can also drag an answer or a drawing from the margin straight into the text, and choose how much of the page Claude reads: one section, a few, or all of it.

## See a chapter as a map

Every heading of the page on one screen. Claude reads the chapter, groups the headings into blocks, works out what belongs inside what, and sums up each one in a line. Click a heading and you are there.

![The map of a chapter, from its blocks to a single heading](docs/images/en/map.jpg)

The map opens where you are reading. Your notes don't change, and it works without Claude too, in the order of your notes.

## Get a review sheet

Click the headings and sentences that must be in it.

![Choosing headings and sentences for the review](docs/images/en/choose.jpg)

Claude reads the whole page and writes the sheet. A green tick marks what you chose, and Leggio checks that nothing you chose is missing. The small arrows take you back to that point in your notes.

![The review sheet](docs/images/en/review.jpg)

## Add text and drawings

Point at a paragraph to change it or add something below, by hand or with Claude: a worked example, exam questions, a diagram, or a richer illustration with icons. You see it first, you can go back to an earlier version, and it goes into your notes only if you accept it.

![A diagram drawn by Claude inside the notes](docs/images/en/drawing.jpg)

## Fix broken formulas

Leggio finds formulas even when Notion didn't convert them. The ones that can't be displayed turn red, and Claude can repair them.

![A broken formula, repaired](docs/images/en/formula.jpg)

## Compare papers

Search OpenAlex, arXiv and Zenodo, or paste DOIs. Leggio downloads the open PDFs, and Claude reads each one in full and fills in a table. Ask all the papers something else and it becomes a new column.

![Papers compared in a table, with the page each answer comes from](docs/images/en/comparison.jpg)

Click a page number to see the sentence the answer comes from. If Leggio can't find it in the PDF, the answer is marked "to check".

![The sentence an answer comes from, highlighted in the PDF](docs/images/en/source.jpg)

Then get a synthesis of what the papers agree on and where they differ, and export it to Word with the references and a `.bib` file.

## Read on a tablet or phone

Scan a QR code and your notes open in the browser, with nothing to install. A pen highlights while your finger scrolls, and everything you do shows up on the Mac.

![The same notes on a tablet](docs/images/en/tablet.jpg)

## Import and export

| In | Out |
| --- | --- |
| Notion, PDF, Word, PowerPoint, EPUB, Markdown, web pages, Jupyter, CSV, text, images | PDF, Word with editable equations, web page, Markdown, Anki cards, a file for another Mac |

If you change a page in Notion, export it and drag it in again: highlights and notes stay attached to the text. [All the formats](docs/guide.md#formats).

## And also

- It reopens on the line you were reading, on the Mac or the tablet.
- It shows how much time is left on a page. Click it to hide it.
- One scrolling column, or two or three to page through. Light and dark.
- Folders for courses and projects, and search in every page and PDF.
- [Keyboard shortcuts](docs/guide.md#shortcuts) for almost everything.

## Install

You need macOS 26 or later and the Command Line Tools (`xcode-select --install`). Full Xcode is not required.

```bash
git clone https://github.com/micheleDeca/leggio.git
cd leggio
bash build.sh
```

The script builds the app, runs the tests on made-up notes and puts Leggio in `~/Applications`. Run it again to update: your notes stay where they are.

## Connect Claude

Reading, notes, translation, import and export work without Claude. For the rest, Leggio runs [Claude Code](https://code.claude.com/docs) on your Mac, **with your own account**. If you already use Claude Code there is nothing to set up. Otherwise **Settings → Claude** helps you install it and sign in: with a paid Claude plan, choose **Sign in with your subscription**. [More about accounts](docs/guide.md#connecting-claude).

## Your data

- Everything stays on your Mac, in `~/Library/Application Support/Leggio`, as plain Markdown and JSON files. There is no Leggio account and no tracking.
- What you ask Claude goes to Anthropic through Claude Code: the passage you picked and as much of the page as you choose, by default its section, or the whole page if you ask about the whole page. It runs without tools, so it can't open files or change anything on your Mac. One switch in Settings turns it off.
- Adding papers uses the internet only when you ask. Your search words, or the title or DOI of a PDF, go to OpenAlex, Crossref, doi.org, arXiv or Zenodo, and the PDF is downloaded from the site that hosts it.
- Leggio never writes to Notion.

## Limits

- The interface is in Italian and English. [You can add a language](docs/development.md#add-a-language).
- A page with hundreds of formulas can take about half a minute to become a PDF.
- The code and its comments are in Italian. [How the project is organized](docs/development.md).

## License

[MIT](LICENSE). The libraries in `Interfaccia/lib` keep their own licenses.

Leggio is an independent project, not affiliated with or endorsed by Anthropic or Notion. Claude and Notion belong to their owners.
