---
name: verify-pipeline
description: >-
  Run ClipDictate's automated verification pipeline (packaging checks, build, unit
  tests, optional installed-app menu-bar probe). Use after implementing features or
  fixes, before claiming something works, after install/menu-bar/workflow changes,
  or when the user asks to test / verify / smoke.
---

# ClipDictate verify pipeline

## Always run after meaningful changes

```bash
./scripts/verify.sh
```

Optional installed-app probe (this Mac only):

```bash
VERIFY_RUNTIME=1 ./scripts/verify.sh
# leave app running afterwards:
VERIFY_RUNTIME=1 CLIPDICTATE_KEEP_RUNNING=1 ./scripts/verify.sh
```

Do **not** say an implementation works until verify exits 0 (or you report exactly which phase failed).

## What it covers

| Phase | Checks |
|-------|--------|
| Packaging | `CFBundleIconFile`, `LSUIElement`, bundle id, mic usage string, `AppIcon.icns` |
| Build | `swift build -c debug` |
| Unit tests | `swift test` (shortcuts, paste-ready, OpenAI retry helpers, AppError, mock capture, packaging invariants) |
| Runtime (opt-in) | `install-local.sh`, process alive, menubar diagnostic `visible=true` + non-zero frame |

## Manual gaps (still need skill `workflow-smoke`)

Hold→transcribe→clipboard, permissions TCC, real OpenAI calls — not automated here.

## Related

- Install: skill `local-install`
- Human/E2E smoke: skill `workflow-smoke`
- Tracker: `TODO_LOCAL.md`
