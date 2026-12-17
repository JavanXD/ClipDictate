#!/usr/bin/env bash
# Fail if security-hardening settings in-repo are weakened. Runs on Linux/macOS (no Swift).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

failures=0

fail() {
  echo "posture FAIL: $*" >&2
  failures=$((failures + 1))
}

ok() {
  echo "posture OK: $*"
}

# --- GitHub Actions ---
for workflow in .github/workflows/*.yml; do
  [[ -f "$workflow" ]] || continue
  base="$(basename "$workflow")"
  if grep -qE 'pull_request_target:' "$workflow"; then
    fail "$base must not use pull_request_target"
  fi
  if ! grep -qE '^permissions:' "$workflow"; then
    fail "$base must declare top-level permissions"
  fi
  if grep -E 'uses:\s*actions/[^@]+@v[0-9]+' "$workflow" | grep -qvE '@[0-9a-f]{40}'; then
    # Any actions/*@vN without a 40-char SHA on the same line
    if grep -qE 'uses:\s*actions/[^@]+@v[0-9]+\s*$' "$workflow"; then
      fail "$base: third-party actions must be pinned to a full commit SHA"
    fi
  fi
  if grep -q 'actions/checkout@' "$workflow" && ! grep -q 'persist-credentials: false' "$workflow"; then
    fail "$base: checkout steps need persist-credentials: false"
  fi
done

if [[ -f .github/workflows/ci.yml ]] && ! grep -qE 'contents: read' .github/workflows/ci.yml; then
  fail "ci.yml must set contents: read at workflow scope"
fi

# --- Dependabot ---
if [[ ! -f .github/dependabot.yml ]]; then
  fail "missing .github/dependabot.yml"
else
  for eco in github-actions npm swift; do
    if ! grep -q "package-ecosystem: \"$eco\"" .github/dependabot.yml && ! grep -q "package-ecosystem: '$eco'" .github/dependabot.yml; then
      fail "dependabot.yml must watch $eco"
    fi
  done
  ok "dependabot ecosystems"
fi

# --- Wrangler example Worker ---
WRANGLER="$ROOT/examples/cloudflare-speech-worker/wrangler.jsonc"
if [[ ! -f "$WRANGLER" ]]; then
  fail "missing $WRANGLER"
else
  if ! grep -q '"preview_urls"[[:space:]]*:[[:space:]]*false' "$WRANGLER"; then
    fail "wrangler.jsonc must set preview_urls: false"
  fi
  if ! grep -q '"enabled"[[:space:]]*:[[:space:]]*true' "$WRANGLER"; then
    fail "wrangler.jsonc must enable observability"
  fi
  if grep -qE '"limits"[[:space:]]*:' "$WRANGLER"; then
    fail "wrangler.jsonc must not set a limits block (Free plan cpu_ms upload)"
  fi
  if grep -qE '"vars"' "$WRANGLER" && grep -q 'CLIPDICTATE_API_KEY' "$WRANGLER"; then
    fail "wrangler.jsonc must not put CLIPDICTATE_API_KEY in vars"
  fi
  if grep -qE '"workers_dev"[[:space:]]*:[[:space:]]*false' "$WRANGLER"; then
    if grep -rq 'workers\.dev' "$ROOT/Sources" 2>/dev/null; then
      fail "workers_dev:false requires no workers.dev references under Sources/"
    fi
    ok "workers_dev false and Sources clean"
  else
    ok "workers_dev not disabled (first-deploy workers.dev still allowed)"
  fi
fi

# --- macOS packaging ---
if ! grep -q 'NSAllowsLocalNetworking' "$ROOT/Packaging/Info.plist"; then
  fail "Info.plist missing NSAllowsLocalNetworking"
fi
if ! grep -q 'CLIPDICTATE_HARDENED_RUNTIME' "$ROOT/.github/workflows/release.yml"; then
  fail "release.yml must set CLIPDICTATE_HARDENED_RUNTIME for DMG"
fi
if ! grep -q -- '--options runtime' "$ROOT/scripts/package-app.sh"; then
  fail "package-app.sh must support hardened runtime (--options runtime)"
fi
if ! grep -q 'package-app.sh' "$ROOT/scripts/install-local.sh"; then
  fail "install-local.sh must delegate packaging to package-app.sh (hardened runtime opt-in)"
fi

# --- Secrets gitignore ---
for pattern in 'Secrets/openai_api_key.txt' '.env' 'examples/**/.dev.vars'; do
  if ! grep -qF "$pattern" "$ROOT/.gitignore"; then
    fail ".gitignore must ignore $pattern"
  fi
done
ok "gitignore secret patterns"

# --- Worker source posture ---
WORKER_SRC="$ROOT/examples/cloudflare-speech-worker/src/index.ts"
if [[ -f "$WORKER_SRC" ]]; then
  if ! grep -q 'function secureEqual' "$WORKER_SRC"; then
    fail "worker must use constant-time secureEqual for bearer auth"
  fi
  if grep -qE 'console\.(log|debug|info)\(.*transcript' "$WORKER_SRC"; then
    fail "worker must not log transcript content"
  fi
  ok "worker auth + logging posture"
fi

echo ""
if [[ "$failures" -gt 0 ]]; then
  echo "security-posture: $failures check(s) failed" >&2
  exit 1
fi
echo "security-posture: all checks passed"
exit 0