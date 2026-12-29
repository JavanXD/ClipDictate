#!/usr/bin/env bash
# Build ClipDictate and install a personal .app to ~/Applications.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-release}"
INSTALL_DIR="${CLIPDICTATE_INSTALL_DIR:-$HOME/Applications}"
APP_NAME="ClipDictate.app"
DEST="$INSTALL_DIR/$APP_NAME"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/clipdictate-install.XXXXXX")"
APP="$STAGE/$APP_NAME"
BUNDLE_ID="de.javan.ClipDictate"

cleanup() {
  rm -rf "$STAGE"
}
trap cleanup EXIT

echo "==> Packaging ($CONFIG) via scripts/package-app.sh..."
chmod +x "$ROOT/scripts/package-app.sh"
# Honors CLIPDICTATE_CODESIGN_IDENTITY, CLIPDICTATE_HARDENED_RUNTIME, CLIPDICTATE_ALLOW_ADHOC, etc.
CLIPDICTATE_DIST_DIR="$STAGE" "$ROOT/scripts/package-app.sh" "$CONFIG"

if [[ ! -d "$APP" ]]; then
  echo "error: expected $APP after package-app.sh" >&2
  exit 1
fi

echo "==> Installing to $DEST..."
mkdir -p "$INSTALL_DIR"

while IFS= read -r pid; do
  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid"
  fi
done < <(pgrep -x ClipDictate || true)

for _ in {1..50}; do
  if ! pgrep -x ClipDictate >/dev/null; then
    break
  fi
  sleep 0.1
done
if pgrep -x ClipDictate >/dev/null; then
  echo "error: ClipDictate is still running; installation stopped before replacing the app." >&2
  exit 1
fi

rm -rf "$DEST"
ditto "$APP" "$DEST"
xattr -cr "$DEST" 2>/dev/null || true

# Help Finder/Spotlight pick up the bundle icon.
if [[ -x /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister ]]; then
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" >/dev/null 2>&1 || true
fi
touch "$DEST"

PUBLIC_LINK="/Applications/ClipDictate.app"
if [[ -e "$PUBLIC_LINK" || -L "$PUBLIC_LINK" ]]; then
  if [[ -L "$PUBLIC_LINK" ]]; then
    rm -f "$PUBLIC_LINK"
    ln -s "$DEST" "$PUBLIC_LINK" && echo "==> Linked $PUBLIC_LINK -> $DEST"
  else
    echo "==> Note: $PUBLIC_LINK already exists (not a symlink); leaving it alone."
  fi
else
  if ln -s "$DEST" "$PUBLIC_LINK" 2>/dev/null; then
    echo "==> Linked $PUBLIC_LINK -> $DEST"
  else
    echo "==> Note: could not create $PUBLIC_LINK (permission). Use $DEST"
  fi
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$DEST/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$DEST/Contents/Info.plist")"

# Local-dev: seed OpenAI key from repo Secrets/ or App Support when present.
if [[ "${CLIPDICTATE_SEED_API_KEY:-1}" == "1" ]]; then
  if [[ -x "$ROOT/scripts/seed-local-api-key.sh" ]] || [[ -f "$ROOT/scripts/seed-local-api-key.sh" ]]; then
    echo "==> Seeding local-dev OpenAI API key (if available)..."
    bash "$ROOT/scripts/seed-local-api-key.sh" || echo "    (no valid local-dev key seeded — paste one in Settings)"
  fi
fi

echo "==> Installed: $DEST"
echo "    bundle id: $BUNDLE_ID"
echo "    version:   $VERSION ($BUILD)"
echo "    Finder icon: AppIcon.icns + CFBundleIconFile"
echo "    Menu bar:    AppKit status item labeled “Dictate” (LSUIElement=true)"
if [[ "${CLIPDICTATE_HARDENED_RUNTIME:-0}" == "1" ]]; then
  echo "    hardened runtime: enabled (CLIPDICTATE_HARDENED_RUNTIME=1)"
fi
echo ""
echo "Open with:  open \"$DEST\""
echo "Look near the clock for: mic + “Dictate” (or the menu-bar << overflow)."
echo "On macOS Sequoia/Tahoe: Control Center / menu-bar edit mode can hide new items — drag ClipDictate back if needed."

if [[ "${CLIPDICTATE_OPEN:-1}" == "1" ]]; then
  open "$DEST"
  echo "==> Launched ClipDictate (look for “Dictate” in the menu bar)."
fi