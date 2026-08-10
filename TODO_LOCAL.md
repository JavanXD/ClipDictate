# ClipDictate — Maintainer local-install TODO

Maintainer checklist for a workable personal `.app` on a development Mac.
Public product tracking lives in `TODO_V1_StepByStep.md`. App Store: `TODO_APPSTORE.md`.

Agent guidance: skills `verify-pipeline`, `local-install`, `workflow-smoke`, `macos-menubar-agent`.

## Current / Next

- **Current (0.1.10):** Installs now prefer **Apple Development** signing (Team `23KDS46W6C`) so Microphone / Input Monitoring stop resetting every rebuild. Ad-hoc was the cause. Identity: `Secrets/codesign-identity.txt` (gitignored).
- **Next:** Grant Mic + Input Monitoring **once** on this Development-signed build, then permissions §B + smoke §C.
- **Ops:** `./scripts/install-local.sh` · `./scripts/verify.sh`

---

## A. Package a real `.app` (blocker for “installed”)

- [x] Decide stable **bundle identifier** — **`de.javan.ClipDictate`**
- [x] Tracked packaging templates in `Packaging/` only
- [x] `scripts/install-local.sh` → `~/Applications` + `/Applications` symlink
- [x] Ad-hoc sign by default; no App Sandbox for personal builds
- [x] Double-click / open starts menu bar app
- [x] Settings opens at most once *(single-flight `presentSettings`)*
- [x] Finder app icon *(AppIcon.icns + CFBundleIconFile; install validates)*
- [x] Menu bar *(AppKit `MenuBarStatusItemController`; autosave `ClipDictate`; text+mic; no activation-policy flips)*
- [x] Local-dev API key via **`Secrets/openai_api_key.txt`** (gitignored) + SecureSecretStore seed
- [ ] Verify `Launch at login` from Settings after permissions *(user)*

Definition of done (A):
- [x] Installed and launchable without Xcode.

---

## B. First-run permissions (this Mac) — **your turn**

- [ ] Microphone: System Settings → Privacy & Security → Microphone → ClipDictate
- [ ] Input Monitoring: Privacy & Security → Input Monitoring → ClipDictate
  - If missing from the list: click **+** and choose `~/Applications/ClipDictate.app` (Settings → “Reveal ClipDictate.app”).
- [x] OpenAI API key *(auto from `Secrets/openai_api_key.txt`; re-seed with `./scripts/seed-local-api-key.sh`)*
- [ ] Optional: Launch at login

Definition of done (B):
- [ ] Hold shortcut works from Notes/Slack without opening ClipDictate first.

---

## C. Smoke gate (installed app)

- [ ] Happy path: hold → speak → release → Copied → paste
- [ ] Short tap → “Recording too short” → Ready
- [ ] Missing/invalid key → clear error → idle
- [ ] Cleanup on/off behaves as expected
- [ ] Quit mid-transcribe → relaunch idle

---

## D / E

- [x] Single install command (`./scripts/install-local.sh`)
- [x] Automated verify pipeline (`./scripts/verify.sh` + tests + CI)
- [x] Lessons skill `macos-menubar-agent` (prevent menu-bar / packaging regressions)
- [ ] Mark daily-driver OK after you complete B + one happy-path smoke

---

## Quick commands

```bash
./scripts/verify.sh
VERIFY_RUNTIME=1 ./scripts/verify.sh
./scripts/seed-local-api-key.sh
./scripts/install-local.sh
open ~/Applications/ClipDictate.app --args --show-settings
```

## Visibility notes

- Look for **mic + “Dictate”** near the clock.
- If missing: menu-bar overflow / ⌘-drag; Sequoia/Tahoe Control Center can hide third-party extras (`Visible Item-N = 0`). See skill `macos-menubar-agent`.
- App: **`~/Applications/ClipDictate.app`** (+ `/Applications` symlink).
