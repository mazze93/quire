#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/visual.sh
shasum -a 256 .build/visual/work-*.png >.build/visual/first.sha256
scripts/visual.sh
shasum -a 256 -c .build/visual/first.sha256
