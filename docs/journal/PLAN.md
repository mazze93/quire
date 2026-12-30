# Build Quire in public

Develop a native research editor for Mac, iPhone and iPad. Let readers inspect the journal with the same document engine used to write it. Keep each checkpoint reproducible from a fresh clone.

## Scope

Work in mazze93/quire only. Preserve Quire.swift, Research.swift, Tests.swift, Info.plist and Quire.xcodeproj/project.pbxproj as the starting point. Add source modules, scripts, examples, docs/journal, research notes, licensing, tests and build configuration here. The local Class Closure reference pair is read-only and excluded from publication.

## Order

1. Preserve the prototype and establish rights and recovery records.
2. Study Stratum, Zed and local model APIs. Build a reproducible public journal and example.
3. Improve native writing, evidence inspection and print navigation through real documents.
4. Measure publication fidelity and local model quality before promising either.

## Version 0.2 · A claim you can follow

A writer selects a sentence, cites one row and later learns whether that row still says the same thing.

Builds report 0.2 while this is in progress, because they write a new history format. It ships when each of these holds.

1. Drafts and history survive a closed window, a rename and a move.
2. A changed row flags the sentence that cites it. An unrelated change does not.
3. One undo returns one stretch of typing, in the right chapter, on Mac and iPhone.
4. This journal cites its own measurements, and `scripts/verify.sh` fails when one goes stale.
5. A signed build passes the same editing checks on a physical iPhone.

Themes, model review and new document formats wait until then.
