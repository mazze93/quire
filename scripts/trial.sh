#!/bin/bash
# Type, undo, draft, rename and save in the real app with a disposable copy.
#   trial.sh            run the trial on the Mac
#   trial.sh ios        run it in a simulator of its own, which is shut down afterwards
#   trial.sh ios-mutants  the same, then plant the undo bug the iPhone editor used to have
#   trial.sh mutants    run it, plant known bugs and require the matching check to fail, then
#                       break the harness itself and require INCONCLUSIVE
#   trial.sh limits     what this cannot see
# Exit 0 passed, 1 failed, 2 inconclusive. Runs share nothing, so they can overlap.
set -uo pipefail
cd "$(dirname "$0")/.."

limits() {
  echo "Text goes in through AppKit's insertText. Hardware keys, menus and input methods are not used."
  echo "The app stays in the background. Focus changes between apps are not tested."
  echo "iOS runs in a simulator, not on a device. The keyboard, gestures, the file picker and the"
  echo "share sheet belong to other processes and are not exercised."
  echo "One planted bug runs on iOS. The others run on the Mac only."
}

# simulator  print the ID of the trial's own simulator, creating and starting it if needed
simulator() {
  local id runtime
  id=$(xcrun simctl list devices available | sed -n 's/^ *Quire Trial (\([0-9A-F-]*\)).*/\1/p' | tail -1)
  if [[ -z $id ]]; then
    runtime=$(xcrun simctl list runtimes available | sed -n 's/^iOS .* - \(com\..*iOS-[0-9-]*\).*/\1/p' | tail -1)
    id=$(xcrun simctl create "Quire Trial" "iPhone 17" "$runtime") || return 1
  fi
  xcrun simctl bootstatus "$id" -b >/dev/null 2>&1 || return 1
  echo "$id"
}

# launch_mac OUT  open the copy and wait for the app to finish
launch_mac() {
  timeout "${seconds:-60}" open -g -n -W --stdout "$1/log.txt" --stderr "$1/errors.txt" \
    -a "$1/QuireTrial.app" "$1/report.md" --args -ApplePersistenceIgnoreState YES
  ended=$?
  # Only this run's own process, found by its unique folder.
  pkill -f "$1/QuireTrial.app" 2>/dev/null
}

# launch_ios OUT ID  open the copy, then rename it and open it again in a new process
launch_ios() {
  local out=$1 id=$2 folder name step
  ended=0
  xcrun simctl install "$device" "$out/QuireTrial.app" || return
  folder="$(xcrun simctl get_app_container "$device" "$id" data)/Documents"
  mkdir -p "$folder"
  cp "$out/report.md" "$folder/report.md"
  for name in report renamed; do
    [[ $name == renamed ]] && mv "$folder/report.md" "$folder/renamed.md"
    xcrun simctl launch --stdout="$out/$name.txt" --stderr="$out/errors.txt" "$device" "$id" >/dev/null
    for ((step = 0; step < ${seconds:-60}; step++)); do
      grep -q '^TRIAL\|^CRASHED' "$out/$name.txt" 2>/dev/null && break
      sleep 1
    done
    if ((step == ${seconds:-60})); then
      ended=124
      xcrun simctl io "$device" screenshot "$out/$name.png" >/dev/null 2>&1
    fi
    xcrun simctl terminate "$device" "$id" 2>/dev/null
    cat "$out/$name.txt" >>"$out/log.txt" 2>/dev/null
    grep -q '^TRIAL PASSED' "$out/$name.txt" 2>/dev/null || break
  done
  xcrun simctl uninstall "$device" "$id"
}

# trial NAME [FILE OLD NEW]  build, run and judge one copy, optionally with one planted edit
trial() {
  local name=$1 run out app source verdict ended target=() bundle
  run=$(uuidgen)
  out="$PWD/.build/trials/$name-$run"
  if [[ -n ${device:-} ]]; then
    app="$out/QuireTrial.app"
    bundle="com.mazzeleczzare.Quire.Trial.${run%%-*}"
    target=(-sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target "$(uname -m)-apple-ios26.0-simulator")
  else
    app="$out/QuireTrial.app/Contents/MacOS"
    bundle=com.mazzeleczzare.Quire.Trial
  fi
  mkdir -p "$app" "$out/src"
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
  if ! swiftc ${target[@]+"${target[@]}"} -parse-as-library -D TRIAL "$out"/src/*.swift -o "$app/QuireTrial" 2>"$out/build.txt"; then
    grep error: "$out/build.txt" | head -5
    echo "INCONCLUSIVE $name: did not build"
    return 2
  fi
  [[ -n ${device:-} ]] || app="$out/QuireTrial.app/Contents"
  sed 's/\$(QUIRE_ICON)//' Info.plist >"$app/Info.plist"
  local pair
  for pair in "CFBundleIdentifier=$bundle" CFBundleExecutable=QuireTrial \
    CFBundlePackageType=APPL LSMinimumSystemVersion=26.0 "QuireTrialRun=$run" \
    "QuireTrialSource=$source" "QuireTrialFolder=$out"; do
    plutil -insert "${pair%%=*}" -string "${pair#*=}" "$app/Info.plist"
  done
  if [[ -n ${device:-} ]]; then
    plutil -insert UIDeviceFamily -json '[1,2]' "$app/Info.plist"
    plutil -insert UILaunchScreen -json '{}' "$app/Info.plist"
    plutil -insert UIApplicationSceneManifest -json '{"UIApplicationSupportsMultipleScenes":true}' "$app/Info.plist"
  fi
  codesign --force --sign - "$out/QuireTrial.app" 2>/dev/null
  cp Examples/ClassClosure/report.md "$out/report.md"
  if [[ -n ${device:-} ]]; then launch_ios "$out" "$bundle"; else launch_mac "$out"; fi
  if ! grep -qx "STAMP $run $source" "$out/log.txt" 2>/dev/null; then
    echo "INCONCLUSIVE $name: the log does not come from this build · $out"
    return 2
  fi
  verdict=$(sed -n "s/^TRIAL \([A-Z]*\) $run\$/\1/p" "$out/log.txt" | tail -1)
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
    grep '^      ' "$out/log.txt"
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
  ios | ios-mutants)
    device=$(simulator) || { echo "INCONCLUSIVE ios: no simulator started"; exit 2; }
    trial ios
    status=$?
    if [[ $1 == ios-mutants ]] && ((status == 0)); then
      mutant own-undo "^FAIL  undo continues into the earlier chapter" Editor.swift \
        'override var undoManager: UndoManager? { steps }' ''
      status=$?
    fi
    [[ -n ${KEEP_SIMULATOR:-} ]] || xcrun simctl shutdown "$device"
    exit $status
    ;;
  limits) limits ;;
  mutants)
    trial control || { echo "The unmodified app must pass first."; exit 2; }
    jobs=() survived=0
    mutant untagged "^FAIL  one undo returns a typed word" Quire.swift \
      'if let run { undoManager?.setActionUserInfoValue(run, forKey: .run) }' '' & jobs+=($!)
    # The editor once kept its own undo steps, which outlived it and crashed.
    mutant view-undo "_NSUndoStack popAndInvoke" Editor.swift 'view.allowsUndo = false' 'view.allowsUndo = true' & jobs+=($!)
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
  *) echo "Usage: trial.sh [ios|ios-mutants|mutants|limits]"; exit 2 ;;
esac
