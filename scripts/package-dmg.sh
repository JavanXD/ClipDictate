#!/usr/bin/env bash
# Build ClipDictate.app (via package-app.sh) and wrap it in a DMG under dist/.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DIST_DIR="${CLIPDICTATE_DIST_DIR:-$ROOT/dist}"
export CLIPDICTATE_DIST_DIR="$DIST_DIR"
export CLIPDICTATE_ALLOW_ADHOC="${CLIPDICTATE_ALLOW_ADHOC:-1}"

VERSION="${CLIPDICTATE_VERSION:-}"
if [[ -z "$VERSION" ]]; then
  VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Packaging/Info.plist")"
fi
export CLIPDICTATE_VERSION="$VERSION"
export CLIPDICTATE_BUILD="${CLIPDICTATE_BUILD:-$VERSION}"

echo "==> Packaging app for DMG (version $VERSION)..."
bash "$ROOT/scripts/package-app.sh" release

APP="$DIST_DIR/ClipDictate.app"
if [[ ! -d "$APP" ]]; then
  echo "error: expected $APP" >&2
  exit 1
fi

DMG_NAME="ClipDictate-${VERSION}.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"
rm -f "$DMG_PATH"

echo "==> Creating $DMG_NAME..."
if command -v create-dmg >/dev/null 2>&1; then
  create-dmg \
    --volname "ClipDictate" \
    --window-pos 200 120 \
    --window-size 660 400 \
    --icon-size 128 \
    --icon "ClipDictate.app" 160 185 \
    --hide-extension "ClipDictate.app" \
    --app-drop-link 500 185 \
    "$DMG_PATH" \
    "$APP" || true
fi

if [[ ! -f "$DMG_PATH" ]]; then
  # Fallback without create-dmg (CI-friendly).
  STAGE="$(mktemp -d "${TMPDIR:-/tmp}/clipdictate-dmg.XXXXXX")"
  trap 'rm -rf "$STAGE"' EXIT
  ditto "$APP" "$STAGE/ClipDictate.app"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "ClipDictate" \
    -srcfolder "$STAGE" \
    -ov -format UDZO \
    "$DMG_PATH"
fi

ls -lh "$DMG_PATH"
echo "$DMG_PATH"
