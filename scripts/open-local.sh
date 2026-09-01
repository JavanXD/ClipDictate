#!/usr/bin/env bash
set -euo pipefail
APP="${CLIPDICTATE_INSTALL_DIR:-$HOME/Applications}/ClipDictate.app"
exec open "$APP" "$@"
