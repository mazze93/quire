# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

@AGENTS.md

## Commands

Fast loop, a few seconds. There is no XCTest target. `Tests.swift` is one executable of `precondition` checks that stops at the first failure:

```sh
mkdir -p .build
swiftc Research.swift Tests.swift -o .build/check && .build/check Examples/ClassClosure/report.md
```

Tests have no filter. To run one check alone, compile a scratch `@main` file against `Research.swift` the same way. Run from the repository root, since the tests open `Examples/` by relative path.

Full check: `scripts/verify.sh` runs the tests, PDF proof, journal snapshots, `node --check` and Debug builds for macOS and iOS Simulator. It rewrites `docs/editions.json` from committed history, so look at `git status` afterwards. Xcode logs go to `.build/macOS.log` and `.build/iOS Simulator.log`.

One platform build:

```sh
xcodebuild -scheme Quire -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

| Script | Use |
| --- | --- |
| `scripts/check-visual.sh` | Render the document view twice and compare PNG digests. Output in `.build/visual`. |
| `scripts/visual.sh <rev>` | Render an older revision for layout comparison. |
| `scripts/history-bench.sh` | Compare history archive size and speed with e09563f. |
| `scripts/compare.sh` | Try the review prompt on Apple's on-device model, plus MLX if `MLX_MODEL` is set. |

## Architecture

SwiftUI `DocumentGroup` app for macOS 26 and iOS/iPadOS 26 with no external packages. The app target compiles two files:

- `Research.swift` is the engine: section splitting, CSV and tables, receipts, `Palette` themes, HTML `render`, `Press` (Core Text PDF) and `History`. The tests and most scripts compile it without `Quire.swift`, so it must never depend on that file.
- `Quire.swift` is the interface: `Draft` (the file document), `Desk` (the main window and most state), `ManuscriptView`, `Reader` (web preview), `HistoryInspector` and the Shortcuts intents.

A new source file has to be added to `Quire.xcodeproj/project.pbxproj` by hand and to every `swiftc` line in `scripts/` that needs it. `scripts/visual.sh` also copies the two files by name and strips `@main` from `struct Quire` with `sed`, so keep that declaration's wording.

**Document model.** A manuscript is `[String]`, split by `Research.sections` at first-level headings outside fences and YAML front matter. Front matter is `parts[0]`, which is why `firstChapter` can be 1. `Research.join` reassembles the parts on save.

**Two editors.** macOS uses `ManuscriptView`, an `NSTextView` that owns selection, input and undo. iOS uses SwiftUI attributed text with `Palette.restyle`. The split fixed a caret drift bug on the Mac that the model tests missed. Editor changes need both `#if os(macOS)` branches checked, and real typing in the app.

**History.** Opt-in checkpoints live in Application Support, keyed by a hash of the document path, outside the Markdown file. Entries are packed as UTF-8 byte deltas, compressed, then sealed with AES-GCM. `replay(to:omitting:)` drops one checkpoint and stops at overlapping line spans.

**Public notebook.** `docs/` is the GitHub Pages site. `scripts/journal.swift` splits text with the app's own `Research.sections`, `scripts/snapshot.py` runs it over every committed revision of `SESSION.md`, and `docs/reader.js` replays the resulting `editions.json`. A change to section splitting therefore changes the site.

## Invariants

- Text round trips are byte exact. Compare with `.utf8.elementsEqual`, because Swift `==` treats canonically equivalent Unicode as equal. CRLF and decomposed characters must survive.
- Styling changes attributes only. Replacing characters loses the caret.
- Parsers that scan Markdown lines skip fenced code through `Research.fenceBoundary`.
- `Research.appending` adds a literal suffix and never rejoins existing chapters.
- Preview keeps JavaScript off and its data store non-persistent. `checkJS` checks syntax and never runs the code.
- Model review is advisory. Suggestions enter the manuscript only when the author inserts them, and there is no cloud fallback.
- `History.lesson` embeds the text of `Examples/ClassClosure/readers.csv`, and the tests expect `report.md` to split into ten parts. Change the examples, the lesson and the tests together.
- Changing the archive layout means a new `History.magic` value and a way to open existing archives.
