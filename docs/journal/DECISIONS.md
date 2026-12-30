# Decisions

2026-12-14 · **Preserve the prototype** · The directory contained an Xcode project and three Swift files. Git found no repository and GitHub returned 404 for mazze93/quire. Start a new main history. If earlier history appears, reconcile it on a separate branch.

2026-12-14 · **Public code, private originals** · The author chose AGPL version 3 and a separate commercial path. Use AGPL-3.0-only for the public grant. The reference manuscript identifies itself as a local working record. Publish an independently written teaching case and keep reference checks local. Any later release of the originals requires separate review. Future licensing changes cannot recall grants already made.

2026-12-14 · **Keep review advisory** · Both local models asserted more than the input justified. Retain the original and require explicit insertion. Reconsider automation only after a labeled study with retained negative cases.

2026-12-14 · **Bound pagination** · The unattended WebKit operation generated thousands of page objects on a short sample. Replace it with Core Text and Core Graphics. A first PDFKit serialization also lost the outline. Embed destinations through CGPDFContextSetOutline and reopen with PDFKit. Reconsider only with a bounded regression case.

2026-12-14 · **Use portable footnotes** · A selected assertion can carry a UUID reference to a filename, optional author-entered row and SHA-256 of the entire file. Recheck by selecting the file again. Row accuracy remains a manual judgment. Add a versioned sidecar if per-row tracking requires it.

2026-12-14 · **Preserve selection during styling** · Retain the editor's incoming attributed value and update its attributes with selection tracking. Revisit the approach if device testing shows composition or undo regressions.

2026-12-14 · **Separate composing from appending** · Keep ordinary inline editing as the default. A read-only manuscript and draft field let the writer correct a new entry before adding it. Revisit direct tail typing if device testing shows the explicit Append action interrupts writing.

2026-12-16 · **Let AppKit own Mac text input** · The model test passed while separate keystrokes moved to later lines in the running editor. Use NSTextView for Mac selection and apply styles to storage attributes. Retain SwiftUI on iOS until device observations justify changing it. Reconsider a shared view when it passes the same typing and save check.

2026-12-17 · **Open on the writing** · Keep the metadata in the document but select the first chapter initially. Use fixed native renders to compare layout changes. Revisit the initial selection if per-document reading positions are saved.

2026-12-19 · **Keep table proofs separate from text input** · Preserve the native editor and its selection while allowing a live reading of the chapter’s tables. Hide the panel to reclaim space. Revisit inline cells after selection and undo tests on both platforms.

2026-12-19 · **Save decisions deliberately** · Use opt-in local snapshots so the writer chooses what to retain and supplies the reason. Keep alternate readings read-only. Stop at overlapping line spans. Revisit path identity, deletion controls and multi-span replay before relying on long-lived archives. The manuscript can be opened independently of the history.

2026-12-21 · **Protect checkpoint archives** · Keep the manuscript portable. Encrypt decision labels and revision differences together with a passphrase held for the inspector session. An explicit conversion replaces a legacy archive. Older builds cannot reopen it. Preserve an independent recovery copy before migration if rollback is required. Revisit path identity and background storage before scaling up.

2026-12-30 · **Identify a document by its file** · Drafts and history were keyed to the path, so a rename lost both. Store a random ID in the extended attribute `com.mazzeleczzare.quire.id` and remember the last path beside the records. A native save, copy and move kept the attribute in a probe. A foreign atomic rewrite dropped it, so Quire asks before it reconnects. The path sits in a file only your account can read. To reverse, key the records by path again and move the folders.

2026-12-30 · **Keep append drafts on disk** · Save the draft as it is typed and drop it only after the append succeeds. It is plain text, like the manuscript. To reverse, stop calling `Records.keep`.

2026-12-30 · **Bind history to its document** · Archives use PBKDF2-HMAC-SHA512 at 1,000,000 rounds, authenticate the document ID with the header and pad the payload. Unlocking took about 0.3 seconds in a probe on one Mac. An archive cannot be opened under another document's ID. Putting back an older archive of the same document goes unnoticed, since Quire keeps no trusted counter. Earlier archives upgrade on unlock, after a read-back. To reverse, export the text of each checkpoint first, because version 0.1 cannot open the new format.

2026-12-30 · **Record the row, not a row number** · A citation holds the cited values and the digest of the file. That lets a recheck tell a moved row from a changed one. It supersedes the manual row number from 14 December. Old footnotes stay readable and report no recorded values.

2026-12-30 · **Give undo to the document** · The Mac editor recorded steps that pointed at a view. Undoing one after leaving the chapter crashed the app. The iPhone editor kept a second stack that stopped at the chapter. Both editors now record nothing and pass undo to the document. This also replaces the SwiftUI editor kept on iOS since 16 December. To reverse, restore the editor from 8557186.

2026-12-30 · **Remove code inspection** · The JavaScript and Swift checks served no step in the path from a claim to its source. To reverse, restore them from abc3087.

2026-12-30 · **Hold themes and model review** · Keep both as they are until version 0.2 ships. Fix defects only.

2026-12-30 · **Leave retrieval out** · Checkpoint 04 asked for a retrieval benchmark, but the app has no retrieval. Drop the item. Reopen it with a design that needs it.

2026-12-30 · **Make the trial vouch for itself** · Four harness faults looked like product bugs in one session. A trial now stamps its build and log, runs in a new folder and reports INCONCLUSIVE when it cannot vouch for the run. Planted bugs must be caught and planted interference must be refused.
