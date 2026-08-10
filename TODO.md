# ClipDictate TODO

Single living checklist. Order = priority.

| When | File |
|------|------|
| **Now** | this file |
| **Later** | [`TODO_APPSTORE.md`](TODO_APPSTORE.md) |

Agent skills: `verify-pipeline`, `local-install`, `workflow-smoke`, `macos-menubar-agent`.

---

## 1. Current / Next

- **Current (0.1.10):** Apple Development signing (Team `23KDS46W6C`) so Mic / Input Monitoring survive rebuilds. Identity: `Secrets/codesign-identity.txt`.
- **Next:** Grant permissions once on this signed build → smoke → mark daily-driver OK.
- **Ops:** `./scripts/install-local.sh` · `./scripts/verify.sh` · tag `v*` for DMG release

---

## 2. Permissions (this Mac)

- [ ] Microphone → System Settings → Privacy & Security → Microphone → ClipDictate
- [ ] Input Monitoring → Privacy & Security → Input Monitoring → ClipDictate
  - Missing from the list? Settings → **Reveal ClipDictate.app**, then click **+** and pick `~/Applications/ClipDictate.app`
- [ ] Optional: Launch at login (Settings toggle; needs packaged `.app`)
- [ ] Verify Launch at login after permissions

**Done when:** hold shortcut works from Notes/Slack without opening ClipDictate first.

---

## 3. Smoke (installed `.app`)

- [ ] Hold → speak → release → Copied → paste
- [ ] Short tap → “Recording too short” → Ready
- [ ] Missing/invalid key → clear error → idle
- [ ] Cleanup on/off behaves as expected
- [ ] Quit mid-transcribe → relaunch idle

---

## 4. Sign-off

- [ ] Daily-driver OK (permissions + one happy-path smoke)

---

## 5. Commands

```bash
./scripts/verify.sh
VERIFY_RUNTIME=1 ./scripts/verify.sh
./scripts/seed-local-api-key.sh
./scripts/install-local.sh
open ~/Applications/ClipDictate.app --args --show-settings
```

**Visibility:** look for **mic + “Dictate”** near the clock. Overflow / Control Center can hide extras — see skill `macos-menubar-agent`. App path: `~/Applications/ClipDictate.app`.

---

## Later

App Store, sandbox, StoreKit, fair-usage, BYOK → [`TODO_APPSTORE.md`](TODO_APPSTORE.md)  
Cost notes → [`docs/cost-roi-v2.md`](docs/cost-roi-v2.md)  
Cleanup prompt (reference) → [`docs/cleanup-prompt.md`](docs/cleanup-prompt.md)

### GitHub Releases (OSS download path)

- Tag `vX.Y.Z` (or run **Release** workflow_dispatch) → builds `ClipDictate-X.Y.Z.dmg`
- Optional secrets for Gatekeeper-clean builds: `DEVELOPER_ID_CERT_P12`, `DEVELOPER_ID_CERT_PASSWORD`, `DEVELOPER_ID_APP`, `KEYCHAIN_PASSWORD`, plus notarization `APPLE_ID` / `NOTARY_TEAM` / `NOTARY_PASSWORD`
- Without those secrets, CI publishes an **ad-hoc** DMG (right-click → Open on first launch)
