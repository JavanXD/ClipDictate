<p align="center">
  <img src="docs/images/icon-256.png" alt="ClipDictate icon" width="128" height="128">
</p>

<h1 align="center">ClipDictate</h1>

<p align="center"><strong>Talk. Release. Paste.</strong></p>

<p align="center">
  A macOS menu bar utility that turns speech into polished text and copies it to your clipboard — paste anywhere with <code>Cmd+V</code>.
</p>

<p align="center">
  <a href="https://github.com/JavanXD/ClipDictate/actions/workflows/ci.yml"><img src="https://github.com/JavanXD/ClipDictate/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-5.10%2B-orange" alt="Swift 5.10+">
</p>

<p align="center">
  <img src="docs/images/menubar-dictate.png" alt="ClipDictate in the menu bar" width="340">
</p>

---

## Screenshots

<p align="center">
  <img src="docs/images/menubar-popover.png" alt="Menu bar popover" width="380">
  &nbsp;
  <img src="docs/images/settings.png" alt="Settings — setup complete" width="320">
</p>

<p align="center">
  <img src="docs/images/settings-advanced.png" alt="Settings — advanced options" width="320">
  &nbsp;
  <img src="docs/images/history.png" alt="History window" width="420">
</p>

## Why ClipDictate?

Most dictation tools try to insert text into the focused app. ClipDictate keeps it simple:

1. **Hold** a global shortcut to record  
2. **Release** to transcribe (OpenAI)  
3. Optional **cleanup** for punctuation and readability  
4. Text lands on the **clipboard** — you paste when you’re ready  

No focus stealing. No surprise insertion. Works in any app that accepts paste.

## Features

- **Menu bar first** — mic + **Dictate** status item; no Dock icon by default  
- **Press-and-hold** global shortcut (configurable; default `Control + Space`)  
- **Tiny HUD** that never steals keyboard focus  
- **OpenAI** transcription + optional cleanup presets / custom instructions  
- **Auto mode** — sensible defaults; turn off only when you want to tune models, language, or shortcuts  
- **Local history** of recent jobs (copy / delete)  
- **API key** stored encrypted in Application Support (no Keychain prompts on Development / ad-hoc builds)  
- **Launch at login** via `SMAppService` (packaged `.app`)

## Requirements

- macOS 14+
- Xcode / Swift 5.10+ toolchain
- An [OpenAI API key](https://platform.openai.com/api-keys) with **API billing credit** for transcription

> ChatGPT Plus / Pro is **not** the same as API billing. ClipDictate calls the OpenAI API directly.

## Quick start

### Download (easiest)

Download the latest `ClipDictate-x.x.x.dmg` from the [Releases](../../releases) page, open it, and drag **ClipDictate** to Applications.

> **First launch warning:** if macOS shows _"ClipDictate can't be opened because it is from an unidentified developer"_, right-click the app icon and choose **Open**. You only need to do this once. Notarized builds (Developer ID secrets configured in CI) skip this prompt.

Then:

1. Look near the clock for **mic + “Dictate”**
2. Grant **Microphone** and **Input Monitoring**
3. Open Settings and paste an OpenAI API key with billing credit

### Build from source

```bash
git clone https://github.com/JavanXD/ClipDictate.git
cd ClipDictate

cp Secrets/openai_api_key.txt.example Secrets/openai_api_key.txt
# paste your sk-... key into that file (gitignored)

./scripts/verify.sh
./scripts/install-local.sh
```

Grant **Microphone** and **Input Monitoring** once for `~/Applications/ClipDictate.app`.

### Make a release DMG locally

```bash
./scripts/package-dmg.sh
# → dist/ClipDictate-<version>.dmg
```

Tagging `v*` on GitHub runs [.github/workflows/release.yml](.github/workflows/release.yml) and publishes the DMG to Releases (ad-hoc unless Developer ID + notarization secrets are set).

### Signing tip (keeps permissions across rebuilds)

Prefer an Apple Development certificate for local daily builds. The installer auto-detects one, or set:

```bash
cp Secrets/codesign-identity.txt.example Secrets/codesign-identity.txt
# e.g. Apple Development: Your Name (TEAMID)
```

Ad-hoc signing (`-`) works, but macOS will re-ask for Microphone / Input Monitoring after every rebuild.

## How it works

```text
Hold shortcut → record → release → OpenAI transcribe
                 → optional cleanup → clipboard → Cmd+V
```

1. Hold the global shortcut to record.  
2. Release to stop; ClipDictate uploads audio for transcription.  
3. Optional cleanup runs as a second text-only pass.  
4. Final text is copied. Paste with `Cmd+V` wherever you need it.

## Privacy

- Audio is sent only when you dictate.  
- Transcription / cleanup use the configured OpenAI endpoint and models.  
- Non-secret settings live in `UserDefaults`.  
- API key: encrypted local store (plus optional gitignored `Secrets/openai_api_key.txt` for developers).  
- Clipboard writes only after a successful final result.  
- Transcript content is not logged by default.

## Project layout

| Path | Purpose |
|------|---------|
| `Sources/ClipDictate/` | App source |
| `Packaging/` | `Info.plist`, icons, local entitlements |
| `scripts/` | `verify.sh`, `install-local.sh`, `package-app.sh`, `package-dmg.sh` |
| `docs/images/` | README screenshots |
| `docs/cleanup-prompt.md` | Cleanup system prompt reference |
| `docs/cost-roi-v2.md` | App Store pricing notes |
| `Secrets/*.example` | Templates for local secrets (real files are gitignored) |
| `CHANGELOG.md` | Release notes source for GitHub Releases |
| `TODO.md` | Open work (permissions, smoke, daily-driver) |
| `TODO_APPSTORE.md` | Future App Store / monetization |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Please read [SECURITY.md](SECURITY.md) before reporting vulnerabilities.

Ideas that help most right now: reliability of the hold → transcribe → clipboard path, clearer permission UX, and packaging edge cases on recent macOS.

## License

MIT — see [LICENSE](LICENSE).
