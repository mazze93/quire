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
