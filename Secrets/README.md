# Local secrets (do not commit real keys)

## OpenAI API key

```bash
cp Secrets/openai_api_key.txt.example Secrets/openai_api_key.txt
# paste sk-... then:
./scripts/seed-local-api-key.sh
```

`openai_api_key.txt` is **gitignored**.

## Code signing identity (optional)

Keeps Microphone / Input Monitoring across rebuilds:

```bash
cp Secrets/codesign-identity.txt.example Secrets/codesign-identity.txt
# e.g. Apple Development: Your Name (TEAMID)
```

`codesign-identity.txt` is **gitignored**. `./scripts/install-local.sh` also auto-detects an Apple Development identity when present.
