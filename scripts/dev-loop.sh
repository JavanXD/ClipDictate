#!/usr/bin/env bash
# One-command dev loop: verify → install-local (release) → optional runtime verify.
#
# Usage: ./scripts/dev-loop.sh [--runtime] [--no-open] [--settings]
#   default: ./scripts/verify.sh then CLIPDICTATE_OPEN=1 ./scripts/install-local.sh release
#   --runtime: after install, VERIFY_RUNTIME=1 CLIPDICTATE_KEEP_RUNNING=1 ./scripts/verify.sh
#   --no-open: CLIPDICTATE_OPEN=0 for install
#   --settings: open with --args --show-settings after install (via open-local.sh)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

RUNTIME=0
OPEN=1
SETTINGS=0

usage() {
  cat <<'EOF'
Usage: ./scripts/dev-loop.sh [--runtime] [--no-open] [--settings]

  default   verify → install-local (release) → launch installed app
  --runtime after install, run VERIFY_RUNTIME=1 menu-bar probe (leaves app running)
  --no-open skip launch after install
  --settings open Settings after install (--args --show-settings)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --runtime) RUNTIME=1; shift ;;
    --no-open) OPEN=0; shift ;;
    --settings) SETTINGS=1; OPEN=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

echo "==> dev-loop: verify"
./scripts/verify.sh

echo "==> dev-loop: install-local (release)"
CLIPDICTATE_OPEN="$OPEN" ./scripts/install-local.sh release

if [[ "$SETTINGS" == "1" ]]; then
  echo "==> dev-loop: open Settings"
  ./scripts/open-local.sh --args --show-settings
fi

if [[ "$RUNTIME" == "1" ]]; then
  echo "==> dev-loop: runtime verify"
  VERIFY_RUNTIME=1 CLIPDICTATE_KEEP_RUNNING=1 ./scripts/verify.sh
fi
