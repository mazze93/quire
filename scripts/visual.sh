#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/visual
mkdir -p "$out"
rev=${1:-work}
if [[ $rev == work ]]; then
  cp Quire.swift Research.swift "$out/"
else
  git show "$rev:Quire.swift" > "$out/Quire.swift"
  git show "$rev:Research.swift" > "$out/Research.swift"
fi
sed -i '' 's/@main struct Quire/struct Quire/' "$out/Quire.swift"
swiftc "$out/Quire.swift" "$out/Research.swift" scripts/Visual.swift -o "$out/render"
"$out/render" "$out/$rev"
