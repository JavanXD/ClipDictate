#!/usr/bin/env bash
# Ensure Secrets/openai_api_key.txt exists (gitignored) and sync it for the installed app.
#
# Sources (first valid wins):
#   Secrets/openai_api_key.txt
#   $CLIPDICTATE_API_KEY_FILE
#   $CLIPDICTATE_OPENAI_API_KEY (env value written into the secret files)
#
# Always copies the chosen key → Application Support for the .app.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEFAULT_SECRETS_KEY="${HOME}/Projects/.secrets/clipdictate-openai.txt"
REPO_SECRET="$ROOT/Secrets/openai_api_key.txt"
SUPPORT="${HOME}/Library/Application Support/ClipDictate"
APP_SUPPORT_SEED="${SUPPORT}/local-dev-openai-api-key"

# Prefer canonical store when repo secret is absent (symlink or missing file).
if [[ ! -f "${REPO_SECRET}" && -f "${DEFAULT_SECRETS_KEY}" ]]; then
  REPO_SECRET="${DEFAULT_SECRETS_KEY}"
fi

mkdir -p "$ROOT/Secrets" "$SUPPORT"
chmod 700 "$SUPPORT" 2>/dev/null || true

export ROOT REPO_SECRET APP_SUPPORT_SEED

python3 <<'PY'
import os, pathlib, re, urllib.request, urllib.error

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
        "error: no valid OpenAI API key. Put one in Secrets/openai_api_key.txt "
        "(see Secrets/openai_api_key.txt.example)"
    )

label, key = chosen

repo_secret.parent.mkdir(parents=True, exist_ok=True)
repo_secret.write_text(key + "\n", encoding="utf-8")
os.chmod(repo_secret, 0o600)
print(f"repo_secret: {repo_secret}")

app_seed.parent.mkdir(parents=True, exist_ok=True)
app_seed.write_text(key + "\n", encoding="utf-8")
os.chmod(app_seed, 0o600)
print(f"app_support: {app_seed}")
PY

echo "==> Local-dev API key is in Secrets/openai_api_key.txt (gitignored)."
echo "    Launch/install ClipDictate to load it into SecureSecretStore."
