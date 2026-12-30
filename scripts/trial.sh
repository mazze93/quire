#!/bin/bash
# Type, undo, draft, rename and save in the real Mac app with a disposable copy.
#   trial.sh            run the trial
#   trial.sh mutants    run it, plant known bugs and require the matching check to fail, then
#                       break the harness itself and require INCONCLUSIVE
#   trial.sh limits     what this cannot see
# Exit 0 passed, 1 failed, 2 inconclusive. Runs share nothing, so they can overlap.
set -uo pipefail
cd "$(dirname "$0")/.."

limits() {
  echo "Text goes in through AppKit's insertText. Hardware keys, menus and input methods are not used."
  echo "The app stays in the background. Focus changes between apps are not tested."
  echo "macOS only. Nothing here speaks for iPhone or iPad."
}

# trial NAME [FILE OLD NEW]  build, run and judge one copy, optionally with one planted edit
trial() {
  local name=$1 run out app source verdict ended
  run=$(uuidgen)
  out="$PWD/.build/trials/$name-$run"
  app="$out/QuireTrial.app/Contents"
  mkdir -p "$app/MacOS" "$out/src"
  cp ./*.swift scripts/Trial.swift "$out/src/"
  rm "$out/src/Tests.swift"
  if (($# == 4)); then
    python3 -I - "$out/src/$2" "$3" "$4" <<'P' || { echo "INCONCLUSIVE $name: the planted edit no longer applies"; return 2; }
import sys
path, old, new = sys.argv[1:]
text = open(path).read()
if text.count(old) != 1: sys.exit(1)
open(path, "w").write(text.replace(old, new))
P
  fi
  source=$(cat "$out"/src/*.swift | shasum -a 256 | cut -c1-16)
  if ! swiftc -parse-as-library -D TRIAL "$out"/src/*.swift -o "$app/MacOS/QuireTrial" 2>"$out/build.txt"; then
    grep error: "$out/build.txt" | head -5
    echo "INCONCLUSIVE $name: did not build"
    return 2
  fi
  sed 's/\$(QUIRE_ICON)//' Info.plist >"$app/Info.plist"
  local pair
  for pair in "CFBundleIdentifier=com.mazzeleczzare.Quire.Trial" CFBundleExecutable=QuireTrial \
    CFBundlePackageType=APPL LSMinimumSystemVersion=26.0 "QuireTrialRun=$run" \
    "QuireTrialSource=$source" "QuireTrialFolder=$out"; do
    plutil -insert "${pair%%=*}" -string "${pair#*=}" "$app/Info.plist"
  done
  codesign --force --sign - "$out/QuireTrial.app" 2>/dev/null
  cp Examples/ClassClosure/report.md "$out/report.md"
  timeout "${seconds:-60}" open -g -n -W --stdout "$out/log.txt" --stderr "$out/errors.txt" \
    -a "$out/QuireTrial.app" "$out/report.md" --args -ApplePersistenceIgnoreState YES
  ended=$?
  # Only this run's own process, found by its unique folder.
  pkill -f "$out/QuireTrial.app" 2>/dev/null
  if ! grep -qx "STAMP $run $source" "$out/log.txt" 2>/dev/null; then
    echo "INCONCLUSIVE $name: the log does not come from this build · $out"
    return 2
  fi
  verdict=$(sed -n "s/^TRIAL \([A-Z]*\) $run\$/\1/p" "$out/log.txt")
  # The app reports its own crash. Silence is not evidence of one.
  grep -qx CRASHED "$out/log.txt" && verdict=CRASHED
  if [[ -z $verdict ]]; then
    ((ended == 124)) && echo "INCONCLUSIVE $name: ran out of time · $out" ||
      echo "INCONCLUSIVE $name: ended without a verdict · $out"
    return 2
  fi
  echo "$verdict $name"
  if [[ $verdict == PASSED ]]; then
    grep -c '^ok' "$out/log.txt" | sed 's/$/ checks/'
    rm -rf "$out"
    return 0
  fi
  grep -v '^ok\|^STAMP\|^TRIAL' "$out/log.txt"
  echo "  $out"
  [[ $verdict == INCONCLUSIVE ]] && return 2
  return 1
}

# mutant NAME EXPECTED FILE OLD NEW  a planted bug must fail in the expected way
mutant() {
  local name=$1 expected=$2 result status
  shift 2
  result=$(trial "$name" "$@")
  status=$?
  if ((status == 1)) && grep -q "$expected" <<<"$result"; then
    echo "CAUGHT $name"
    rm -rf ".build/trials/$name-"*
    return 0
  fi
  echo "SURVIVED $name (expected: $expected)"
  echo "$result" | sed 's/^/    /'
  return 1
}

# interference NAME FILE OLD NEW  a broken harness must refuse to judge
interference() {
  local name=$1 result status
  result=$(trial "$@")
  status=$?
  if ((status == 2)) && ! grep -q 'no longer applies\|did not build' <<<"$result"; then
    echo "REFUSED $name"
    rm -rf ".build/trials/$name-"*
    return 0
  fi
  echo "JUDGED ANYWAY $name"
  echo "$result" | sed 's/^/    /'
  return 1
}

# settle_jobs  wait for the jobs in the list and remember any that failed
settle_jobs() {
  local job
  for job in "${jobs[@]}"; do wait "$job" || survived=1; done
  jobs=()
}

case "${1:-run}" in
  run) trial trial ;;
  limits) limits ;;
  mutants)
    trial control || { echo "The unmodified app must pass first."; exit 2; }
    jobs=() survived=0
    mutant untagged "^FAIL  one undo returns a typed word" Quire.swift \
      'if let run { undoManager?.setActionUserInfoValue(run, forKey: .run) }' '' & jobs+=($!)
    # The editor once kept its own undo steps, which outlived it and crashed.
    mutant view-undo "_NSUndoStack popAndInvoke" Quire.swift 'view.allowsUndo = false' 'view.allowsUndo = true' & jobs+=($!)
    mutant lost-draft "^FAIL  the draft survives close and rename" Quire.swift \
      '.onChange(of: pending) { keepDraft() }' '' & jobs+=($!)
    settle_jobs
    interference stale-log Trial.swift 'print("STAMP", stamp("QuireTrialRun")' 'print("STAMP", "another-run"' & jobs+=($!)
    interference no-events Trial.swift 'NSApp.postEvent(event!, atStart: false)' '' & jobs+=($!)
    interference silent-exit Trial.swift 'await settle(1.5)' '_exit(0)' & jobs+=($!)
    seconds=15 interference hang Trial.swift 'await settle(1.5)' 'await settle(600)' & jobs+=($!)
    settle_jobs
    exit $survived
    ;;
  *) echo "Usage: trial.sh [mutants|limits]"; exit 2 ;;
esac
