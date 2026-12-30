# Quire · Research writing for Mac, iPhone and iPad

[Open the public notebook](https://mazze93.github.io/quire/) · [Read the running journal](docs/journal/SESSION.md) · [Try the Class Closure example](Examples/ClassClosure/report.md) · [Manual](docs/MANUAL.md)

Quire edits plain Markdown and ties a sentence to the exact row of data behind it. When the data changes, Quire shows which sentences to read again.

The app is an early prototype for macOS 26 and iOS/iPadOS 26 or later. Work on copies.

## Follow one claim

1. Duplicate `Examples/ClassClosure` and open the copy of `report.md` in Quire.
2. Select a sentence, then choose **Evidence → Cite a source for selection…** and pick a row of `readers.csv`. Quire adds a footnote with the row's values and the file's SHA-256.
3. Change that row in the CSV.
4. Choose **Evidence → Check a changed source…** and pick the file again. Quire lists each affected passage with the old and new values. You decide whether the sentence still holds.

## What is safe to rely on

- The document stays ordinary UTF-8 Markdown. Quire keeps every byte you did not edit.
- An unfinished append draft survives a closed window, a rename and a move.
- Decision history is optional, encrypted with your passphrase and stored outside the document. There is no recovery key.
- Preview runs no scripts. Model review stays on the device and changes nothing until you insert a suggestion.

## Publication themes

| Folio | Tessera |
| :---: | :---: |
| ![Quire rendered with the Folio theme](docs/media/quire-folio.png) | ![Quire rendered with the Tessera theme](docs/media/quire-tessera.png) |
| Classic editorial layout | Structured, high-contrast grid |

<sub>Generated reproducibly with `./scripts/check-visual.sh --update-readme`.</sub>

## Build it

Open `Quire.xcodeproj` in Xcode and run the Quire scheme. There are no external packages. Choose a development team for a physical device.

```sh
scripts/verify.sh   # tests, PDF, journal, source citations and both builds
scripts/trial.sh    # type, undo, draft, rename and save in the real Mac app
```

Use a full clone with Xcode, Python 3 and Node. The [manual](docs/MANUAL.md) covers each feature, storage and the remaining checks. [Research notes](docs/RESEARCH.md) describe the model trials.

## License

Copyright 2026 Mazze LeCzzare Frazer. Quire is free software under [AGPL-3.0-only](LICENSE), without warranty. See [commercial licensing](COMMERCIAL-LICENSE.md) for inquiries about other terms.
