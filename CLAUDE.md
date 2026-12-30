# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

@AGENTS.md

## Commands

Fast loop, a few seconds. There is no XCTest target. `Tests.swift` is one executable of checks that stops at the first failure:

```sh
mkdir -p .build
swiftc Research.swift History.swift Records.swift Citations.swift Tests.swift -o .build/check && .build/check Examples/ClassClosure/report.md
```

Tests have no filter. To run one check alone, compile a scratch `@main` file against the same sources. Run from the repository root, since the tests open `Examples/` by relative path.

| Script | Use |
| --- | --- |
| `scripts/verify.sh` | Full check: tests, PDF proof, journal snapshots, source citations, `node --check`, macOS and iOS Simulator builds. Rewrites `docs/editions.json` from committed history. Logs go to `.build/macOS.log` and `.build/iOS Simulator.log`. |
| `scripts/trial.sh` | Drive the real Mac window: typing, undo, drafts, rename, save. |
| `scripts/trial.sh ios` | The same editing checks in a simulator named Quire Trial. |
| `scripts/trial.sh mutants` | Planted bugs must be caught and planted interference refused. `ios-mutants` does one on iOS. |
| `scripts/check-visual.sh` | Render the document view twice and compare PNG digests. Output in `.build/visual`. |
| `scripts/visual.sh <rev>` | Render an older revision for layout comparison. |
| `scripts/history-bench.sh` | Compare history archive size and speed with e09563f. Run it with nothing else building. |
| `scripts/sources.swift` | Command line for citations: `cite FILE ROW` and `check MANUSCRIPT DIR`. |
| `scripts/compare.sh` | Try the review prompt on Apple's on-device model, plus MLX if `MLX_MODEL` is set. |

Any change to editing, undo, drafts or saving needs a trial on both platforms. The model tests cannot see those bugs.

## Architecture

SwiftUI `DocumentGroup` app for macOS 26 and iOS/iPadOS 26 with no external packages.

**Engine**, which the tests and scripts compile without the interface:

- `Research.swift`: section splitting, CSV and tables, receipts, `Palette` themes, HTML `render` and `Press` (Core Text PDF). The journal and proof scripts compile this file alone, so it must not depend on any other.
- `History.swift`: checkpoints, replay and the encrypted archive.
- `Records.swift`: document identity, draft storage and where history lives.
- `Citations.swift`: row citations and the recheck.

**Interface**: `Quire.swift` holds `Draft` (the file document), `Desk` (the main window and most state), `Reader` (web preview) and the Shortcuts intents. `Editor.swift` is the text editor on both platforms. `UndoSteps.swift`, `AppendPanel.swift`, `SourceViews.swift` and `HistoryInspector.swift` are what their names say.

A new source file has to be added to `Quire.xcodeproj/project.pbxproj` by hand and to the `swiftc` lines in `scripts/` that need it. `visual.sh` and `trial.sh` take every top-level Swift file except `Tests.swift`. `visual.sh` also strips `@main` from `struct Quire` with `sed`, so keep that declaration's wording.

**Document model.** A manuscript is `[String]`, split by `Research.sections` at first-level headings outside fences and YAML front matter. Front matter is `parts[0]`, which is why `firstChapter` can be 1. `Research.join` reassembles the parts on save.

**Undo.** SwiftUI records each change to the document binding on the document's undo manager. All manuscript changes go through `Desk.edit`, which names the step and tags its typing run. `UndoSteps` repeats an undo while the tag matches, then shows the changed chapter. The text views record nothing themselves. A step that points at a view crashes the app once its chapter is closed.

**Identity.** `Records` keeps a random ID in an extended attribute on the file and stores drafts and history under that ID. Some writers drop the attribute. `Records.match` then returns `.uncertain` and the app asks.

**History.** Entries are packed as UTF-8 byte deltas, compressed, padded and sealed with AES-GCM. The header authenticates the document ID, the round count and the salt. `replay(to:omitting:)` drops one checkpoint and stops at overlapping line spans.

**Public notebook.** `docs/` is the GitHub Pages site. `scripts/journal.swift` splits text with the app's own `Research.sections`, `scripts/snapshot.py` runs it over every committed revision of `SESSION.md`, and `docs/reader.js` replays the resulting `editions.json`. A change to section splitting therefore changes the site. Journal chapters cite rows of `docs/journal/data`. Add a new dated file for new measurements and never edit an old one.

## Invariants

- Text round trips are byte exact. Compare with `.utf8.elementsEqual`, because Swift `==` treats canonically equivalent Unicode as equal. CRLF and decomposed characters must survive.
- Styling changes attributes only. Replacing characters loses the caret.
- Parsers that scan Markdown lines skip fenced code through `Research.fenceBoundary`.
- `Research.appending` adds a literal suffix and never rejoins existing chapters.
- A draft leaves storage only after its append succeeds.
- Preview keeps JavaScript off and its data store non-persistent.
- Model review is advisory. Suggestions enter the manuscript only when the author inserts them, and there is no cloud fallback.
- `History.lesson` embeds the text of `Examples/ClassClosure/readers.csv`, and the tests expect `report.md` to split into ten parts. Change the examples, the lesson and the tests together.
- Changing the archive layout means a new `History.magic` value, a way to open existing archives and a fixture made by the old code. `Tests.swift` holds one for version 1.
