#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/visual.sh
shasum -a 256 .build/visual/work-*.png >.build/visual/first.sha256
scripts/visual.sh
shasum -a 256 -c .build/visual/first.sha256
if [ "${1:-}" = "--update-readme" ]; then
  mkdir -p docs/media
  cp .build/visual/work-1080.png docs/media/quire-folio.png
  cp .build/visual/work-1080-dark.png docs/media/quire-tessera.png
fi
