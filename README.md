# ClipDictate

**Talk. Release. Paste.**

ClipDictate is a macOS menu bar utility that turns speech into polished text and copies it to the clipboard so you can paste anywhere with `Cmd+V`.

[![CI](https://github.com/JavanXD/ClipDictate/actions/workflows/ci.yml/badge.svg)](https://github.com/JavanXD/ClipDictate/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

## Features

- Menu bar first (`mic` + **Dictate** status item; no Dock icon by default)
- Global press-and-hold shortcut (configurable)
- Tiny non-focus-stealing HUD
- OpenAI transcription + optional cleanup pass
- Local history of recent jobs
- API key stored encrypted in Application Support (no Keychain prompts on ad-hoc / Development builds)

## Requirements

- macOS 14+
- Xcode / Swift 5.10+ toolchain
- An [OpenAI API key](https://platform.openai.com/api-keys) with billing/credit for transcription models

> ChatGPT Plus/Pro is **not** the same as API billing. ClipDictate calls the OpenAI API directly.

## Quick start

```bash
git clone https://github.com/JavanXD/ClipDictate.git
cd ClipDictate

cp Secrets/openai_api_key.txt.example Secrets/openai_api_key.txt
# paste your sk-... key into that file (gitignored)

./scripts/verify.sh
./scripts/install-local.sh
```

Then grant **Microphone** and **Input Monitoring** once for `~/Applications/ClipDictate.app`.

Look near the clock for **mic + “Dictate”**.

### Signing tip (keeps TCC permissions across rebuilds)

Prefer an Apple Development certificate. The installer auto-detects one, or you can set:

```bash
cp Secrets/codesign-identity.txt.example Secrets/codesign-identity.txt
# e.g. Apple Development: Your Name (TEAMID)
```

Ad-hoc signing (`-`) works, but macOS will re-ask for Microphone / Input Monitoring after every rebuild.

## How it works

1. Hold the global shortcut (default: `Control + Space`) to record.
2. Release to stop; ClipDictate uploads audio to OpenAI transcription.
3. Optional cleanup runs as a second text-only pass.
4. Final text is copied to the clipboard. Paste with `Cmd+V`.

## Privacy

- Audio is sent only when you dictate.
- Transcription/cleanup use the configured OpenAI endpoint/model.
- Non-secret settings: `UserDefaults`.
- API key: encrypted local store (and optional gitignored `Secrets/openai_api_key.txt` for developers).
- Clipboard writes only after a successful final result.
- Transcript content is not logged by default.

## Project layout

| Path | Purpose |
|------|---------|
| `Sources/ClipDictate/` | App source |
| `Packaging/` | `Info.plist`, icons, local entitlements |
| `scripts/` | `verify.sh`, `install-local.sh`, `seed-local-api-key.sh` |
| `Tests/` | Unit tests |
| `Secrets/*.example` | Templates for local secrets (real files are gitignored) |
| `TODO_V1_StepByStep.md` | Product checklist |
| `TODO_LOCAL.md` | Maintainer local-install smoke |
| `TODO_APPSTORE.md` | Future App Store work |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Please read [SECURITY.md](SECURITY.md) before reporting vulnerabilities.

## License

MIT — see [LICENSE](LICENSE).
