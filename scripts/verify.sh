#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc Research.swift scripts/proof.swift -o .build/proof
.build/proof Examples/ClassClosure/report.md .build/public.pdf
swiftc Research.swift History.swift Records.swift Citations.swift Tests.swift -o .build/check
.build/check Examples/ClassClosure/report.md
if [[ -n "${QUIRE_REFERENCE:-}" ]]; then
  .build/check "$QUIRE_REFERENCE/report.md"
  .build/proof "$QUIRE_REFERENCE/report.md" .build/reference.pdf
  pdfinfo "$QUIRE_REFERENCE/class-closure-research-report.pdf" | grep -E '^Pages: +15$'
fi
swiftc Research.swift scripts/journal.swift -o .build/journal
swiftc Research.swift History.swift Citations.swift scripts/sources.swift -o .build/sources
.build/sources check docs/journal/SESSION.md docs/journal/data
python3 scripts/snapshot.py
node --check docs/reader.js
for platform in macOS 'iOS Simulator'; do
  log=".build/$platform.log"
  xcodebuild -scheme Quire -configuration Debug -derivedDataPath "$PWD/.build/Xcode" -destination "generic/platform=$platform" CODE_SIGNING_ALLOWED=NO build >"$log" 2>&1 || { grep -E 'error:|failed' "$log" |head -20; exit 1; }
  grep 'BUILD SUCCEEDED' "$log"
done
# Xcode drops the version from the built app when the project does not set it.
for app in Debug/Quire.app/Contents Debug-iphonesimulator/Quire.app; do
  plutil -extract CFBundleShortVersionString raw ".build/Xcode/Build/Products/$app/Info.plist"
done
