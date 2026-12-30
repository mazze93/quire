#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/visual
mkdir -p "$out"
rev=${1:-work}
rm -f "$out"/src/*.swift
mkdir -p "$out/src"
# Every top-level source except the tests, so older revisions with fewer files still build.
if [[ $rev == work ]]; then files=$(ls *.swift); else files=$(git ls-tree --name-only "$rev" | grep '\.swift$'); fi
for file in $files; do
  [[ $file == Tests.swift ]] && continue
  if [[ $rev == work ]]; then cp "$file" "$out/src/"; else git show "$rev:$file" > "$out/src/$file"; fi
done
sed -i '' 's/@main struct Quire/struct Quire/' "$out/src/Quire.swift"
flags=()
if [[ $rev == work ]]; then flags=(-D VISUAL_TABLES); fi
swiftc ${flags[@]+"${flags[@]}"} "$out"/src/*.swift scripts/Visual.swift -o "$out/render"
"$out/render" "$out/$rev"
if [[ $rev == work ]]; then "$out/render" "$out/work-tables" --tables; fi
if [[ $rev == work ]]; then "$out/render" "$out/work-history" --history; fi
