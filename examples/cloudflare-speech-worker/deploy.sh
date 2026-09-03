#!/usr/bin/env bash
# Deploy from a /tmp copy. This repo path contains a literal "*"
# (*.rasok.at), which wrangler/esbuild treats as a glob.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
STAGE="$(mktemp -d /tmp/clipdictate-speech.XXXXXX)"
cleanup() { rm -rf "$STAGE"; }
trap cleanup EXIT

mkdir -p "$STAGE/src"
cp "$ROOT/wrangler.jsonc" "$STAGE/"
cp "$ROOT/src/index.ts" "$STAGE/src/"

cd "$STAGE"
npx --yes wrangler@4.128.0 deploy "$@"
