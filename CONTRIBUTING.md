# Contributing to ClipDictate

Thanks for helping improve ClipDictate.

Please follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Development setup

1. macOS 14+ and a recent Xcode / Swift 5.10+ toolchain
2. Clone the repo
3. Optional local API key:

```bash
cp Secrets/openai_api_key.txt.example Secrets/openai_api_key.txt
${EDITOR:-nano} Secrets/openai_api_key.txt   # paste sk-...
./scripts/seed-local-api-key.sh
```

Or paste your key in Settings after install. *(Maintainer optional: `~/Projects/.secrets/clipdictate-openai.txt` — see [AGENTS.md](AGENTS.md).)*

4. Verify:

```bash
./scripts/verify.sh
```

5. Local `.app` install (recommended for hotkey / permission testing):

```bash
./scripts/install-local.sh
```

Use an **Apple Development** signing identity when possible so Microphone and Input Monitoring survive rebuilds.

For self-hosted speech backends (Custom server in Settings), see [`docs/self-hosted-speech.md`](docs/self-hosted-speech.md).

## Pull requests

- Keep changes focused. Prefer reliability of the hold → transcribe → clipboard path over new features.
- Run `./scripts/verify.sh` before opening a PR.
- For menu-bar / packaging changes, also run `VERIFY_RUNTIME=1 ./scripts/verify.sh` on a Mac.
- Do not commit secrets, API keys, or machine-specific signing identities.
- Mention install, packaging, or permission behavior changes in the PR description.

## Issues

Use GitHub Issues for bugs and feature ideas. Include macOS version, ClipDictate version or commit, and steps to reproduce. Security-sensitive reports go through [SECURITY.md](SECURITY.md), not a public issue.

## Agents (Cursor / automation)

See [AGENTS.md](AGENTS.md) for verify/dev-loop conventions, skills, TODO tracking, and release steps. After workflow or UI changes, prefer `./scripts/dev-loop.sh --runtime`; use `./scripts/agent-smoke.sh` for automated checks plus the manual smoke checklist.
