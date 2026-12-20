# Engineering notes · 14 December 2026

## Replay a manuscript

[Stratum](https://stratum.mazzeleczzare.com/) projects its own ledger. [Atrium](https://stratum.mazzeleczzare.com/atrium/) lets readers fork a sandbox. Quire uses Git snapshots of SESSION.md and runs each through the app’s actual Swift chapter splitter. The browser may edit a copy. It has no write route to the project. Inspect the [Atrium interface](https://github.com/mazze93/stratum/blob/7f2e64c8d86517e80ee58e4b434b8aec3b39c3bb/atrium/public/atrium/index.html).

## Where text lives

[Zed’s implementation](https://github.com/zed-industries/zed/blob/635c316ad0416d98d06e4d6f2262bb8b85fc6e43/crates/rope/src/rope.rs) keeps chunks in a SumTree. [Its design discussion](https://zed.dev/blog/zed-decoded-rope-sumtree) explains why cached summaries matter. Quire currently binds a single chapter. Measure edit latency, Unicode selection conversion and memory on large individual chapters before introducing another buffer. Content hashes detect changed passages but fail as stable identities for duplicates. Use explicit identifiers for long-lived evidence links.

## Local inference

[Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels) supplies the on-device session. [MLX Swift LM](https://github.com/ml-explore/mlx-swift-lm/blob/dd8fa1f7219a26a2e04d18ea543ef1313d0ac41f/Package.swift) separates generation and embedding products. Evaluate retrieval independently from generation before adding a dependency. The first comparison uses the local MLX Python CLI, outside the app.

Run scripts/compare.sh on a supported Mac. Optionally set MLX_MODEL to a trusted local Qwen3-8B-4bit directory with mlx_lm.generate installed. The initial run used snapshot 545dc4251c05440727734bcd94334791f6ab0192, greedy Apple sampling and zero MLX temperature. No weights ship here. Outputs depend on model, operating system and runtime. The single synthetic question has no ground truth chapter count. Read the [editorial judgments](journal/SESSION.md).

## Following a source from a board to a published edition

[Agelace](https://github.com/mazze93/agelace/tree/760e5941d00ef5db22cc0391e6f12c0d2d46345a) keeps entries and boards in a visible folder. Its Pattern distinguishes references from shared board membership. Quire applies a similar distinction to time. A filled dot means a digest occurs in a recorded revision. The author still decides which claim it supports. A future board import could retain an entry ID, revision and author-assigned status. Keep proximity separate from citation.

[Rustpress](https://github.com/mazze93/rustpress/tree/d9fc281508c4f1540fd8eb4a7b6b0157b97e16cb) stages selected HTML, verifies the sealed output and records deployment separately. A future export should select a single reviewed reading and produce inspectable static HTML. Keep a private mapping from the snapshot digest to the HTML digest, the independently verified seal and any later deployment receipt. Test that omitted readings, history archives and private file paths never enter the export. Neither repository is a runtime dependency.
