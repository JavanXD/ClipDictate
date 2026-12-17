#!/usr/bin/env bash
# ClipDictate verification pipeline — run after meaningful code changes.
#
# Phases:
#   1) packaging invariants (Info.plist / icon / LSUIElement)
#   2) swift build (debug)
#   3) swift test
#   4) optional runtime: install + launch + menu-bar diagnostic (VERIFY_RUNTIME=1)
#
# Usage:
#   ./scripts/verify.sh
#   VERIFY_RUNTIME=1 ./scripts/verify.sh
#   VERIFY_RUNTIME=1 CLIPDICTATE_KEEP_RUNNING=1 ./scripts/verify.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

PASS=0
FAIL=0
SKIP=0
REPORT=()

green() { printf '\033[32m%s\033[0m' "$*"; }
red() { printf '\033[31m%s\033[0m' "$*"; }
yellow() { printf '\033[33m%s\033[0m' "$*"; }

record() {
  local status="$1"
  local name="$2"
  local detail="${3:-}"
  case "$status" in
    PASS) PASS=$((PASS + 1)); REPORT+=("PASS  $name${detail:+ — $detail}") ;;
    FAIL) FAIL=$((FAIL + 1)); REPORT+=("FAIL  $name${detail:+ — $detail}") ;;
    SKIP) SKIP=$((SKIP + 1)); REPORT+=("SKIP  $name${detail:+ — $detail}") ;;
  esac
}

run_check() {
  local name="$1"
  shift
  echo ""
  echo "==> $name"
  if "$@"; then
    record PASS "$name"
    return 0
  else
    local code=$?
    record FAIL "$name" "exit $code"
    return "$code"
  fi
}

phase_packaging() {
  local plist="$ROOT/Packaging/Info.plist"
  local icns="$ROOT/Packaging/AppIcon.icns"
  [[ -f "$plist" ]] || { echo "missing $plist"; return 1; }
  [[ -f "$icns" ]] || { echo "missing $icns (run ./scripts/rebuild-appicon.sh)"; return 1; }

  local icon lsui bundle mic
  icon="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$plist")"
  lsui="$(/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$plist")"
  bundle="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")"
  mic="$(/usr/libexec/PlistBuddy -c 'Print :NSMicrophoneUsageDescription' "$plist" 2>/dev/null || true)"
  local ats_local
  ats_local="$(/usr/libexec/PlistBuddy -c 'Print :NSAppTransportSecurity:NSAllowsLocalNetworking' "$plist" 2>/dev/null || true)"

  [[ "$icon" == "AppIcon" ]] || { echo "CFBundleIconFile must be AppIcon (got: $icon)"; return 1; }
  [[ "$lsui" == "true" ]] || { echo "LSUIElement must be true (got: $lsui)"; return 1; }
  [[ "$bundle" == "de.javan.ClipDictate" ]] || { echo "unexpected bundle id: $bundle"; return 1; }
  [[ -n "$mic" ]] || { echo "NSMicrophoneUsageDescription missing"; return 1; }
  [[ "$ats_local" == "true" ]] || { echo "NSAppTransportSecurity:NSAllowsLocalNetworking must be true for self-hosted HTTP"; return 1; }

  echo "packaging OK (bundle=$bundle icon=$icon LSUIElement=$lsui ATS-local=$ats_local)"
}

phase_build() {
  swift build -c debug
}

phase_test() {
  # Prefer XCTest output; Swift Testing runner reports "0 suites" for XCTest-only packages.
  local out
  out="$(mktemp "${TMPDIR:-/tmp}/clipdictate-test.XXXXXX")"
  # shellcheck disable=SC2064
  trap "rm -f '$out'" RETURN

  set +e
  swift test -c debug --disable-swift-testing 2>&1 | tee "$out"
  local rc=${PIPESTATUS[0]}
  set -e

  if [[ $rc -ne 0 ]]; then
    return "$rc"
  fi

  if ! grep -Eq 'Executed [1-9][0-9]* tests?' "$out"; then
    echo "error: swift test succeeded but executed 0 tests — check test target wiring"
    return 1
  fi

  local summary
  summary="$(grep -E 'Executed [0-9]+ tests?' "$out" | tail -1)"
  echo "tests OK — $summary"
}


phase_runtime() {
  local app="${CLIPDICTATE_INSTALL_DIR:-$HOME/Applications}/ClipDictate.app"
  local diag="$HOME/Library/Application Support/ClipDictate/menubar-diagnostic.log"
  local keep="${CLIPDICTATE_KEEP_RUNNING:-0}"

  pkill -x ClipDictate 2>/dev/null || true
  sleep 0.4
  rm -f "$diag"

  CLIPDICTATE_OPEN=0 ./scripts/install-local.sh release
  open "$app"
  sleep 3

  if ! pgrep -x ClipDictate >/dev/null; then
    echo "ClipDictate process not running after open"
    return 1
  fi

  if [[ ! -f "$diag" ]]; then
    echo "missing menubar diagnostic log at: $diag"
    echo "(status item controller should write this on launch)"
    return 1
  fi

  echo "---- menubar diagnostic (tail) ----"
  tail -n 15 "$diag"

  if ! grep -q 'visible=true' "$diag"; then
    echo "status item never reported visible=true"
    return 1
  fi

  # Prefer a probe that shows a real on-screen frame (height > 0).
  # BSD awk lacks GNU match(..., ..., array); use Python for reliable parse.
  if ! python3 - "$diag" <<'PY'
import re, sys
path = sys.argv[1]
text = open(path, encoding="utf-8", errors="replace").read()
ok = False
for m in re.finditer(r"screenFrame=\{\{[-\d.]+, [-\d.]+\}, \{[-\d.]+, ([-\d.]+)\}\}", text):
    if float(m.group(1)) > 0:
        ok = True
        break
if not ok:
    for m in re.finditer(r"window=\{\{[-\d.]+, [-\d.]+\}, \{[-\d.]+, ([-\d.]+)\}\}", text):
        if float(m.group(1)) > 0:
            ok = True
            break
sys.exit(0 if ok else 1)
PY
  then
    echo "status item window/screen frame looks collapsed (height 0)"
    return 1
  fi

  local version
  version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
  echo "runtime OK — installed $app version $version, process alive, status item visible"

  if [[ "$keep" != "1" ]]; then
    pkill -x ClipDictate 2>/dev/null || true
  else
    echo "leaving ClipDictate running (CLIPDICTATE_KEEP_RUNNING=1)"
  fi
}

echo "ClipDictate verify"
echo "root: $ROOT"

# Fail-fast for required phases; still print a summary.
set +e
run_check "packaging invariants" phase_packaging
packaging_rc=$?
run_check "security posture (config)" "$ROOT/scripts/security-posture.sh"
posture_rc=$?
run_check "swift build (debug)" phase_build
build_rc=$?
if [[ $build_rc -eq 0 ]]; then
  run_check "swift test" phase_test
  test_rc=$?
else
  record SKIP "swift test" "build failed"
  test_rc=0
fi

runtime_rc=0
if [[ "${VERIFY_RUNTIME:-0}" == "1" ]]; then
  if [[ $build_rc -eq 0 ]]; then
    run_check "runtime install + menu bar" phase_runtime
    runtime_rc=$?
  else
    record SKIP "runtime install + menu bar" "build failed"
  fi
else
  record SKIP "runtime install + menu bar" "set VERIFY_RUNTIME=1 to enable"
fi
set -e

echo ""
echo "======== verify summary ========"
for line in "${REPORT[@]}"; do
  case "$line" in
    PASS*) echo "  $(green PASS)  ${line#PASS  }" ;;
    FAIL*) echo "  $(red FAIL)  ${line#FAIL  }" ;;
    SKIP*) echo "  $(yellow SKIP)  ${line#SKIP  }" ;;
  esac
done
echo "--------------------------------"
echo "  passed=$PASS  failed=$FAIL  skipped=$SKIP"
echo "================================"

if [[ $FAIL -gt 0 ]] || [[ "${posture_rc:-0}" -ne 0 ]]; then
  exit 1
fi
exit 0
