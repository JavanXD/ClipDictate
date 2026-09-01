---
name: globe-fn-setup
description: >-
  Configure macOS and ClipDictate so the default Globe / Fn push-to-talk shortcut works.
  Use when the hold key does nothing, conflicts with system Dictation, or after fresh install
  on a Mac with a Globe key.
---

# Globe / Fn push-to-talk setup

## Default shortcut

ClipDictate 0.1.11+ defaults to **Globe / Fn (hold)** (`HotkeyShortcut.Preset.globeFnHold`). Existing installs keep their saved shortcut until changed or Auto mode is re-applied.

## If hold does nothing

1. **System Settings → Keyboard → Keyboard Shortcuts… → Dictation**
   - Turn off **Press 🌐 to Dictate** (or any shortcut that steals the Globe key).

2. **System Settings → Keyboard → “Press Globe key to”**
   - Set to **Do Nothing** (not Emoji picker, not Input Sources).

3. **Input Monitoring**
   - System Settings → Privacy & Security → Input Monitoring → enable **ClipDictate** for the **installed** `~/Applications/ClipDictate.app`.
   - If missing: Settings → **Reveal ClipDictate.app**, then **+** and pick the app.

4. **ClipDictate Settings → Shortcut**
   - Confirm **Globe / Fn (hold)** (or re-apply Auto mode defaults).
   - Do not change the shortcut while recording/transcribing (blocked while busy).

5. **Reinstall if needed**
   - `./scripts/dev-loop.sh --runtime` — `swift run` does not get Input Monitoring the same way.

## Verify

- Hold Globe/Fn → HUD shows **Recording…** within a beat.
- Release → transcribe → **Copied** → paste with `Cmd+V`.
- `./scripts/check-local.sh` — installed app + process health (Input Monitoring still manual).

## Related

- Skill `workflow-smoke` — end-to-end hold→clipboard checks
- Skill `local-install` — packaged `.app` path
- `CHANGELOG.md` [0.1.11] — default shortcut change notes
