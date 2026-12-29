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
2. **Release** to transcribe (OpenAI by default)  
3. Optional **cleanup** for punctuation and readability  
4. Text lands on the **clipboard** — you paste when you’re ready  

No focus stealing. No surprise insertion. Works in any app that accepts paste.

## Features

- **Menu bar first** — mic + **Dictate** status item; no Dock icon by default  
- **Press-and-hold** global shortcut (configurable; default **Globe / Fn (hold)**). If the key does nothing, set Keyboard → “Press Globe key to” → **Do Nothing** and turn off system Dictation on the Globe key.
- **2-minute recording cap** — soft HUD warning ~15s before the limit, then an intentional **3…2…1** countdown before auto-release → transcribe (audio is not dropped)  
- **Tiny HUD** that never steals keyboard focus — on success, shows a short **quoted snippet** of what was copied
- **Speech APIs** — **OpenAI** by default. Settings can switch to **Groq**, **Cloudflare** (your Worker), or a **custom server**. The server must speak OpenAI `POST /audio/transcriptions`; optional cleanup uses the same URL with `POST /chat/completions`. Each provider stores its own key; your local OpenAI key is left alone.  
- **Self-hosted / free** — run LocalAI, Speaches, whisper.cpp, or LiteLLM on your Mac or LAN; or deploy the [Cloudflare Worker example](examples/cloudflare-speech-worker) for Workers AI Whisper + cleanup. See [`docs/self-hosted-speech.md`](docs/self-hosted-speech.md). Groq’s free cloud tier is also available as a preset when you prefer not to host.  
- **Spoken instructions stay text** — say “write an email about the delay” and you get those words, not a generated email. Chat-style transcription models otherwise answer audio that sounds like a request, even with cleanup off. Opt in via Settings → **Spoken instructions** → trigger-phrase mode when you *do* want a spoken instruction carried out. Details: [`docs/prompt-injection.md`](docs/prompt-injection.md)
- **Auto mode** — sensible defaults; turn off only when you want to tune models, language, or shortcuts  
- **Local history** of recent jobs (copy / delete). Click the copy icon for the result; right-click it to copy the original when the edited text differs.
- **Usage estimates** — local OpenAI spend in Settings (this month / all-time), plus a savings comparison vs a typical dictation subscription (~$15/mo); reset clears local estimates only  
- **API key** stored encrypted in Application Support (no Keychain prompts on Development / ad-hoc builds)  
- **Launch at login** via `SMAppService` (packaged `.app` only — not `swift run`)

## Requirements

- macOS 14+
- Xcode / Swift 5.10+ toolchain
- An API for transcription. **OpenAI** is the default ([API key](https://platform.openai.com/api-keys) with **API billing credit**). Groq, a Cloudflare Worker, and OpenAI-compatible local servers are optional in Settings.

The interface is English. Partial German, French, and Spanish translations exist; missing phrases stay in English.

> ChatGPT Plus / Pro is **not** the same as API billing. The default provider calls the OpenAI API directly.

## Quick start

### Download (easiest)

Download the latest `ClipDictate-x.x.x.dmg` from **[GitHub Releases](https://github.com/JavanXD/ClipDictate/releases/latest)** (requires a **public** repository — while the repo is private, use **Build from source** below). Verify the download with the matching `ClipDictate-x.x.x.dmg.sha256` file when provided. Open the DMG and drag **ClipDictate** to Applications.

> **First launch warning:** if macOS shows _"ClipDictate can't be opened because it is from an unidentified developer"_, right-click the app icon and choose **Open**. You only need to do this once. Notarized builds (Developer ID secrets configured in CI) skip this prompt.

Then:

1. Look near the clock for **mic + “Dictate”** (overflow / Control Center can hide extras)
2. Grant **Microphone** and **Input Monitoring** for the installed app
3. Open Settings and paste an OpenAI API key with billing credit (or pick Groq / **Cloudflare** / **Custom server**)
4. Optional: enable **Launch at login** under Settings → Startup (packaged app only)

In Settings → **Microphone**, choose an input or keep **System default**, then use **Test microphone** and speak when prompted. If the selected device cannot start, delivers no frames, or remains silent at the beginning of a take, ClipDictate tries the built-in microphone. The fallback is shown in the HUD/Settings and saved as the new input; Bluetooth playback stays connected. Recordings use mono 24 kHz PCM WAV (up to about 5.8 MB for two minutes).

**Globe / Fn default:** if hold does nothing, set System Settings → Keyboard → “Press Globe key to” → **Do Nothing**, and disable the system Dictation shortcut on the Globe key.

### Build from source

```bash
git clone https://github.com/JavanXD/ClipDictate.git
cd ClipDictate

# Option A (recommended): repo-local key file (gitignored)
cp Secrets/openai_api_key.txt.example Secrets/openai_api_key.txt
${EDITOR:-nano} Secrets/openai_api_key.txt   # paste sk-...
./scripts/seed-local-api-key.sh

# Option B: paste your key in Settings after install (no file needed)

./scripts/verify.sh
./scripts/install-local.sh
# or full loop: build, install, launch, optional menu-bar probe:
./scripts/dev-loop.sh --runtime
```

Grant **Microphone** and **Input Monitoring** once for `~/Applications/ClipDictate.app`.

**Developer shortcuts**

| Script | Purpose |
|--------|---------|
| `./scripts/dev-loop.sh [--runtime]` | verify → install release `.app` → launch (optional menu-bar probe) |
| `./scripts/open-local.sh` | open installed app (`--args --show-settings` for Settings) |
| `./scripts/check-local.sh` | non-destructive install health (version, build IDs, signature/resources, login item; login query times out after 5 seconds with a warning) |
| `./scripts/agent-smoke.sh` | verify + check-local + manual smoke checklist for releases |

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
Hold shortcut → record → release → transcribe (OpenAI by default)
                 → optional cleanup → clipboard → Cmd+V
```

1. Hold the global shortcut to record (max **2 minutes**; countdown before auto-release).  
2. Release to stop; ClipDictate uploads audio to the configured speech API, asking for a verbatim transcript.  
3. Optional cleanup runs as a second text-only pass, with the transcript fenced as untrusted data.  
4. Final text is copied — but only if it still resembles what you said. Paste with `Cmd+V` wherever you need it.

## Privacy

- Audio is sent only when you dictate.  
- Transcription / cleanup use the **provider you selected** (OpenAI by default, or Groq / Cloudflare / a custom server). Cloudflare and Custom use one `http://` or `https://` address for transcribe; optional cleanup uses the same base URL when the server supports chat completions.  
- Non-secret settings live in `UserDefaults`.  
- API keys: encrypted local store, **one slot per provider**. For local builds, copy `Secrets/openai_api_key.txt.example` → `Secrets/openai_api_key.txt` (gitignored) or paste in Settings.  
- Clipboard writes only after a successful final result.  
- Transcript content is not logged by default.  
- Speech is treated as untrusted input: commands you dictate are not executed unless you turn on trigger-phrase mode. See [`docs/prompt-injection.md`](docs/prompt-injection.md).

## Project layout

| Path | Purpose |
|------|---------|
| `Sources/ClipDictate/` | App source |
| `Packaging/` | `Info.plist`, icons, local entitlements |
| `scripts/` | `verify.sh`, `install-local.sh`, `dev-loop.sh`, `check-local.sh`, `open-local.sh`, `agent-smoke.sh`, `package-app.sh`, `package-dmg.sh` |
| `docs/images/` | README screenshots |
| `docs/cleanup-prompt.md` | Cleanup + spoken-instruction prompt reference |
| `docs/prompt-injection.md` | Why spoken commands are not executed, and how to opt in |
| `docs/usage-estimates.md` | How in-app usage estimates are calculated |
| `docs/self-hosted-speech.md` | OSS / self-hosted OpenAI-compatible speech backends, plus Cloudflare Worker |
| `examples/cloudflare-speech-worker/` | Workers AI adapter (Whisper + cleanup LLM) |
| `AGENTS.md` | Agent / automation onboarding (verify, skills, release) |
| `Secrets/*.example` | Templates for local secrets (real files are gitignored) |
| `CHANGELOG.md` | Release notes source for GitHub Releases |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md). Please read [SECURITY.md](SECURITY.md) before reporting vulnerabilities.

Bugs and ideas: [GitHub Issues](https://github.com/JavanXD/ClipDictate/issues). The most useful contributions are reliability of the hold → transcribe → clipboard path, clearer permission UX, and packaging edge cases on recent macOS.

## License

MIT — see [LICENSE](LICENSE).
