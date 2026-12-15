# A notebook that tests its editor

On 14 December 2026 we started with a question. Can a reader follow a claim in this development log back to the observation that justified it?

The first test is deliberately ordinary. Open this document, change a sentence in one chapter, and check that every other chapter survives. A writer should be able to trust that operation long before trusting a generated revision.

# Baseline

The prototype edits UTF-8 Markdown on Apple platforms. It splits a manuscript at first-level headings, turns delimited files into tables and offers local review. Its preview and its outline use separate parsers. That gives us a concrete question for the next experiment. Do they agree on where a chapter begins?
