# A notebook that tests its editor

On 14 December 2026 we started with a question. Can a reader follow a claim in this development log back to the observation that justified it?

The first test is deliberately ordinary. Open this document, change a sentence in one chapter, and check that every other chapter survives. A writer should be able to trust that operation long before trusting a generated revision.

# Baseline

The prototype edits UTF-8 Markdown on Apple platforms. It splits a manuscript at first-level headings, turns delimited files into tables and offers local review. Its preview and its outline use separate parsers. That gives us a concrete question for the next experiment. Do they agree on where a chapter begins?
# Two local models, one unsupported inference

On 14 December 2026 we asked two local models to interpret the same measurement. Both readers counted two chapters. Nobody supplied the true count.

| Model | Phrase in its answer | Editorial decision |
| --- | --- | --- |
| Apple Foundation Models | establishes a discrepancy | Reject |
| Qwen3 8B 4-bit via MLX | incorrectly list two chapters | Reject |

Agreement is observed. Accuracy remains unknown. Both answers went beyond the evidence in different ways. This is one prompt and one run per model. It tells us nothing about their relative reliability across manuscripts.

For Quire, the practical lesson is to show the source beside the suggestion and leave acceptance with the writer. The prompt and generation settings live in scripts/compare.sh and scripts/review.swift.
# When the preview counted a heading inside a sample

The original print preview recognized triple backticks. The outline also recognized tilde fences. A Markdown example inside a tilde fence could therefore enter the preview as a heading. We changed the two readers to use one fence rule and retained a separate test with an explicit expected count.

On 14 December 2026 the first automated WebKit print trial grew past 190 MB on the teaching case. We stopped it. A second attempt reached a 16 MB file limit. We removed the print operation and built an exporter with Core Text, a forward progress check and a 256-page ceiling.

| Document | Pages | Bookmarks |
| --- | --- | --- |
| Public teaching case | 11 | 11 |
| Private manuscript through Quire | 18 | 11 |
| Original editorial reference | 15 | 28 |

All eleven destinations resolved in each new PDF. That check does not measure table readability, citation accuracy or visual equivalence. Those remain open. The next test should inspect a dense page, a page break inside a table and the position of each cited source.

The journal itself went through Quire’s Swift chapter splitter and writer. On the public site we replayed the first two versions, edited a temporary copy and reloaded the original. A native window inspection was blocked. We have yet to observe interactive undo and cursor behavior in the styled editor.
# A caret that left the sentence

On 14 December 2026 a writer reported that the first character landed in the intended position and subsequent characters went to the end. Our byte-preservation tests could pass while the insertion point moved.

The editor now keeps the value delivered by SwiftUI. The styling pass changes attributes while tracking the selection. The regression inserts one character at a time before a fixed suffix and checks both the text and caret after every insertion. It also replaces a selected word.

Both target builds and the selection tests passed. Native window access was unavailable. The remaining check is to click between two words and type continuously in the running app, then undo.
# A deliberate way to keep writing forward

A misplaced caret made ordinary typing frustrating. The same observation suggested a useful constraint for field notes. In append-only mode a writer can reread earlier chapters and compose a continuation without editing the record above it.

On 14 December 2026 we checked that adding a suffix preserved the preceding UTF-8 bytes, including when the final chapter was empty. The writer supplies every space and newline. Draft text remains temporary until appended. The mode governs this window and provides no archival guarantee.
# When green tests missed a moving caret

On 16 December 2026 we ran the Mac app against a copy of the teaching case. The selection tests passed. Typing three keys before Closure put x in the title and y and z on subsequent lines. Source mode also failed.

The Mac editor now lets AppKit own the selection. A fresh trial produced xyzClosure. Undo removed z. Replacing xy in source mode produced abcClosure. We then pasted Tail test into Append Only, pressed Command-Return and saved. The resulting bytes matched the original with exactly those two changes.

An earlier disposable copy contained an unexplained bold placeholder. The clean run did not reproduce it. The simulator build passed. Interactive iOS testing remains open.
# What a writer sees first

On 17 December 2026 the Class Closure sample opened on the report settings. At 760 points wide the outline broke single words across lines. Both movement commands displayed the same truncated text.

The editor now opens on the first chapter when a document has front matter. A separate settings row keeps the metadata accessible. The outline and manuscript share horizontal rules. At narrow widths the research tools retain their icons.

We rendered the native content view twice at two widths and in two palettes. All three image pairs matched byte for byte on the same Mac. The installed release reported a matching 1,464-byte document with ten sections. Window automation failed to start, so the original link failure remains unexplained.
# Reading the measurements

On 19 December 2026 we opened Measurements in the Class Closure teaching case. The two counts belong in a single column. In the Markdown source they sit at different horizontal positions because the reader names have different lengths.

View tables places a live proof under the source. Numeric columns align right, and a small caption reports the dimensions. Closing the panel leaves the editor in place. The proof reads complete Quire pipe tables and skips fenced examples. PDF layout is unchanged.

We compared two native renders of each of six views on one Mac. The three prose pairs and three table pairs matched byte for byte. Tests covered encoded punctuation, line breaks, empty cells, incomplete rows and multiple tables. Both platform builds passed. A local Mac release opened a 1,464-byte copy with ten sections. Physical device interaction and performance with large imports remain open.
# What if the qualification disappeared?

The Class Closure example now records four teaching steps. At step three the writer qualifies the conclusion. At step four the writer cites the observation. Omit the qualification and the citation survives. The reader can still compare the CSV byte for byte, even though the conclusion overstates the evidence.

Omitting the earlier receipt produces a different result. The citation loses its definition. Quire warns about that missing link. When a later change touches an omitted span, replay stops before that change.

On 19 December 2026 we tested independent changes, offsets, mixed line endings, overlapping edits, stale writers and a saved history round trip. The example digest matched the CSV. Nine pairs of native Mac renders matched. Mac and iOS Simulator builds passed. A separate Mac release opened a copy of the teaching document. Full device interaction remains unverified.

The source timeline borrows a question from Agelace. Where else does this appear? Rustpress suggests another question for a future edition. Which reading was sealed and which was actually published?
# The cost of remembering

On 21 December 2026 the first compression trial used repeating characters. A second trial varied every observation and kept successive revisions similar. Compressing complete snapshots cost 1,127 ms to append in the larger trial. Storing a first revision and UTF-8 changes brought that to 168 ms in a later run.

Run scripts/history-bench.sh for a paired comparison. Each row measures a bulk write and read, one omission through the last step, then one append. Sizes include the append. Times are single observations on a Mac under load.

| Initial history | Format | Bytes on disk | Round trip ms | Replay ms | Append ms |
| --- | --- | --- | --- | --- | --- |
| 500 × 8,271 byte body | Previous | 4215687 | 30 | 156 | 59 |
| 500 × 8,271 byte body | Protected | 11003 | 222 | 171 | 24 |
| 12 × 1,048,646 byte body | Previous | 13779597 | 81 | 434 | 148 |
| 12 × 1,048,646 byte body | Protected | 958670 | 226 | 431 | 168 |

The protected round trip includes two passphrase derivations. These sets test small edits to stable bodies. They say little about unrelated revisions, cumulative typing latency or peak memory. Unlock still reconstructs every revision.

Tests checked incorrect passphrases, altered bytes, Unicode, legacy conversion and stale writes. Nine native render pairs matched. The installed Mac build opened a disposable teaching document. The first simulator session stopped unexpectedly. A fresh boot reached the iPhone document screen. Physical device interaction is still pending.
