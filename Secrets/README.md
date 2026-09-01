# Local secrets (do not commit real keys)

Canonical store: `~/Projects/.secrets/clipdictate-openai.txt` (mode `600`). This repo uses a **symlink** at `Secrets/openai_api_key.txt` when migrated.

## OpenAI API key

```bash
# Option A — canonical file (recommended)
${EDITOR:-nano} ~/Projects/.secrets/clipdictate-openai.txt   # paste sk-...
./scripts/seed-local-api-key.sh

# Option B — repo-local (gitignored)
cp Secrets/openai_api_key.txt.example Secrets/openai_api_key.txt
# paste sk-... then:
./scripts/seed-local-api-key.sh
```

`openai_api_key.txt` is **gitignored** (symlink OK).

## Code signing identity (optional)

Keeps Microphone / Input Monitoring across rebuilds:

```bash
cp Secrets/codesign-identity.txt.example Secrets/codesign-identity.txt
# e.g. Apple Development: Your Name (TEAMID)
```

`codesign-identity.txt` is **gitignored**. `./scripts/install-local.sh` also auto-detects an Apple Development identity when present.
