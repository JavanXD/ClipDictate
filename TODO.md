# ClipDictate TODO

Single living checklist. Order = priority.

| When | File |
|------|------|
| **Now** | this file |
| **Later** | [`TODO_APPSTORE.md`](TODO_APPSTORE.md) (maintainer notes for a possible store edition — not a product promise) |

---

## 1. Current / Next

- **Current (0.1.11):** Defaults: push-to-talk **Globe / Fn (hold)**; recording max **2 min** with soft warn + **3…2…1** HUD countdown before auto-release. Local **Usage** estimates in Settings. Workflow unit tests + HTTP retry tests; shortcut changes blocked while busy; usage ledger writes only after non-empty clipboard result. Typical install path: `~/Applications/ClipDictate.app`.
- **Next:** Optional manual: Usage panel after one dictation; 2-min hold countdown smoke; reboot after Launch at login. Tag `v0.1.11` for DMG when ready (`git tag v0.1.11 && git push origin v0.1.11`).
- **Ops:** `./scripts/install-local.sh` · `./scripts/verify.sh` · `./scripts/dev-loop.sh --runtime` · `./scripts/agent-smoke.sh` · tag `v*` for DMG release
  - Verify PASS (70 tests) *(verified: 2026-09-01)*
  - Happy-path hold→clipboard confirmed by user *(manual: user confirmed working 2026-09-01)*
  - Installed `~/Applications/ClipDictate.app` (0.1.11) via `./scripts/dev-loop.sh --runtime` *(2026-09-01)*
  - `VERIFY_RUNTIME=1` PASS — menu-bar status item visible, app kept running *(verified: VERIFY_RUNTIME=1 2026-09-01, menu bar visible)*
  - Agent tooling: `AGENTS.md`, `scripts/agent-smoke.sh`, skill `globe-fn-setup` *(2026-09-01)*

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
- [x] Short tap → “Recording too short” → Ready *(unit: `AppModelWorkflowTests.testShortTapRecordingTooShortGoesToError`; optional manual)*
- [x] Missing/invalid key → clear error → idle *(unit: `testMissingAPIKeyPreflightGoesToError`, `AppErrorTests`; optional manual invalid key)*
- [ ] Cleanup on/off behaves as expected
- [ ] Quit mid-transcribe → relaunch idle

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
Cleanup prompt (reference) → [`docs/cleanup-prompt.md`](docs/cleanup-prompt.md)

### GitHub Releases (download path)

- Tag `vX.Y.Z` (or run **Release** workflow_dispatch) → builds `ClipDictate-X.Y.Z.dmg`
- Optional secrets for Gatekeeper-clean builds: `DEVELOPER_ID_CERT_P12`, `DEVELOPER_ID_CERT_PASSWORD`, `DEVELOPER_ID_APP`, `KEYCHAIN_PASSWORD`, plus notarization `APPLE_ID` / `NOTARY_TEAM` / `NOTARY_PASSWORD`
- Without those secrets, CI publishes an **ad-hoc** DMG (right-click → Open on first launch)
