#!/usr/bin/env bash
# Assemble a ClipDictate.app into DIST_DIR (default: ./dist).
# Used by install-local.sh consumers and the GitHub Release DMG pipeline.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-release}"
DIST_DIR="${CLIPDICTATE_DIST_DIR:-$ROOT/dist}"
APP_NAME="ClipDictate.app"
APP="$DIST_DIR/$APP_NAME"
BUNDLE_ID="de.javan.ClipDictate"
PLIST_SRC="$ROOT/Packaging/Info.plist"
ICNS_SRC="$ROOT/Packaging/AppIcon.icns"
ENTITLEMENTS="$ROOT/Packaging/ClipDictate-local.entitlements"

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
require_file "$ENTITLEMENTS" "Local entitlements template"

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

echo "==> Assembling ${APP_NAME} in $DIST_DIR..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Copy Info.plist so optional version overrides never mutate Packaging/ in-repo.
cp "$PLIST_SRC" "$APP/Contents/Info.plist"
if [[ -n "${CLIPDICTATE_VERSION:-}" ]]; then
  echo "==> Setting CFBundleShortVersionString=${CLIPDICTATE_VERSION}"
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${CLIPDICTATE_VERSION}" "$APP/Contents/Info.plist"
fi
if [[ -n "${CLIPDICTATE_BUILD:-}" ]]; then
  echo "==> Setting CFBundleVersion=${CLIPDICTATE_BUILD}"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${CLIPDICTATE_BUILD}" "$APP/Contents/Info.plist"
fi

cp "$BIN" "$APP/Contents/MacOS/ClipDictate"
chmod +x "$APP/Contents/MacOS/ClipDictate"
cp "$ICNS_SRC" "$APP/Contents/Resources/AppIcon.icns"

if [[ -d "$ROOT/Resources" ]]; then
  rsync -a --exclude '.DS_Store' "$ROOT/Resources/" "$APP/Contents/Resources/"
fi

echo "APPL????" > "$APP/Contents/PkgInfo"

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
  if [[ "${CLIPDICTATE_ALLOW_ADHOC:-0}" == "1" ]]; then
    printf '%s\n' "-"
    return
  fi
  local auto
  auto="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development: .*\)".*/\1/p' | head -n 1 || true)"
  if [[ -n "$auto" ]]; then
    printf '%s\n' "$auto"
    return
  fi
  # Prefer Developer ID Application for distribution builds when present.
  auto="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application: .*\)".*/\1/p' | head -n 1 || true)"
  if [[ -n "$auto" ]]; then
    printf '%s\n' "$auto"
    return
  fi
  printf '%s\n' "-"
}

IDENTITY="$(resolve_codesign_identity)"
USE_TIMESTAMP="${CLIPDICTATE_CODESIGN_TIMESTAMP:-}"
TIMESTAMP_ARGS=()
if [[ "$IDENTITY" != "-" ]]; then
  if [[ -z "$USE_TIMESTAMP" ]]; then
    # Distribution / hardened-style: use secure timestamp when not ad-hoc.
    TIMESTAMP_ARGS=(--timestamp)
  elif [[ "$USE_TIMESTAMP" != "none" ]]; then
    TIMESTAMP_ARGS=(--timestamp="$USE_TIMESTAMP")
  else
    TIMESTAMP_ARGS=(--timestamp=none)
  fi
else
  TIMESTAMP_ARGS=(--timestamp=none)
fi

SIGN_OPTS=(--force --sign "$IDENTITY" --entitlements "$ENTITLEMENTS")
if [[ "$IDENTITY" != "-" && "${CLIPDICTATE_HARDENED_RUNTIME:-0}" == "1" ]]; then
  SIGN_OPTS+=(--options runtime)
fi
SIGN_OPTS+=("${TIMESTAMP_ARGS[@]}")

echo "==> Signing..."
echo "    identity: $IDENTITY"
if [[ "$IDENTITY" == "-" ]]; then
  echo "    warning: ad-hoc signing — Gatekeeper will warn; Mic/Input Monitoring may reset on rebuild." >&2
fi

codesign "${SIGN_OPTS[@]}" "$APP/Contents/MacOS/ClipDictate"
codesign "${SIGN_OPTS[@]}" "$APP"
codesign --verify --verbose=2 "$APP" 2>&1 | sed 's/^/    /' || true

if [[ "$IDENTITY" != "-" ]]; then
  TEAM="$(codesign -dv --verbose=2 "$APP" 2>&1 | sed -n 's/^TeamIdentifier=\(.*\)$/\1/p' | head -n 1 || true)"
  echo "    team: ${TEAM:-unknown}"
  if codesign -dv --verbose=2 "$APP" 2>&1 | grep -q 'Signature=adhoc'; then
    echo "    error: still ad-hoc after signing with '$IDENTITY'" >&2
    exit 1
  fi
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist")"
echo "==> Packaged: $APP"
echo "    bundle id: $BUNDLE_ID"
echo "    version:   $VERSION ($BUILD)"
echo "$APP"
