# ClipDictate TODO

Single living checklist. Order = priority.

| When | File |
|------|------|
| **Now** | this file |
| **Later** | [`TODO_APPSTORE.md`](TODO_APPSTORE.md) (maintainer notes for a possible store edition — not a product promise) |

---

## 1. Current / Next

- **Current (0.1.12 release prep on `main`):** Packaging **`0.1.12 (12)`** matches `CHANGELOG.md` — **do not push `v0.1.12` until the repo is public** and the pre-public audit is accepted. Then: `git tag -a v0.1.12 -m "ClipDictate 0.1.12"` && `git push origin v0.1.12` → Release workflow publishes DMG + `.sha256` (ad-hoc unless Developer ID / notarization secrets exist).
- **Next (human-only smokes — cannot be automated in CI):** Manual smoke: offline/network fail → Retry from History → Copied; Reveal opens pending `.m4a`. **Transcribe only** vs **trigger-phrase** spoken-instruction modes (your voice on the installed `.app`). Cloudflare Worker URL + secret → Check → hold→clipboard. Optional: self-hosted Custom server dictation; **reboot** after Launch at login. After going public: Settings → Updates → Check once (verify against live Releases).
- [x] Pre-public secret scan wiring (gitleaks config + CI job). *(.gitleaks.toml; full-history `gitleaks` job in `ci.yml`; local gitleaks + trufflehog 3.88.30 clean on 32 commits — 2026-12-17)*
- **Local, not released yet (microphone work, 2026-11-12):** OpenAI default transcription **`gpt-transcribe`** (legacy 4o-transcribe family shut off **2027-02-26** — see [`docs/openai-model-deprecations.md`](docs/openai-model-deprecations.md); forced one-shot remap kept). Prompt-injection handling (Settings → **Spoken instructions**). Copied HUD + menu bar polish. Speech API: OpenAI default, Groq, **Cloudflare** (Worker URL + secret; Whisper + optional GLM/Llama cleanup), **Custom server**. Settings **Updates** (public GitHub Releases only — no PAT). **Pending audio + Retry transcription** after network/timeout failures (History + menu bar; Reveal in Finder). **Disk-space preflight** (block &lt;200 MB; warn &lt;1 GB; out-of-space ≠ mic denied). **FIFO re-record while processing** (hold again during Transcribing/Cleaning up; clipboard replace in speak order; soft cap 5). **Microphone selection/test + same-hold fallback** using device-specific capture and mono 24 kHz WAV. Typical install: `~/Applications/ClipDictate.app` — **0.1.12 (12)** matches Packaging / CHANGELOG; no new tag or remote release.
- **Local install (2026-11-12):** **0.1.12 (12)** at `~/Applications/ClipDictate.app` includes the copy-button and Retry-icon/spinner fixes, retaining the microphone crash fix. Installed/release linker UUID `BD3C5B39-03E5-383B-82EB-B243B4193830` matches; bundle signature and resources verified again. `check-local.sh` found a running ClipDictate process; this does not prove a successful dictation. `/Applications/ClipDictate.app` is a symlink to that app, not another copy. Removed obsolete `dist/ClipDictate.app` (**0.1.10**) on 2026-11-11. Earlier filesystem/Spotlight inventory found no other accessible copies; macOS-protected locations and backups could not be exhaustively checked. Changes remain local and uncommitted on `main`.
- **Next:** Launch the installed app and run Bluetooth/microphone smoke below, then offline/network fail → Retry from History → Copied; Reveal opens pending `.wav` (older recordings may be `.m4a`). Manual smoke of both spoken-instruction modes. Hold→clipboard on Cloudflare (personal Worker URL + secret). Optional: **reboot** after Launch at login. *(OpenAI `gpt-transcribe` migration smoke cancelled — user declined.)* Optional: Settings → Updates → Check once releases are public (quiet failure until then).
- **Automation blocker (rechecked 2026-11-12):** Computer Use still lacks both macOS Accessibility and Screen Recording permissions. No UI/voice/Bluetooth smoke or live menu-bar probe was performed in this pass; the already-installed app was not relaunched. Grant both permissions in System Settings → Privacy & Security before an agent-driven UI check.
- [x] Bound the optional login-item health query to five seconds so `check-local.sh` and default `agent-smoke.sh` cannot hang there. Failed/timed-out queries report registration as unknown, not unregistered. *(2026-11-12: registered, absent, exit-7 and stalled query fixtures all PASS; real query times out with WARN and the health check finishes.)*
- [x] Retry uses an icon and per-job spinner/disabled state in History and the menu-bar card. Busy/missing-audio attempts show a HUD message. *(Installed build above; `testNetworkFailureKeepsPendingAudioAndRetrySucceeds` covers progress-state lifecycle.)*
- [ ] Visual/interaction smoke: Retry → spinner → Copied, and offline Retry → visible failure → another Retry succeeds without losing the recording. *(UI permissions above are missing; unit tests do not establish this installed-app result.)*
- [x] One visible copy icon per history/menu-bar entry; a different original is available by right-click. Previously both stored variants produced near-identical icons, including when their trimmed text was identical. *(`HistoryStoreTests` covers original-option eligibility; `AppModelWorkflowTests` verifies original/result/error copying and blank-result fallback; 223 tests PASS, release installed and build/signature/resources verified 2026-11-12)*
- [ ] Visual smoke: History → one copy icon; click copies the displayed result, right-click → Copy raw transcript copies a different original. *(Automated action/clipboard-service tests pass; installed-app UI check blocked by permissions above.)*
- [x] Microphone selection and local audio test; fallback to built-in on start failure or initially silent input during the same hold. *(`MicrophoneCaptureTests`, `MicrophonePCMFileWriterTests`, `SettingsStoreTests`, microphone cases in `AppModelWorkflowTests`; 0.1.12 installed/build/signature verified 2026-11-11; real Bluetooth smoke remains open below)*
- [x] Install health distinguishes re-signing from a different build and rejects invalid bundle signatures. *(`scripts/check-local.sh`: matching linker UUIDs PASS; tampered isolated app copy correctly rejected; `install-local.sh` now fails on signature verification errors)*
- [ ] Manual smoke: connect Bluetooth headphones, Settings → Microphone → test the selected input; verify silent/unavailable input switches to the built-in mic during the same hold, then hold→clipboard. *(0.1.11 failed: stale 16 kHz Bluetooth engine format after switching to 48 kHz built-in input, with an uncaught tap exception; replaced by AVCaptureSession in 0.1.12. Crash reports also contain SwiftUI tooltip frames, so an independent framework issue is not ruled out. Hardware smoke on the replacement build is still unverified.)*
- [x] FIFO re-record while previous take still transcribes/cleans up. *(`AppStateMachine` pipeline queue + drain; recording HUD wins; unit tests in `AppModelWorkflowTests`; soft cap 5 → `pipelineQueueFull`)*
- [x] Manual smoke: hold → release → immediate re-hold during Transcribing/Cleaning up → both results land on clipboard in speak order *(2026-11-09: user confirmed working on installed `.app`)*
- [x] Keep failed-take audio and allow Retry transcription. *(`PendingAudioStore` + `TranscriptJob.pendingAudioFileName`; `retryTranscription`; History/menu-bar Retry + Reveal; unit tests in `AppModelWorkflowTests` / `PendingAudioStoreTests`)*
- [x] Disk-full must not report as microphone denied. *(`AppError.insufficientDiskSpace` + `DiskSpace` preflight/warn/map; unit tests `DiskSpaceTests` / workflow preflight)*
- [x] In-app update check from GitHub Releases (public only). *(`UpdateCheckService` unauthenticated `GET …/releases/latest`; Settings Updates card minimal; no PAT/token store; 401/403/404 → quiet one-liner; unit tests `UpdateCheckServiceTests`)*
- [x] Robustness against OpenAI model deprecations. *(`OpenAIModelCatalog` + one-shot UserDefaults remap + live `/models` resolve + `AppError.modelUnavailable`; TTS unused — no impact; transcription defaults migrated to `gpt-transcribe`; unit tests in `OpenAIModelCatalogTests` / `OpenAIAPIErrorTests`)*
- [x] Manual smoke: OpenAI `gpt-transcribe` hold→Copied→paste after install/migrate *(cancelled: user declined manual smoke for this migration; code + unit covered)*
- [x] Spoken instructions are not executed unless opted in. *(verbatim default + verbatim transcription prompt + nonce-fenced cleanup prompt + `VerbatimGuard`; `SpokenInstructionMode`, `SpokenInstructionParser`, `CleanupPromptBuilder`, docs `docs/prompt-injection.md`; 160 unit tests PASS 2026-09-03)*
- [ ] Manual smoke: **Transcribe only** — say "write an email to Tom about the delay" → clipboard holds those words, not an email *(unit-covered; needs your voice on the installed `.app`)*
- [ ] Manual smoke: **Trigger phrase** — Settings → Spoken instructions → trigger mode → say "Tom is late again. Instruction: turn this into a short polite email" → clipboard holds the email *(unit-covered; needs your voice + a cleanup-capable chat model)*
- [x] Fix Settings card with no icon. *(`mic.badge.waveform` is not an SF Symbol → `waveform.badge.mic`; Transcription model card, both API-key branches)*
- [x] Regression guard for silent icon typos. *(`SystemSymbolNameTests` scans `Sources/ClipDictate/**` for `systemImage:` / `systemName:` / `systemSymbolName:` literals and resolves each via `NSImage`)*
- **Docs:** Self-hosted OSS + Cloudflare Worker → [`docs/self-hosted-speech.md`](docs/self-hosted-speech.md). CF adapter spec → [`docs/specs/cloudflare-workers-stt.md`](docs/specs/cloudflare-workers-stt.md) *(implemented 2026-09-03)*.
- [x] Cloudflare as Speech API provider (Whisper + cleanup LLM) via example Worker. *(app picker + `examples/cloudflare-speech-worker`)*
- [x] Usage panel in Settings + History month summary. *(shipped 0.1.11; `SettingsView` Usage card, `UsageStore`)*
- [x] 2-minute recording cap with soft warn + 3…2…1 HUD countdown. *(shipped 0.1.11; `RecordingLimits` + `AppStateMachine`)*
- [x] Deploy example Worker + API smoke (models, WAV + AAC `.m4a` transcribe, Llama/GLM chat). *(2026-09-03: Workers AI adapter live; Bearer required; unauth `/v1/models` → 401. Personal URL/secret stay out of git.)*
- [ ] Manual smoke: Settings → Cloudflare → Worker URL + secret → Check → hold→clipboard *(API path verified; in-app Check + dictate still needs you)*
- [ ] Optional manual smoke: one self-hosted stack (e.g. Speaches or LocalAI) with Custom server — Settings → Auto off → Speech API → Check → dictation *(doc only; not verified in this session)*.
- **Ops:** `./scripts/install-local.sh` · `./scripts/verify.sh` · `./scripts/dev-loop.sh --runtime` · `./scripts/agent-smoke.sh` · tag `v*` for DMG release
  - Verify PASS (**223 tests**) via `./scripts/verify.sh`; `./scripts/check-local.sh` finishes despite the stalled macOS login-item query. Installed/release UUID `BD3C5B39-03E5-383B-82EB-B243B4193830`, signature/resources and `/Applications` symlink rechecked. Only the health script/docs changed this pass; no app reinstall or UI launch. *(2026-11-12)*
  - Verify PASS (**223 tests**) via `./scripts/verify.sh`; refreshed **0.1.12 (12)** via `CLIPDICTATE_OPEN=0 CLIPDICTATE_SEED_API_KEY=0 ./scripts/install-local.sh release`. Installed/release UUIDs match; `codesign --verify --strict` and resource comparison pass. *(2026-11-12; no UI launch or runtime smoke due to missing permissions)*
  - Verify PASS (**219 tests**) via `./scripts/verify.sh`; **0.1.12 (12)** installed via `CLIPDICTATE_OPEN=0 CLIPDICTATE_SEED_API_KEY=0 ./scripts/install-local.sh release`. `./scripts/check-local.sh` confirmed matching build IDs and valid signature/resources, but its optional `sfltool dumpbtm` login-item query stalled and was stopped; independent installed resource comparison also passed. *(2026-11-11; app not launched, runtime smoke blocked as above)*
  - Verify PASS (204 tests) *(2026-11-09, FIFO re-record queue; `./scripts/dev-loop.sh --runtime` — runtime OK, status item visible)*
  - `VERIFY_RUNTIME=1` PASS via `./scripts/dev-loop.sh --runtime` *(2026-11-09, FIFO re-record queue; `runtime OK — status item visible`)*
  - `v0.1.11` tagged; CI/release green *(73a7b0c: Node 24–compatible GitHub Actions)*
  - **`v0.1.12` tag prepared on `main` — push tag after public flip** *(not pushed by release agent)*
  - Happy-path hold→clipboard confirmed by user *(manual: user confirmed working 2026-09-01)*
  - Installed `~/Applications/ClipDictate.app` (menu bar popover + Copied HUD + recording timer) via `VERIFY_RUNTIME=1` *(2026-09-01)*
  - Agent tooling: `AGENTS.md`, `scripts/agent-smoke.sh`, skill `globe-fn-setup` *(2026-09-01)*
  - HistoryStore + cleanup/teardown workflow unit tests *(this batch)*

---

## 1b. Needs your decision

- [ ] **Transcription model vs. hard verbatim guarantee.** Default is now **`gpt-transcribe`** (OpenAI’s recommended file STT; also chat-style with `prompt`). The verbatim `prompt` makes answering-the-audio unlikely, not impossible. Options:
  - **Keep `gpt-transcribe`** + verbatim prompt — recommended path until OpenAI changes again *(current)*
  - **Prefer `whisper-1` while it lasts** (OpenAI shutoff **2027-02-26**) or Groq/Cloudflare Whisper — cannot follow instructions; weaker punctuation/formatting
  - **Leave it to you per session** — add a Settings hint next to Transcription model explaining the tradeoff instead of changing the default
- [x] **Stay on legacy OpenAI IDs until shutoff?** *(decided 2026-10-12: **keep forced one-shot remap** — do not revert / do not make opt-in / do not allow legacy-until-shutoff as the install path. Settings can still list legacy IDs while `/v1/models` does; migration flag `openaiTranscriptionMigration_v1` stays as shipped.)*

---

## 1c. Known limits (prompt injection)

Accepted, documented in [`docs/prompt-injection.md`](docs/prompt-injection.md) — no action unless you want it changed:

- `VerbatimGuard` compares model output against the transcript, so it only protects the **cleanup pass**. With cleanup off there is nothing to compare, and the verbatim transcription `prompt` is the only defense. Raw transcript is always kept as the fallback.
- No `prompt` is sent to Whisper-family models on purpose: there it means "preceding context" and can be echoed into the transcript.
- Trigger-phrase mode turns the microphone into a command channel — speech that is not yours can change the result while you hold the key. Warned in the Settings card.
- Guard thresholds (length ratio, word retention) are heuristics. A short generated reply that happens to reuse your wording can pass.

---

## 2. Permissions (local install)

- [x] Microphone → System Settings → Privacy & Security → Microphone → ClipDictate *(manual: user confirmed working 2026-09-01 — hold→transcribe requires Mic)*
- [x] Input Monitoring → Privacy & Security → Input Monitoring → ClipDictate *(manual: user confirmed working 2026-09-01 — hold shortcut requires Input Monitoring)*
  - Missing from the list? Settings → **Reveal ClipDictate.app**, then click **+** and pick the installed `.app`
- [x] Optional: Launch at login (Settings toggle; needs packaged `.app`) *(registered in login items — `sfltool` + `check-local.sh` 2026-09-01)*
- [ ] Verify Launch at login after reboot *(toggle + registration verified; full reboot smoke optional manual)*

**Done when:** hold shortcut works from Notes/Slack without opening ClipDictate first. *(met for Mic + Input Monitoring via working dictation)*

---

## 3. Smoke (installed `.app`)

Run `./scripts/agent-smoke.sh` for automated checks + this checklist.

- [x] Hold → speak → release → Copied → paste *(manual: user confirmed working 2026-09-01)*
- [x] Menu bar popover stays fully on-screen when Dictate is flush right *(manual: user confirmed 2026-09-01)*
- [ ] Short tap → “Recording too short” → Ready *(unit-covered: `AppModelWorkflowTests.testShortTapRecordingTooShortGoesToError`; installed-app smoke still pending)*
- [ ] Missing/invalid key → clear error → idle *(unit-covered: `testMissingAPIKeyPreflightGoesToError`, `AppErrorTests`; installed-app smoke still pending)*
- [ ] Cleanup on/off behaves as expected *(unit-covered: `AppModelWorkflowTests.testCleanupDisabledSkipsCleanupAndCopiesRaw`, `testCleanupEnabledRunsCleanupAndCopiesCleanedText`; installed-app smoke still pending)*
- [ ] Quit mid-transcribe → relaunch idle *(unit-covered: `testTeardownDuringTranscribingAbortsAndReturnsIdle`, `testFreshModelStartsIdle`; installed-app quit/relaunch still pending)*
- [ ] Transcription network fail keeps audio; Retry recovers *(unit-covered: `testNetworkFailureKeepsPendingAudioAndRetrySucceeds`, `testDeleteHistoryJobRemovesPendingAudio`; installed-app offline → Retry / Reveal still pending)*

---

## 4. Sign-off

- [ ] Reconfirm daily-driver OK on **0.1.12** with Bluetooth connected. *(Previous happy-path sign-off: user confirmed working 2026-09-01; Bluetooth failure/crash reported 2026-11-11. Replacement build is installed, but current hardware smoke is pending.)*

---

## 5. Commands

```bash
./scripts/verify.sh
VERIFY_RUNTIME=1 ./scripts/verify.sh
./scripts/dev-loop.sh --runtime
./scripts/check-local.sh
./scripts/agent-smoke.sh
./scripts/seed-local-api-key.sh
./scripts/install-local.sh
open ~/Applications/ClipDictate.app --args --show-settings
```

**Visibility:** look for **mic + “Dictate”** near the clock. Overflow / Control Center can hide extras. App path: `~/Applications/ClipDictate.app`.

---

## Later

Possible App Store / sandbox / StoreKit notes (maintainer only) → [`TODO_APPSTORE.md`](TODO_APPSTORE.md)  
Usage estimate rates → [`docs/usage-estimates.md`](docs/usage-estimates.md)  
Self-hosted speech backends → [`docs/self-hosted-speech.md`](docs/self-hosted-speech.md)  
Cloudflare Workers STT (spec) → [`docs/specs/cloudflare-workers-stt.md`](docs/specs/cloudflare-workers-stt.md)  
Cleanup prompt (reference) → [`docs/cleanup-prompt.md`](docs/cleanup-prompt.md)

### GitHub Releases (download path)

- In-app **Updates** check is unauthenticated public Releases only (no PAT in Settings). Maintainer: publish releases (or make the repo public) for Check to succeed.
- Tag `vX.Y.Z` (or run **Release** workflow_dispatch) → builds `ClipDictate-X.Y.Z.dmg`
- Optional secrets for Gatekeeper-clean builds: `DEVELOPER_ID_CERT_P12`, `DEVELOPER_ID_CERT_PASSWORD`, `DEVELOPER_ID_APP`, `KEYCHAIN_PASSWORD`, plus notarization `APPLE_ID` / `NOTARY_TEAM` / `NOTARY_PASSWORD`
- Without those secrets, CI publishes an **ad-hoc** DMG (right-click → Open on first launch)
