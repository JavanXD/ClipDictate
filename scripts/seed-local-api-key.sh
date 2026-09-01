#!/usr/bin/env bash
# Sync a local OpenAI key into Application Support for the installed .app.
#
# Read order (first valid wins):
#   ~/Projects/.secrets/clipdictate-openai.txt   (canonical)
#   Secrets/openai_api_key.txt                   (symlink OK)
#   $CLIPDICTATE_API_KEY_FILE
#   $CLIPDICTATE_OPENAI_API_KEY
#
# Writes the chosen key → canonical file + Application Support seed.
# Ensures Secrets/openai_api_key.txt symlinks to canonical when missing.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CANONICAL_KEY="${HOME}/Projects/.secrets/clipdictate-openai.txt"
REPO_SECRET="$ROOT/Secrets/openai_api_key.txt"
SUPPORT="${HOME}/Library/Application Support/ClipDictate"
APP_SUPPORT_SEED="${SUPPORT}/local-dev-openai-api-key"

mkdir -p "$ROOT/Secrets" "$(dirname "$CANONICAL_KEY")" "$SUPPORT"
chmod 700 "$SUPPORT" 2>/dev/null || true

# One-time migration: real in-repo file → canonical + symlink.
if [[ -f "$REPO_SECRET" && ! -L "$REPO_SECRET" ]]; then
  if [[ ! -f "$CANONICAL_KEY" ]]; then
    cp "$REPO_SECRET" "$CANONICAL_KEY"
    chmod 600 "$CANONICAL_KEY"
  fi
  mv "$REPO_SECRET" "${REPO_SECRET}.pre-secrets-migration.bak"
fi

if [[ ! -e "$REPO_SECRET" && -f "$CANONICAL_KEY" ]]; then
  ln -sf "$CANONICAL_KEY" "$REPO_SECRET"
fi

# Drop one-time migration backup once canonical store + symlink are in place.
MIGRATION_BAK="${REPO_SECRET}.pre-secrets-migration.bak"
if [[ -f "$MIGRATION_BAK" && -f "$CANONICAL_KEY" && -L "$REPO_SECRET" ]]; then
  rm -f "$MIGRATION_BAK"
fi

export CANONICAL_KEY REPO_SECRET APP_SUPPORT_SEED

python3 <<'PY'
import os, pathlib, re, urllib.request

canonical = pathlib.Path(os.environ["CANONICAL_KEY"])
repo_secret = pathlib.Path(os.environ["REPO_SECRET"])
app_seed = pathlib.Path(os.environ["APP_SUPPORT_SEED"])

def extract_key(text: str):
    m = re.search(r"sk-[A-Za-z0-9_\-]{20,}", text)
    return m.group(0) if m else None

def validate(key: str) -> bool:
    req = urllib.request.Request(
        "https://api.openai.com/v1/models",
        headers={"Authorization": f"Bearer {key}"},
        method="GET",
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            return resp.status == 200
    except Exception:
        return False

candidates = []
if canonical.is_file():
    candidates.append(("file", canonical, None))
if repo_secret.is_file():
    candidates.append(("file", repo_secret, None))
env_file = os.environ.get("CLIPDICTATE_API_KEY_FILE", "").strip()
if env_file:
    candidates.append(("file", pathlib.Path(env_file), None))
env_key = os.environ.get("CLIPDICTATE_OPENAI_API_KEY", "").strip()
if env_key:
    candidates.append(("env", None, env_key))

chosen = None
for kind, path, inline in candidates:
    if kind == "file":
        if not path.is_file():
            print(f"skip missing: {path}")
            continue
        key = extract_key(path.read_text(encoding="utf-8", errors="replace"))
        label = str(path)
    else:
        key = extract_key(inline or "")
        label = "CLIPDICTATE_OPENAI_API_KEY"
    if not key:
        print(f"skip no-key: {label}")
        continue
    if key.startswith("sk-replace"):
        print(f"skip placeholder: {label}")
        continue
    if not validate(key):
        print(f"skip invalid: {label}")
        continue
    chosen = (label, key)
    print(f"valid: {label}")
    break

if not chosen:
    raise SystemExit(
        "error: no valid OpenAI API key. Put one in "
        "~/Projects/.secrets/clipdictate-openai.txt "
        "(see Secrets/openai_api_key.txt.example)"
    )

label, key = chosen

canonical.parent.mkdir(parents=True, exist_ok=True)
canonical.write_text(key + "\n", encoding="utf-8")
os.chmod(canonical, 0o600)
print(f"canonical: {canonical}")

app_seed.parent.mkdir(parents=True, exist_ok=True)
app_seed.write_text(key + "\n", encoding="utf-8")
os.chmod(app_seed, 0o600)
print(f"app_support: {app_seed}")
PY

echo "==> OpenAI key canonical store: ~/Projects/.secrets/clipdictate-openai.txt"
echo "    Launch/install ClipDictate to load it into SecureSecretStore."
