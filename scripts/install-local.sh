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
PLIST_SRC="$ROOT/Packaging/Info.plist"
ICNS_SRC="$ROOT/Packaging/AppIcon.icns"

cleanup() {
  rm -rf "$STAGE"
}
trap cleanup EXIT

require_file() {
  local path="$1"
  local hint="$2"
  if [[ ! -f "$path" ]]; then
    echo "error: missing $path" >&2
    echo "       $hint" >&2
    exit 1
  fi
}

echo "==> Validating packaging inputs..."
require_file "$PLIST_SRC" "Canonical Info.plist lives in Packaging/"
require_file "$ICNS_SRC" "Run: ./scripts/rebuild-appicon.sh"

ICON_KEY="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$PLIST_SRC" 2>/dev/null || true)"
if [[ "$ICON_KEY" != "AppIcon" ]]; then
  echo "error: Packaging/Info.plist must set CFBundleIconFile=AppIcon (got: '${ICON_KEY:-missing}')" >&2
  exit 1
fi

LSUI="$(/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$PLIST_SRC" 2>/dev/null || true)"
if [[ "$LSUI" != "true" ]]; then
  echo "error: Packaging/Info.plist must set LSUIElement=true for menu-bar agent mode (got: '${LSUI:-missing}')" >&2
  exit 1
fi

echo "==> Building ($CONFIG)..."
swift build -c "$CONFIG"

BIN=""
for candidate in \
  ".build/$CONFIG/ClipDictate" \
  ".build/arm64-apple-macosx/$CONFIG/ClipDictate" \
  ".build/x86_64-apple-macosx/$CONFIG/ClipDictate"
do
  if [[ -x "$candidate" ]]; then
    BIN="$candidate"
    break
  fi
done

if [[ -z "$BIN" ]]; then
  echo "error: ClipDictate binary not found after build" >&2
  exit 1
fi

echo "==> Assembling ${APP_NAME}..."
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$PLIST_SRC" "$APP/Contents/Info.plist"
cp "$BIN" "$APP/Contents/MacOS/ClipDictate"
chmod +x "$APP/Contents/MacOS/ClipDictate"
cp "$ICNS_SRC" "$APP/Contents/Resources/AppIcon.icns"

if [[ -d "$ROOT/Resources" ]]; then
  rsync -a --exclude '.DS_Store' "$ROOT/Resources/" "$APP/Contents/Resources/"
fi

echo "APPL????" > "$APP/Contents/PkgInfo"

# Post-assemble hard checks (Finder icon + menu-bar agent).
ASSSEMBLED_ICON="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$APP/Contents/Info.plist")"
ASSSEMBLED_LSUI="$(/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$APP/Contents/Info.plist")"
if [[ "$ASSSEMBLED_ICON" != "AppIcon" || ! -f "$APP/Contents/Resources/AppIcon.icns" ]]; then
  echo "error: assembled app is missing Finder icon wiring" >&2
  exit 1
fi
if [[ "$ASSSEMBLED_LSUI" != "true" ]]; then
  echo "error: assembled app LSUIElement must be true" >&2
  exit 1
fi

echo "==> Signing..."
ENTITLEMENTS="$ROOT/Packaging/ClipDictate-local.entitlements"

# TCC (Microphone / Input Monitoring) is keyed to the code signature.
# Ad-hoc ("-") gets a new CDHash every rebuild → macOS asks for permissions again.
# Prefer a stable Apple Development identity so grants stick across reinstalls.
resolve_codesign_identity() {
  if [[ -n "${CLIPDICTATE_CODESIGN_IDENTITY:-}" ]]; then
    printf '%s\n' "$CLIPDICTATE_CODESIGN_IDENTITY"
    return
  fi
  local secret_file="$ROOT/Secrets/codesign-identity.txt"
  if [[ -f "$secret_file" ]]; then
    local from_file
    from_file="$(tr -d '\r' < "$secret_file" | sed -n '1p' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    if [[ -n "$from_file" && "$from_file" != "-" ]]; then
      printf '%s\n' "$from_file"
      return
    fi
  fi
  # Auto-pick first Apple Development identity on this Mac.
  local auto
  auto="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development: .*\)".*/\1/p' | head -n 1 || true)"
  if [[ -n "$auto" ]]; then
    printf '%s\n' "$auto"
    return
  fi
  printf '%s\n' "-"
}

IDENTITY="$(resolve_codesign_identity)"
echo "    identity: $IDENTITY"
if [[ "$IDENTITY" == "-" ]]; then
  echo "    warning: ad-hoc signing — Microphone/Input Monitoring will reset on every rebuild." >&2
  echo "             Fix: install an Apple Development cert, or set CLIPDICTATE_CODESIGN_IDENTITY," >&2
  echo "             or write Secrets/codesign-identity.txt (see .example)." >&2
fi

# Sign innermost binary then the bundle. Avoid --deep surprises; keep TeamID stable.
codesign --force --sign "$IDENTITY" --entitlements "$ENTITLEMENTS" --timestamp=none "$APP/Contents/MacOS/ClipDictate"
codesign --force --sign "$IDENTITY" --entitlements "$ENTITLEMENTS" --timestamp=none "$APP"
codesign --verify --strict --verbose=2 "$APP" 2>&1 | sed 's/^/    /'
if [[ "$IDENTITY" != "-" ]]; then
  TEAM="$(codesign -dv --verbose=2 "$APP" 2>&1 | sed -n 's/^TeamIdentifier=\(.*\)$/\1/p' | head -n 1 || true)"
  echo "    team: ${TEAM:-unknown}"
  if codesign -dv --verbose=2 "$APP" 2>&1 | grep -q 'Signature=adhoc'; then
    echo "    error: still ad-hoc after signing with '$IDENTITY'" >&2
    exit 1
  fi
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
echo ""
echo "Open with:  open \"$DEST\""
echo "Look near the clock for: mic + “Dictate” (or the menu-bar << overflow)."
echo "On macOS Sequoia/Tahoe: Control Center / menu-bar edit mode can hide new items — drag ClipDictate back if needed."

if [[ "${CLIPDICTATE_OPEN:-1}" == "1" ]]; then
  open "$DEST"
  echo "==> Launched ClipDictate (look for “Dictate” in the menu bar)."
fi
