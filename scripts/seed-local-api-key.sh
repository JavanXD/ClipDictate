#!/usr/bin/env bash
# Sync a local OpenAI key into Application Support for the installed .app.
#
# Read order (first valid wins):
#   Secrets/openai_api_key.txt                   (repo-local or symlink)
#   $CLIPDICTATE_API_KEY_FILE
#   $CLIPDICTATE_OPENAI_API_KEY
#   ~/Projects/.secrets/clipdictate-openai.txt   (maintainer fallback only)
#
# Writes the chosen key → Application Support seed.
# Maintainer convenience: if ~/Projects/.secrets/clipdictate-openai.txt already
# exists (or repo secret symlinks to it), keeps that store in sync too.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MAINTAINER_KEY="${HOME}/Projects/.secrets/clipdictate-openai.txt"
REPO_SECRET="$ROOT/Secrets/openai_api_key.txt"
SUPPORT="${HOME}/Library/Application Support/ClipDictate"
APP_SUPPORT_SEED="${SUPPORT}/local-dev-openai-api-key"

mkdir -p "$ROOT/Secrets" "$SUPPORT"
chmod 700 "$SUPPORT" 2>/dev/null || true

# Maintainer convenience: optional repo symlink when canonical store already exists.
if [[ ! -e "$REPO_SECRET" && -f "$MAINTAINER_KEY" ]]; then
  ln -sf "$MAINTAINER_KEY" "$REPO_SECRET"
fi

export MAINTAINER_KEY REPO_SECRET APP_SUPPORT_SEED

python3 <<'PY'
import os, pathlib, re, urllib.request

maintainer = pathlib.Path(os.environ["MAINTAINER_KEY"])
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
if maintainer.is_file():
    candidates.append(("file", maintainer, None))

chosen = None
chosen_path = None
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
    chosen_path = path if kind == "file" else None
    print(f"valid: {label}")
    break

if not chosen:
    raise SystemExit(
        "error: no valid OpenAI API key. Copy Secrets/openai_api_key.txt.example "
        "to Secrets/openai_api_key.txt, paste your sk-... key, and re-run. "
        "Or paste a key in Settings after launch."
    )

label, key = chosen

app_seed.parent.mkdir(parents=True, exist_ok=True)
app_seed.write_text(key + "\n", encoding="utf-8")
os.chmod(app_seed, 0o600)
print(f"app_support: {app_seed}")

sync_maintainer = (
    maintainer.is_file()
    or (chosen_path is not None and chosen_path.resolve() == maintainer.resolve())
    or (repo_secret.is_symlink() and repo_secret.resolve() == maintainer.resolve())
)
if sync_maintainer:
    maintainer.parent.mkdir(parents=True, exist_ok=True)
    maintainer.write_text(key + "\n", encoding="utf-8")
    os.chmod(maintainer, 0o600)
    print(f"maintainer: {maintainer}")
PY

echo "==> OpenAI key seeded into Application Support."
echo "    Launch/install ClipDictate to load it into SecureSecretStore."
