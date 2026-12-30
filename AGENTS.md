# Working on Quire

Read docs/journal/CHECKPOINT.md, PLAN.md and DECISIONS.md in that order. Inspect status and keep edits scoped. Append a dated intent before work and close only your own row. Record a reason and reversal path for durable decisions.

Use scripts/verify.sh from a full Git checkout with Xcode selected. Run the app on a disposable copy of a public example. Never commit private fixtures, local paths, model weights or generated binaries. GitHub Pages publishes every tracked file in docs. Review staged content and the journal before pushing.

Write journal chapters through .build/journal append on stdin after building. Commit the Markdown first, regenerate docs/editions.json with python3 scripts/snapshot.py, and commit that separately so every replay link names a real revision. Keep checkpoints signed when available. Distinguish build checks, runtime observations and author decisions.

Let the harness prove itself before it judges the app. Trust a run only when its log carries this build's stamp, it ran in a new folder, the unmodified app passed the same path and nothing interfered. Call anything else INCONCLUSIVE and leave the app's code alone until the harness vouches for the failure. scripts/trial.sh works this way. Run it for any change to editing, undo, drafts or saving.
