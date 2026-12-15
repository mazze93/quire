#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
printf '%s\n' 'The index and preview both counted two chapters. Neither was checked against a labeled reference. In one sentence explain what this establishes and what remains unknown. /no_think' > .build/question.txt
swiftc Research.swift scripts/review.swift -o .build/review
.build/review .build/question.txt | tee .build/apple.txt
if [[ -n "${MLX_MODEL:-}" ]]; then
  test -f "$MLX_MODEL/config.json" && test -f "$MLX_MODEL/model.safetensors" || exit 2
  HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 mlx_lm.generate --model "$MLX_MODEL" --prompt "$(cat .build/question.txt)" --temp 0 --max-tokens 120 --verbose False | tee .build/mlx.txt
fi
