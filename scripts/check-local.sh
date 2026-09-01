#!/usr/bin/env bash
# Quick local install health check (non-destructive). Exit 0 with WARN lines for soft gaps.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${CLIPDICTATE_INSTALL_DIR:-$HOME/Applications}/ClipDictate.app"
DIAG="$HOME/Library/Application Support/ClipDictate/menubar-diagnostic.log"

warn() { echo "WARN: $*" >&2; }
ok() { echo "OK: $*"; }

if [[ ! -d "$APP" ]]; then
  echo "FAIL: not installed at $APP (run ./scripts/install-local.sh or ./scripts/dev-loop.sh)" >&2
  exit 1
fi

if pgrep -x ClipDictate >/dev/null; then
  ok "ClipDictate process running (pid $(pgrep -x ClipDictate | head -n 1))"
else
  warn "ClipDictate process not running — ./scripts/open-local.sh to launch"
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null || echo unknown)"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist" 2>/dev/null || echo unknown)"
ok "Installed $APP — version $VERSION ($BUILD)"

BUILD_BIN=""
for candidate in \
  "$ROOT/.build/release/ClipDictate" \
  "$ROOT/.build/arm64-apple-macosx/release/ClipDictate" \
  "$ROOT/.build/x86_64-apple-macosx/release/ClipDictate"
do
  if [[ -x "$candidate" ]]; then
    BUILD_BIN="$candidate"
    break
  fi
done

INST_BIN="$APP/Contents/MacOS/ClipDictate"
if [[ -n "$BUILD_BIN" && -f "$INST_BIN" ]]; then
  INST_SHA="$(shasum -a 256 "$INST_BIN" | awk '{print $1}')"
  BUILD_SHA="$(shasum -a 256 "$BUILD_BIN" | awk '{print $1}')"
  if [[ "$INST_SHA" == "$BUILD_SHA" ]]; then
    ok "Installed binary matches .build/release"
  else
    warn "Installed binary differs from .build/release — rerun ./scripts/dev-loop.sh"
  fi
else
  warn "No .build/release binary to compare — build with ./scripts/install-local.sh release first"
fi

if [[ -f "$DIAG" ]]; then
  echo "---- menubar diagnostic (tail) ----"
  tail -n 10 "$DIAG"
  if grep -q 'visible=true' "$DIAG"; then
    ok "Status item reported visible=true"
  else
    warn "No visible=true in menubar diagnostic — menu bar item may be hidden or not started"
  fi
else
  warn "No menubar diagnostic log — launch installed app and wait a few seconds"
fi

if sfltool dumpbtm 2>/dev/null | grep -q 'de.javan.ClipDictate'; then
  ok "Launch at login registered (login items list)"
else
  warn "Launch at login not registered — enable Settings → Startup, or ignore if not wanted"
fi

warn "Input Monitoring cannot be fully probed from shell — confirm hold→record in Notes/Slack manually"
