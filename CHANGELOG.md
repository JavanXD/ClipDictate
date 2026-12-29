# Changelog

All notable changes to ClipDictate are documented here.

## [Unreleased]

- Local health checks stop a stalled macOS login-item query after five seconds and distinguish query failures from an unregistered login item.

- Retry is now an icon (`arrow.clockwise`) in History and the menu-bar card. While a retry runs it shows a spinner and is disabled (no double retries); busy or missing-audio cases show a HUD message instead of doing nothing, and a failed retry keeps the recording and error on the row.
- History and the menu-bar last-job card now show one copy icon per entry. Right-click it to copy the original when it differs from the edited result; the tooltip explains this option. Blank edited results correctly fall back to the original text when copying.
- **Bluetooth recording crash fix.** Replaced the engine tap that kept a stale 16 kHz format when switching to the 48 kHz MacBook input with device-specific `AVCaptureSession` audio. Capture output converts to mono 24 kHz PCM WAV (about 5.8 MB for the two-minute maximum). No system-wide input change.
- A microphone that delivers no frames falls back during startup. Silent input is monitored while holding; a built-in fallback is announced in the HUD/Settings and remembered for subsequent takes. If no input works, recording stops with a specific error instead of waiting until release.
- Local install checks compare linker build IDs when packaging changes the executable's signature, avoiding false "different build" warnings. Invalid bundle signatures now fail installation and health checks.
- **Microphone input controls.** Settings now lists available inputs, lets you test the selected mic, and saves the choice. If that device cannot start, recording automatically falls back to the built-in mic (without changing macOS’s system-wide input).
- Recording refuses to upload a silent take. Short silent taps still report “Recording too short,” not a broken microphone.

## [0.1.12] — 2026-12-17

Ship everything since **v0.1.11** (22 commits on `main`) as the first public-release build. After you make the repository public, tag **`v0.1.12`** (do not push the tag until the pre-public audit is accepted) to publish the DMG and SHA256 checksum via [.github/workflows/release.yml](.github/workflows/release.yml).

- **Re-record while the previous take is still processing.** After release, transcription/cleanup continue on a FIFO queue (soft cap 5) so you can hold again immediately. Each finished take still **replaces** the clipboard in speak order. While you are already recording the next take, clipboard updates stay silent so the recording HUD wins.
- **Disk almost full no longer looks like a microphone problem.** Recording preflight blocks when free space is under 200 MB (`Disk almost full`), warns in the recording HUD under 1 GB (`Low disk space`), and maps Cocoa/POSIX out-of-space write failures to that error instead of “Microphone access required.”
- **Failed transcriptions keep the recording.** After a network/timeout (or similar) failure, audio stays under Application Support so History and the menu-bar last-job card can **Retry** the upload or **Reveal** the file in Finder. Successful copy deletes the pending file; deleting/clearing History does too. Error text adds “Retry from History.” when audio was kept.
- Settings **Updates** card: Check for updates via public GitHub Releases (`GET …/releases/latest` on `JavanXD/ClipDictate`), version compare, release/DMG links, and a quiet menu-bar badge when something newer is available. No GitHub token / PAT in Settings — failures stay one quiet line.
- **OpenAI transcription default is now `gpt-transcribe`.** OpenAI is retiring `gpt-4o-mini-transcribe` / `gpt-4o-transcribe` / `whisper-1` on **2027-02-26**. Existing OpenAI installs get a one-shot remap of those IDs; Settings still lists legacy models while `/v1/models` does. Missing / `model_not_found` errors map to **Model unavailable** and open Settings. Fixed-language hints for `gpt-transcribe` use the `languages` field. Maintainer note: [`docs/openai-model-deprecations.md`](docs/openai-model-deprecations.md). *(TTS deprecations do not affect ClipDictate — STT only.)*
- **Spoken instructions are no longer executed by accident.** Saying "write an email about the delay" used to put a generated email on the clipboard — even with cleanup off, because `gpt-4o-mini-transcribe` is a chat model and answers audio that sounds like a request. New Settings card **Spoken instructions** with two modes: **Transcribe only** (default — your words, verbatim) and **Run instructions after a trigger phrase** (opt-in; speech after e.g. "instruction:" runs as an instruction over the content before it). Four defenses: a verbatim `prompt` for chat-style transcription models (never for Whisper, which echoes it), the transcript fenced as untrusted data with a per-request random token, explicit instruction routing, and a **verbatim guard** that discards cleanup output which no longer resembles what was said and copies your words instead. Discarded results and detected instructions show up in History. Background: [`docs/prompt-injection.md`](docs/prompt-injection.md).
- Settings: the **Transcription model** card had no icon — `mic.badge.waveform` is not an SF Symbol (component order swapped), so SwiftUI rendered nothing without warning. Now `waveform.badge.mic`, with a test that resolves every `systemImage` / `systemName` / `systemSymbolName` literal in the app sources so a typo cannot ship silently again.
- Speech API: **Cloudflare** preset (Worker URL + secret). Same OpenAI `/v1` adapter as Groq/Custom — Whisper via `@cf/openai/whisper-large-v3-turbo` (`whisper-1` alias) and optional cleanup via GLM Flash / Llama. Example Worker: [`examples/cloudflare-speech-worker`](examples/cloudflare-speech-worker). Do not point the app at `api.cloudflare.com/.../ai/run`.
- Self-hosted speech guide: [`docs/self-hosted-speech.md`](docs/self-hosted-speech.md) — LocalAI, Speaches, whisper.cpp, LiteLLM, vLLM, Cloudflare Worker, and ClipDictate Custom server settings.
- Copied HUD is a clipboard toast: green **Copied to clipboard**, the result as a quoted snippet in body color, and **Paste with ⌘V**. Recording HUD shows a live elapsed timer (`0:12`). Settings → Preview HUD shows the success toast.
- Settings **Dictate** card (always visible): current shortcut as a keycap, hold→copy→⌘V, Globe/Fn Keyboard Settings link, and Preview HUD. HUD/sound toggles stay available in Auto mode.
- Menu bar popover: shortcut keycap, this-month usage, setup-gap banner, live recording timer / copied snippet + ⌘V, last-copy card with paste hint. Status item tints Rec / Copied / Error and shows a shortcut tooltip. Right-click adds History and Preview HUD. Popover stays on-screen when the extra is flush with the right edge of the display.
- Speech API adapter: **OpenAI** remains the default. Local OpenAI key: copy `Secrets/openai_api_key.txt.example` → `Secrets/openai_api_key.txt` (or paste in Settings). Settings can switch to **Groq** or a **custom server** (one address + optional key + Check). Custom URLs are normalized (`host:port` → `http://…/v1`), reject `file://` / `javascript:`, and warn on public HTTP. If `/models` is missing, dictation still uses `whisper-1` — no `local-model` field. **Custom cleanup:** same server URL; chat models from `/models` when listed, otherwise default `gpt-4o-mini`. Cleanup toggle explains when the server lacks `POST /chat/completions`. Groq cleanup uses listed Llama models. Speech API stays visible in Auto mode. Usage USD estimates stay OpenAI-only.
- **Release hygiene:** `.gitleaks.toml` + CI **gitleaks** scan on full git history; GitHub Release attaches `ClipDictate-<version>.dmg.sha256` next to the DMG; security posture script and hardened-runtime packaging paths unchanged.

## [0.1.11] — 2026-09-01

- Settings **Usage** card (and a History month summary): local OpenAI spend estimates from transcription + cleanup, plus a savings comparison vs a typical dictation subscription (~$15/mo). Reset clears the local estimates only.
- Default push-to-talk is now **Globe / Fn (hold)** (including Auto mode defaults). Existing installs keep their saved shortcut until changed or Auto mode is re-applied. If the key still does nothing, set System Settings → Keyboard → “Press Globe key to” to **Do Nothing**, and turn off the system Dictation shortcut if it steals the key.
- Recording max hold is **2 minutes**; HUD soft-warns ~15s early, then shows an intentional **3…2…1** countdown before auto-release → transcribe (audio is not dropped).
- Workflow robustness: usage estimates record only after a non-empty clipboard result; shortcut changes / hotkey restart are blocked while recording/transcribing; empty cleaned text no longer shadows raw.
- Unit tests for AppModel workflow (mocks), transcript corrections, and OpenAI HTTP retries.

## [0.1.10] — 2026-08-10

- Settings UX: collapsed setup when complete, quieter API health copy, Auto mode hides advanced tuning
- History UX: compact 2-line rows with copy/delete positioning
- README screenshots
- GitHub Release pipeline: tag `v*` → DMG download
