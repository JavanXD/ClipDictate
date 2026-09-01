# Local secrets (do not commit real keys)

## OpenAI API key

```bash
cp Secrets/openai_api_key.txt.example Secrets/openai_api_key.txt
${EDITOR:-nano} Secrets/openai_api_key.txt   # paste sk-...
./scripts/seed-local-api-key.sh
```

Or paste your key in **Settings** after launch (no file needed).

`openai_api_key.txt` is **gitignored** (symlink OK).

## Code signing identity (optional)

Keeps Microphone / Input Monitoring across rebuilds:

```bash
cp Secrets/codesign-identity.txt.example Secrets/codesign-identity.txt
# e.g. Apple Development: Your Name (TEAMID)
```

`codesign-identity.txt` is **gitignored**. `./scripts/install-local.sh` also auto-detects an Apple Development identity when present.

## Maintainer note

Repo maintainer may optionally use `~/Projects/.secrets/clipdictate-openai.txt` with a symlink at `Secrets/openai_api_key.txt` — see [AGENTS.md](../AGENTS.md). Clone/download users should use the repo-local file above.
