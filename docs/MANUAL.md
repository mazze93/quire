# Quire manual

## Write

Quire opens a UTF-8 Markdown file and edits it in place. Each first-level heading starts a chapter. YAML front matter stays editable under Report settings. The outline lists second-level headings under the open chapter. Refresh the outline after adding or removing a first-level heading.

Undo follows the document. One undo removes one stretch of typing and moves to the chapter it changed.

## Append only

Use the lock in the toolbar or Shift-Command-L. Earlier chapters can be read and selected. Type in the draft field and choose Append (Command-Return). The exact text goes after the last character of the manuscript.

The draft is saved as you type. It returns after a closed window, a rename or a move. Undo append, or Command-Z while the field is empty, takes the last addition back. This mode is an editing aid. It does not lock the file against other windows or apps.

## Cite a row

Select prose and choose **Evidence → Cite a source for selection…**. Quire lists the rows of a UTF-8 CSV or TSV up to 250 KB. The header counts as row 1. The footnote records the row's values and the SHA-256 of the whole file. Any other file up to 16 MB can be cited as a whole.

**Evidence → Check a changed source…** compares a new copy with every row cited from it.

| Finding | Meaning |
| --- | --- |
| Same | The cited values are still on the cited row. |
| Moved | The values are intact on another row. |
| Changed | The row now holds other values. Both are shown. |
| Missing | No single row can be identified. Quire does not guess. |

Leading columns name a row. Quire uses as many as it takes to find exactly one.

Updating a footnote records the new values. Your sentence stays as written. A matching row confirms the data and says nothing about whether the sentence interprets it correctly.

The same check runs from a terminal:

```sh
swiftc Research.swift History.swift Citations.swift scripts/sources.swift -o .build/sources
.build/sources check docs/journal/SESSION.md docs/journal/data
```

Footnotes travel with the Markdown. Keep private file names and values out of public manuscripts.

## Tables

**Evidence → Import evidence tables…** adds a CSV or TSV to the section as a Markdown table with a receipt. View tables shows the chapter's tables beside the source.

## History

Choose **Evidence → History & receipts…**. Try example needs no document. For your own, set a passphrase of at least 12 characters and save a named baseline. Keep the passphrase in a password manager. Quire cannot recover it.

Omit one checkpoint to read the manuscript as if that edit had not happened. Replay stops when a later edit touches the same lines. An alternate reading never changes the document.

## Where Quire keeps things

The file carries a random ID in the extended attribute `com.mazzeleczzare.quire.id`. Records sit under `Application Support/Quire/Documents`, in a folder named after that ID.

| File | Contents | Protection |
| --- | --- | --- |
| `place.json` | The path where the document was last seen | Readable by your account |
| `draft.json` | Unfinished append text | Readable by your account |
| `history.quire` | Checkpoints and reasons | Encrypted with your passphrase |

Some editors and services drop extended attributes when they rewrite a file. Quire then asks whether it is the same document. A duplicate starts its own records.

History archives use AES-GCM with a key from PBKDF2-HMAC-SHA512 at 1,000,000 rounds. The document ID, round count and salt are authenticated. The payload is compressed and padded to 4,096-byte blocks, so the file size still gives a rough idea of its length. Deleted passages can be read by anyone with the passphrase. Quire cannot tell when someone puts back an older copy of the archive. Backups may hold earlier plaintext history.

Archives from version 0.1 move to this format the first time you unlock them. Quire reads the new file back before it removes the old one. Version 0.1 cannot open the result.

## Export

Export PDF draws a cover, contents, chapters and tables with repeated header rows. It keeps bookmarks for chapters and subsections and stops at 256 pages. Preview shows a subset of Markdown. Complex nested syntax and page references are not supported. Appearance settings are local and do not travel with the file.

## Review

Review uses Apple's on-device model when it is available. It can overstate what a passage supports, so check each number and citation. There is no cloud fallback.

## Shortcuts

Outline Markdown report and Make Markdown evidence table take text and return text.

## Check the work

| Command | What it covers |
| --- | --- |
| `scripts/verify.sh` | Model tests, PDF, journal snapshots, source citations, Mac and iOS builds |
| `scripts/trial.sh` | Typing, undo, drafts, rename and save in the running Mac app |
| `scripts/trial.sh ios` | The same editing checks in an iPhone simulator |
| `scripts/trial.sh mutants` | Known bugs the trial must catch and interference it must refuse to judge |
| `scripts/check-visual.sh` | Two native renders of each view, compared byte for byte |
| `scripts/history-bench.sh` | Archive size and speed against e09563f |

No trial has run on a physical device. Accessibility, file provider drops and conflicts between windows are untested.
