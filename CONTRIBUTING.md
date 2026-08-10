# Contributing to ClipDictate

Thanks for helping improve ClipDictate.

## Development setup

1. macOS 14+ and a recent Xcode / Swift 5.10+ toolchain
2. Clone the repo
3. Optional local API key:

```bash
cp Secrets/openai_api_key.txt.example Secrets/openai_api_key.txt
# paste a real `sk-...` key (file is gitignored)
./scripts/seed-local-api-key.sh
```

4. Verify:

```bash
./scripts/verify.sh
```

5. Personal `.app` install (recommended for hotkey / TCC testing):

```bash
./scripts/install-local.sh
```

Use an **Apple Development** signing identity when possible so Microphone and Input Monitoring survive rebuilds.

## Pull requests

- Keep changes focused; prefer reliability of the hold → transcribe → clipboard path over new features.
- Run `./scripts/verify.sh` before opening a PR.
- For menu-bar / packaging changes, also run `VERIFY_RUNTIME=1 ./scripts/verify.sh` on a Mac.
- Do not commit secrets, API keys, or machine-specific signing identities.
- Update the relevant tracker when behavior changes (`TODO_V1_StepByStep.md` for product; `TODO_LOCAL.md` is maintainer install smoke).

## Code of conduct

Be respectful. Assume good intent. No harassment or personal attacks.
