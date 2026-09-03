# ClipDictate TODO

Single living checklist. Order = priority.

| When | File |
|------|------|
| **Now** | this file |
| **Later** | [`TODO_APPSTORE.md`](TODO_APPSTORE.md) (maintainer notes for a possible store edition — not a product promise) |

---

## 1. Current / Next

- **Current (0.1.11 + unreleased):** Copied HUD + menu bar polish. Speech API: OpenAI default, Groq, **Cloudflare** (Worker URL + secret; Whisper + optional GLM/Llama cleanup), **Custom server**. Typical install: `~/Applications/ClipDictate.app`.
- **Next:** Hold→clipboard on Cloudflare (personal Worker URL + secret). Optional: **reboot** after Launch at login.
- **Docs:** Self-hosted OSS + Cloudflare Worker → [`docs/self-hosted-speech.md`](docs/self-hosted-speech.md). CF adapter spec → [`docs/specs/cloudflare-workers-stt.md`](docs/specs/cloudflare-workers-stt.md) *(implemented 2026-09-03)*.
- [x] Cloudflare as Speech API provider (Whisper + cleanup LLM) via example Worker. *(app picker + `examples/cloudflare-speech-worker`)*
- [x] Usage panel in Settings + History month summary. *(shipped 0.1.11; `SettingsView` Usage card, `UsageStore`)*
- [x] 2-minute recording cap with soft warn + 3…2…1 HUD countdown. *(shipped 0.1.11; `RecordingLimits` + `AppStateMachine`)*
- [x] Deploy example Worker + API smoke (models, WAV + AAC `.m4a` transcribe, Llama/GLM chat). *(2026-09-03: Workers AI adapter live; Bearer required; unauth `/v1/models` → 401. Personal URL/secret stay out of git.)*
- [ ] Manual smoke: Settings → Cloudflare → Worker URL + secret → Check → hold→clipboard *(API path verified; in-app Check + dictate still needs you)*
- [ ] Optional manual smoke: one self-hosted stack (e.g. Speaches or LocalAI) with Custom server — Settings → Auto off → Speech API → Check → dictation *(doc only; not verified in this session)*.
- **Ops:** `./scripts/install-local.sh` · `./scripts/verify.sh` · `./scripts/dev-loop.sh --runtime` · `./scripts/agent-smoke.sh` · tag `v*` for DMG release
  - Verify PASS (121 tests) *(2026-09-03, Cloudflare provider + example Worker; `./scripts/dev-loop.sh --runtime`)*
  - `VERIFY_RUNTIME=1` PASS via `./scripts/dev-loop.sh --runtime` *(2026-09-03, Cloudflare Settings wiring — app left running)*
  - `v0.1.11` tagged; CI/release green *(73a7b0c: Node 24–compatible GitHub Actions)*
  - Happy-path hold→clipboard confirmed by user *(manual: user confirmed working 2026-09-01)*
  - Installed `~/Applications/ClipDictate.app` (menu bar popover + Copied HUD + recording timer) via `VERIFY_RUNTIME=1` *(2026-09-01)*
  - Agent tooling: `AGENTS.md`, `scripts/agent-smoke.sh`, skill `globe-fn-setup` *(2026-09-01)*
  - HistoryStore + cleanup/teardown workflow unit tests *(this batch)*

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
- [x] Short tap → “Recording too short” → Ready *(unit: `AppModelWorkflowTests.testShortTapRecordingTooShortGoesToError`; optional manual)*
- [x] Missing/invalid key → clear error → idle *(unit: `testMissingAPIKeyPreflightGoesToError`, `AppErrorTests`; optional manual invalid key)*
- [x] Cleanup on/off behaves as expected *(unit: `AppModelWorkflowTests.testCleanupDisabledSkipsCleanupAndCopiesRaw`, `testCleanupEnabledRunsCleanupAndCopiesCleanedText`; optional manual)*
- [x] Quit mid-transcribe → relaunch idle *(unit: `testTeardownDuringTranscribingAbortsAndReturnsIdle`, `testFreshModelStartsIdle`; relaunch idle = fresh `AppModel` starts `.idle`; optional manual Quit during transcribe)*

---

## 4. Sign-off

- [x] Daily-driver OK (permissions + one happy-path smoke) *(manual: user confirmed working 2026-09-01)*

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

- Tag `vX.Y.Z` (or run **Release** workflow_dispatch) → builds `ClipDictate-X.Y.Z.dmg`
- Optional secrets for Gatekeeper-clean builds: `DEVELOPER_ID_CERT_P12`, `DEVELOPER_ID_CERT_PASSWORD`, `DEVELOPER_ID_APP`, `KEYCHAIN_PASSWORD`, plus notarization `APPLE_ID` / `NOTARY_TEAM` / `NOTARY_PASSWORD`
- Without those secrets, CI publishes an **ad-hoc** DMG (right-click → Open on first launch)
