#!/usr/bin/env bash
# Agent / maintainer smoke helper: automated checks + manual checklist printout.
#
# Usage:
#   ./scripts/agent-smoke.sh              # verify + check-local + manual list
#   ./scripts/agent-smoke.sh --runtime    # also VERIFY_RUNTIME=1 verify (install + menu bar)
#   ./scripts/agent-smoke.sh --verify-only
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

RUNTIME=0
VERIFY_ONLY=0

usage() {
  cat <<'EOF'
Usage: ./scripts/agent-smoke.sh [--runtime] [--verify-only]

  default       ./scripts/verify.sh → ./scripts/check-local.sh → manual checklist
  --runtime     also run VERIFY_RUNTIME=1 CLIPDICTATE_KEEP_RUNNING=1 ./scripts/verify.sh
  --verify-only skip check-local and manual list (CI-style gate)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --runtime) RUNTIME=1; shift ;;
    --verify-only) VERIFY_ONLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

echo "==> agent-smoke: verify"
./scripts/verify.sh

if [[ "$RUNTIME" == "1" ]]; then
  echo "==> agent-smoke: runtime verify"
  VERIFY_RUNTIME=1 CLIPDICTATE_KEEP_RUNNING=1 ./scripts/verify.sh
fi

if [[ "$VERIFY_ONLY" == "1" ]]; then
  echo "==> agent-smoke: done (--verify-only)"
  exit 0
fi

echo ""
echo "==> agent-smoke: check-local"
set +e
./scripts/check-local.sh
LOCAL_RC=$?
set -e
if [[ $LOCAL_RC -ne 0 ]]; then
  echo "WARN: check-local exited $LOCAL_RC (install may be missing)" >&2
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Packaging/Info.plist" 2>/dev/null || echo unknown)"

cat <<EOF

======== manual smoke checklist (installed .app) ========
Tracker: TODO.md §3 — mark done only with manual evidence.

Required once per release / install gate:
  [ ] Hold → speak → release → Copied → paste (Notes/Slack)

Optional edge cases (unit tests cover logic; manual confirms UX):
  [ ] Short tap → "Recording too short" → Ready (~3s)  (unit: AppModelWorkflowTests)
  [ ] Missing/invalid API key → clear error → idle  (unit: AppModelWorkflowTests, AppErrorTests)
  [ ] Cleanup on/off behaves as expected  (unit: testCleanupDisabled/Enabled…)
  [ ] Quit mid-transcribe → relaunch idle  (unit: testTeardownDuringTranscribing…, testFreshModelStartsIdle)

0.1.11-specific (optional):
  [ ] Usage panel updates after one successful dictation
  [ ] Hold ~2 min → soft warn ~15s early → 3…2…1 countdown → auto-release → transcribe
  [ ] Launch at login toggle → reboot → app starts (check-local probes registration only)

Release when ready (packaging version: $VERSION):
  git tag v$VERSION && git push origin v$VERSION
  → GitHub Release workflow builds ClipDictate-$VERSION.dmg

Skills: workflow-smoke · globe-fn-setup · post-change-dev-loop
============================================================

EOF
