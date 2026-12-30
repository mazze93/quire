# Quire · Research writing for Mac, iPhone and iPad

[Open the public notebook](https://mazze93.github.io/quire/) · [Read the running journal](docs/journal/SESSION.md) · [Try the Class Closure example](Examples/ClassClosure/report.md)

Replay actual writing sessions, inspect source revisions and edit a disposable copy in the browser. The native app is an early prototype.

Local prototype for macOS 26 and iOS/iPadOS 26 or later. Open Quire.xcodeproj in Xcode and run the Quire scheme. Choose a development team for a physical device. No external packages. The local Mac debug build is ad hoc signed, unsandboxed and intended only for development.

## A first session

1. Duplicate a UTF-8 Markdown file in Finder or Files and open the copy in Quire. DocumentGroup edits in place. The preamble, including YAML, stays editable. Select a chapter in Manuscript. Use the movement controls to rearrange it. Refresh outline after typing or removing first-level headings. Keep a heading at the top of each chapter.
2. Select text and apply Markdown formatting. The source stays visible. Use Evidence for a UTF-8 CSV or TSV with equal-width rows up to 250 KB, or try dropping files on the editor footer. Imported tables append to the section. Choose View tables beside the chapter number to check the values while editing Markdown. The panel recognizes complete Quire pipe tables with a header and divider outside fenced code. Try Measurements in the Class Closure example. File receipts include names, sizes and SHA-256 hashes up to 16 MB per source. Retain the originals separately. Sharing a report shares its imported values and receipts.
3. In triple-backtick blocks label code js, javascript or swift. Inspect code checks JavaScript script syntax without execution. On a Mac with Xcode, SourceKit-LSP lists Swift declarations in a temporary standalone document. No project context, live completions, evaluation or full diagnostics.
4. Review uses Apple Foundation Models when available. Suggestions can be copied or appended. Inspect every citation, number and characterization. Large sections may exceed the model context. There is no cloud fallback.
5. Appearance stores local preferences and one favorite. Use six-digit hex without a leading hash and installed font names. CSS applies to the HTML preview. In Preview, open Appearance to set an independent publication theme. Export PDF uses native Core Text with a cover, contents, chapter bookmarks and a 256-page limit. It uses the palette and typeface, with simple text for Markdown tables. Preview implements a Markdown subset. Complex nested syntax, YAML theme import, citations, card layouts, page references and the original renderer's table of contents still require the editorial generator. CSS is local and does not travel with the Markdown file.
6. In Shortcuts look for Outline Markdown report and Make Markdown evidence table. Both take text and return text.

## Trace a claim

Select prose, then choose Evidence → Cite file for selection. Add an optional row number and choose a source. The resulting footnote records its whole-file digest. Use Evidence → History & receipts to compare another copy. A match confirms byte identity alone. Row references are manual. Keep private source names and data out of public manuscripts.

## Check the build

Use a full clone, Xcode, Python 3 and Node. Run `scripts/verify.sh` for the public fixture, native PDF validation, journal snapshots and both builds. The optional QUIRE_REFERENCE directory requires pdfinfo and is local only. See [research notes](docs/RESEARCH.md) for model trials.


For individual checks use the included example.

```sh
swiftc Research.swift Tests.swift -o /tmp/quireTests
/tmp/quireTests Examples/ClassClosure/report.md
xcodebuild -scheme Quire -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
xcodebuild -scheme Quire -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

The executable tests exercise the source model, CSV, evidence receipts, JavaScript syntax, and Swift language server. They do not interact with the interface. Before relying on the app for original work, test recovery, autosave, undo, accessibility, file provider drops, multiwindow conflicts and the printed output on copies.

## Design priority

The next unit of work is a claim linked to a precise source row. A reimport should show changed values and mark affected passages for review. Keep quotations intact, identify author interpretation separately, and let the author accept or reject each proposed edit. Follow with attributed editing, table-cell editing, citation management, and a shared print layout engine.

## License

Copyright 2026 Mazze LeCzzare Frazer. Quire is free software under [AGPL-3.0-only](LICENSE), without warranty. See [commercial licensing](COMMERCIAL-LICENSE.md) for inquiries about other terms.

## Append only

Use the lock in the toolbar or Shift-Command-L. Earlier chapters remain selectable. Enter text in the draft field and choose Append (Command-Return). The exact text goes after the final character of the manuscript, even if you are reading an earlier chapter. Include any spaces and line breaks you want. Append or clear your draft before leaving the mode. Drafts are held in memory and are lost if you close the window without appending.

This is a per-window editing aid. It does not change the Markdown file format or enforce immutability across document undo, other windows, file revisions or external editors.

## Reproduce the visual review

Run `scripts/check-visual.sh` on macOS to draw the actual document view twice and compare PNG digests. It exercises Folio at 1080 × 700 and 760 × 540 and Tessera at 1080 × 700. The window chrome is excluded. The same OS, fonts and appearance settings are required for pixel comparisons. Run `scripts/visual.sh 08c9585` for the original layout. Results stay in `.build/visual`. To regenerate the Mac icon run `mkdir -p .build/Quire.iconset && swift scripts/Icon.swift && iconutil -c icns .build/Quire.iconset -o Quire.icns`.

For local launch checks, set QUIRE_OPEN_PROOF=1 in the launched process and capture standard output. When a document view appears, Quire prints the byte and section counts if the decoded document matches the file on disk. Restored windows may also produce counts.

### Publication themes

| Folio | Tessera |
| :---: | :---: |
| ![Quire rendered with the Folio theme](docs/media/quire-folio.png) | ![Quire rendered with the Tessera theme](docs/media/quire-tessera.png) |
| Classic editorial layout | Structured, high-contrast grid |

<sub>Generated reproducibly with `./scripts/check-visual.sh --update-readme`.</sub>

## Replay a decision

Choose Evidence → History & receipts → Try example. Select step 03, choose Omit this edit and advance to 04. The earlier conclusion survives alongside the later citation. Restore the reading, omit 02 and advance to 04 to see a missing source warning. Expand Evidence and use the dots to visit recorded steps. Compare the example with [readers.csv](Examples/ClassClosure/readers.csv).

For a saved document, set a unique history passphrase of at least 12 characters and save a named baseline before editing. Keep the passphrase in your password manager. Quire has no recovery key. Reopen the inspector and unlock to compare the whole manuscript and save a new decision. The Markdown document itself stays readable.

Local history in Application Support/Quire/History uses the standardized path hash as its filename. The legacy .json suffix remains for discovery. The binary archive contains an initial revision and UTF-8 differences, compressed and protected by AES-GCM. The versioned header and random salt are authenticated. CommonCrypto derives the key using PBKDF2-HMAC-SHA256 with 600,000 iterations. Deleted passages remain recoverable with the passphrase. Moving a document starts a separate history. Reusing a path can surface an older locked archive.

For an earlier plaintext archive, use **Encrypt existing history** to replace it explicitly. A previous app cannot read the protected archive. Backups may still contain plaintext. Archives load all revisions into memory after unlock. The archive is rewritten on save. Measure with `scripts/history-bench.sh` in a full checkout. It compares synthetic histories against e09563f and times one append after a bulk round trip.

Replay omits one checkpoint at a time. A change spans every line between the common prefix and suffix. Later edits that touch that span may stop replay even if a human could resolve them. An alternate reading never changes the document. Quire checks missing source footnote definitions, but cannot tell whether the remaining prose is true.
