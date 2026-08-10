---
name: local-install
description: >-
  Build, package, and install ClipDictate as a local macOS .app for personal daily use
  (typically ~/Applications). Use when the user asks to install locally, package an .app,
  fix launch-at-login / permissions for a personal build, refresh a device install, or
  work through TODO_LOCAL.md packaging/smoke items.
---

# ClipDictate local install

## Goal

A double-clickable (or Login Item–capable) **ClipDictate.app** on this Mac that survives reboot and has Microphone + Input Monitoring working — not merely `swift run`.

## Source of truth

Follow and update **`TODO_LOCAL.md`**. Product details: `TODO_V1_StepByStep.md`. Ignore App Store unless asked.

## Canonical packaging

- `Packaging/Info.plist` — bundle id, `LSUIElement`, `CFBundleIconFile`, mic usage string
- `Packaging/ClipDictate-local.entitlements` — **no sandbox** for personal Input Monitoring
- `Packaging/AppIcon.icns` (+ `AppIcon-1024.png` source)
- Do **not** revive root-level `Info.plist` / entitlements one-offs

## Preferred workflow

1. Read `TODO_LOCAL.md` Current / Next.
2. Ensure `Secrets/openai_api_key.txt` exists (gitignored) or run `./scripts/seed-local-api-key.sh`.
3. After code changes: `./scripts/verify.sh` (add `VERIFY_RUNTIME=1` for menu-bar probe).
4. `./scripts/install-local.sh` → `~/Applications/ClipDictate.app`.
5. Permissions: Microphone + Input Monitoring for **that** `.app` path.
6. Smoke: skill `workflow-smoke`.
7. Check off TODO items with evidence notes.

## Do / Don't

- **Do** keep one install path documented in `TODO_LOCAL.md`.
- **Do** kill older instances on launch so the installed app wins.
- **Do** keep activation `.accessory` (see skill `macos-menubar-agent`).
- **Do** sign with a stable Apple Development identity so Microphone / Input Monitoring survive rebuilds (`Secrets/codesign-identity.txt`).
- **Don't** treat App Store notarization as a blocker for personal use.
- **Don't** use ad-hoc signing for daily-driver installs if a Development cert exists.
- **Don't** commit `Secrets/openai_api_key.txt` or `Secrets/codesign-identity.txt`.
- **Don't** use Keychain for ad-hoc builds (use SecureSecretStore).

## When stuck

- `swift run` works but global hotkey does not → Input Monitoring / not a proper `.app`.
- Mic prompt never appears → missing usage description in the **bundled** Info.plist.
- Menu bar missing → skill `macos-menubar-agent`.
- Launch at login fails → needs packaged `.app` + `SMAppService`.

## Related

- `verify-pipeline`, `workflow-smoke`, `macos-menubar-agent`
