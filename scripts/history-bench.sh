#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/historybench
git show e09563f:Research.swift >.build/historybench/Research.swift
swiftc -O -D BASELINE .build/historybench/Research.swift scripts/HistoryBench.swift -o .build/historybench/plain
swiftc -O Research.swift History.swift scripts/HistoryBench.swift -o .build/historybench/protected
for format in plain protected; do
  echo "$format"
  .build/historybench/"$format"
done
