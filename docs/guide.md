# Using Leggio, step by step

[Back to the README](../README.md)

- [Your first page](#your-first-page)
- [Reading](#reading)
- [Working on a passage](#working-on-a-passage)
- [Adding to your notes](#adding-to-your-notes)
- [The chapter map](#the-chapter-map)
- [Reviewing before an exam](#reviewing-before-an-exam)
- [Folders and Home](#folders-and-home)
- [Comparing papers](#comparing-papers)
- [Tablet and phone](#tablet-and-phone)
- [Taking your work elsewhere](#taking-your-work-elsewhere)
- [Settings](#settings)
- [Connecting Claude](#connecting-claude)
- [Formats](#formats)
- [Shortcuts](#shortcuts)

The answers in these pictures were written by Claude. The notes are made up, and the papers are public ones about retrieval-augmented generation.

## Your first page

![The window the first time you open Leggio](images/en/start.jpg)

1. In Notion, open the page of your course. Choose `···` → **Export**, format **Markdown & CSV**, with **Include subpages** on.
2. Drag the zip into the window. PDFs, Word files and [the other formats](#formats) work the same way.
3. No notes at hand? Press **Try a sample page**.

If you change the page in Notion, export it and drag it in again. Your highlights and notes stay where they were. If you edited the page in Leggio too, the changes are merged, and where both sides changed the same paragraph you find both versions, marked ⚠️.

## Reading

![Notes with highlights, in one column](images/en/reading.jpg)

- The three buttons at the top right choose one scrolling column, or two or three to page through with `→`, `←` or space.
- The bar at the bottom is a map of the page. The dots are your notes. Click anywhere on it to go there.
- The time left adapts to your pace. If it makes you anxious, click it and it disappears.
- Leggio reopens on the line you were reading. ⌘D sets a bookmark as well.

## Working on a passage

Select some text and a bar appears.

![The bar that appears on selected text](images/en/select.jpg)

**Translate** works offline. **More accurate** asks Claude instead, and **Keep as a note** saves the translation next to the text.

![A sentence translated into Italian](images/en/translate.jpg)

**Explain** opens the margin and Claude explains that passage, starting from what your page says. Then you can go on: **Simpler**, **An example**, **A drawing**, **Exam question**, or your own question in the field at the bottom.

![An explanation in the margin](images/en/explain.jpg)

At the top of the margin, **All** lists every note on the page and **Take me to the text** brings you to the right spot. **This spot** shows only the note for what you are reading.

If you highlight a lot, press **Hide highlights** above the list: only the passages with a note or an explanation stay there. The colors stay in the text, and the same button brings them back.

To keep an important highlight in the list, give it a **star**. You find it on each highlight in the list, and in the bar on the selected text, next to the colors: there it highlights the sentence and stars it in one click.

### From the margin to your notes

Ask Claude to change your notes, in your own words: "put the drawing in my notes, below the warning", "rewrite this paragraph", "move this to the end of the section". It answers with a card that says what changes and where. Nothing touches your notes until you press the green button.

![Claude proposing to add its drawing to the notes](images/en/propose.jpg)

- **I'll pick where** lets you click another spot.
- **How it is now** compares a rewritten paragraph with the one you have.
- When there are several changes, **Accept all** makes them together.
- **Undo** puts everything back, and the card can be accepted again.

![The drawing, now in the notes](images/en/proposed.jpg)

You don't have to ask. Under every answer, **Put in my notes** lets you click the spot where it should go. With a mouse you can also drag the button, or the drawing itself, into the text.

### How much Claude reads

When you ask about a sentence, Claude gets the sentence, your note, the conversation so far and the section the sentence is in. You can change that each time, right in the bar on the selected text: **Claude reads** this section, one or two before and after, the whole page, or the sections you tick under **Choose…**

The same row is under the field where you ask Claude to add or change text, or to draw. Inside a note, the **Claude reads** button above the question field does the same. It also shows how long each choice is, because more text uses more of your plan.

![Choosing how much of the page Claude reads](images/en/context.jpg)

A choice counts for that note, and the next sentence starts from the usual setting. **Always start from this** makes your choice the usual one. If Claude needs a part it can't see, it says so and a button lets it read the whole page. In a PDF or a slide deck you choose by page or slide instead of by section. The same setting is in **Settings → Claude**.

### Make room

If the margin feels tight, drag its left edge. A double click puts it back. The **Aa** button next to **This spot** changes the size and font of the notes, without touching the page.

## Adding to your notes

Move the mouse over a paragraph, or tap it on a tablet. The pencil changes it, and the buttons below add something after it.

![The pencil and the buttons around a paragraph](images/en/paragraph.jpg)

You can write by hand on the left, or tell Claude what you need in the field below. The right side shows how it will look. Nothing reaches your notes until you press **Put in my notes**.

![A worked example that Claude proposes to add](images/en/add.jpg)

Drawings work the same way. Say what should be in the picture, then ask for changes until it is right.

Every result is kept as a version. If you liked an earlier one more, go back with the arrows next to **Version 2 of 3**, then ask for something else from there or put that one in your notes. Until you quit Leggio, you find the versions again when you open the same drawing or piece of text to change it.

Pick a style first: **Diagram** is the simplest, **With icons** shows people, machines and data as pictures, and **Illustration** draws a richer scene for complex topics and takes longer. If the drawing is already there, choosing another style redraws it. Leggio remembers the last style you used.

![A tree diagram drawn by Claude](images/en/draw.jpg)

The drawing goes below the paragraph and follows the page in every export.

![The drawing inside the notes](images/en/drawing.jpg)

### Broken formulas

Formulas that can't be displayed turn red. Click **Fix with Claude**, check the result and press **Use this one**. You can also correct the LaTeX by hand.

![A broken formula, repaired](images/en/formula.jpg)

## The chapter map

Press **Map** at the top, `M`, or ⌘4. You see every heading of the page on one screen, from the general to the particular, and the map opens where you are reading.

![The map of a chapter, from its blocks to a single heading](images/en/map.jpg)

- Rest the mouse on an entry to see what it contains, and click a heading to go to that point. **Back to the map** brings you back.
- Type to search the headings and their summaries, or move with the arrow keys and press Return.
- On a tablet or phone, the first tap opens an entry. Tap again, or use the button at the top, to go to the text.

At first the map follows the order of your notes. Press **Organize with Claude** and Claude reads the whole page, groups the headings into blocks, works out which ones belong inside others, and sums up each one in a line. Your notes don't change: the map is saved next to them. If Claude skips a heading, Leggio puts it next to the one that comes before it.

Below the map you can say what to change, or start over. If you add headings to your notes later, they appear in the map too, and **Update the map** asks Claude to place them. The map is made from headings, so PDFs don't have one.

## Reviewing before an exam

Press **Review** at the top, or ⌘3.

If some things must be in it, press **Choose points first**. The bar at the top turns green: click a heading to have its whole section covered, or a sentence to keep that one. Another click takes it out.

![Choosing headings and sentences for the review](images/en/choose.jpg)

Then press **Make the review sheet**. Claude reads the whole page and writes a sheet with what to remember, and a green tick marks the points you chose. Leggio checks them: if Claude skips one, it is added at the end in the words of your notes. The small arrow after each point takes you to where your notes say it.

![The review sheet](images/en/review.jpg)

You can make it shorter or more complete, add exam questions, or say what to change. If you choose more points later, **Add them** puts them in without redoing the rest. The sheet is saved with the page. If your notes change, Leggio tells you that it is out of date.

## Folders and Home

The house at the top, or ⇧⌘H, takes you to Home, with your folders and the pages you are halfway through.

![Home](images/en/home.jpg)

**New folder** asks for a name and where to put it. To move something, drag it in the sidebar or use its `···` menu.

![Creating a folder](images/en/folder.jpg)

## Comparing papers

### 1. Collect them

Open a folder and press **Add a paper**. Type some words, or paste DOIs and links, even ten at once.

![Searching for papers](images/en/search.jpg)

**Add** downloads the open PDF. **Add the record** means there isn't one: you get the title, authors and abstract, and you can attach the PDF later with **Add the PDF**. You can also drag in PDFs you already have.

### 2. Fill in the table

Choose **Comparison** at the top right, pick what to compare and press **Set up the table**. Claude reads every paper in full, two at a time.

![The comparison table](images/en/comparison.jpg)

To ask all the papers something else, write it in the field at the bottom: it becomes a new column. You can correct any cell by hand.

### 3. Check the answers

Click a page number. The PDF opens on the sentence the answer comes from.

![The source sentence highlighted in the PDF](images/en/source.jpg)

If Leggio can't find the sentence in the PDF, the cell says **to check**. A sentence that exists doesn't prove that the answer is right, so read it before you cite it.

### 4. Write the synthesis

**Synthesis** says what the papers agree on, where they differ and what is missing, with a page number for its claims.

![The synthesis](images/en/synthesis.jpg)

**Turn it into a page** adds the table and the references. From there you can edit it and export it to Word. The folder also exports a `.bib` file and the table as `.csv`.

## Tablet and phone

![The same notes on a tablet](images/en/tablet.jpg)

1. On the Mac press ⇧⌘T and turn the switch on.
2. Scan the QR code with the tablet. It opens in the browser, with nothing to install.
3. Use your finger to scroll. Hold on a word to select it, or use a pen to highlight directly.

Whatever you do on one side shows up on the other. The browser must be recent: iPadOS 17.5, or Chrome 123 and later.

- The Mac has to stay on, with Leggio open, on the same network. Away from home it works through Tailscale.
- Access is off every time the app starts, needs a code, and never answers public addresses.
- On your home network the connection is not encrypted. On public Wi-Fi use the Tailscale address.

<p>
  <img src="images/en/phone.jpg" width="270" alt="Notes on a phone">
  <img src="images/en/phone-note.jpg" width="270" alt="An explanation on a phone">
</p>

## Taking your work elsewhere

Press ⇧⌘E. You can export a page, a folder or the whole library, with your notes, without them, or only the notes.

![The export window](images/en/export.jpg)

**Anki** turns each note into a card. A **Leggio** file moves everything to another Mac, or to a classmate.

## Settings

Press ⌘, to choose the language, the look, the translation languages and the Claude model, or to connect your account.

Under **Claude** you can see whether your questions go to your subscription or are billed by use. **Disconnect** signs you out, so you can come back in with another account.

![Settings](images/en/settings.jpg)

## Connecting Claude

Leggio runs [Claude Code](https://code.claude.com/docs) on your Mac, with your own account. If you already use it, there is nothing to set up. Otherwise **Settings → Claude** walks you through it:

1. **Install.** Terminal opens and runs Anthropic's official installer. You see the command before it runs.
2. **Sign in.** Terminal opens your browser on Anthropic's page. If you have a paid Claude plan, choose **Sign in with your subscription**.

You can also sign in with a Console account or use an API key, but those are billed separately, by use, even if you have a subscription. A key is stored in the Mac's Keychain and passed only to Claude Code. Leggio never sees your password.

**Disconnect** signs Claude Code out on this Mac, in Terminal too.

## Formats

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

## Shortcuts

| Key | |
| --- | --- |
| `→` `←` or space | Next or previous screen |
| `1` `2` `3` `4` | Highlight the selected text |
| `I` | Highlight it with a star: important |
| `N` `T` `S` `C` `D` `M` `F` `R` | Note, translate, explain, ask, draw, edit, formula, must be in the review (on the selected text) |
| ⌘D, ⇧⌘D | Set the bookmark, go to it |
| ⌘E, ⌘N | Edit the notes, new page |
| ⇧⌘H | Home: your folders, and the pages you are halfway through |
| ⇧⌘N, ⇧⌘P | New folder, add a paper |
| ⌘O, ⇧⌘E | Import, export |
| ⌘F | Search every page and slide |
| ⌘1, ⌘2, ⌘3, ⌘4 | Outline, margin, review sheet, chapter map |
| `M` | Chapter map (with no text selected) |
| ⇧⌘T | Read from a tablet |
| ⌘, | Settings |
