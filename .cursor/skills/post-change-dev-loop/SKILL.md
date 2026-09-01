---
name: post-change-dev-loop
description: >-
  Choose verify vs install vs dev-loop after ClipDictate changes. Use after editing
  Views, Services, AppStateMachine, packaging, or workflow code — before claiming
  something works or checking off TODO smoke items.
---

# Post-change dev loop

## Decision tree

| Change | Run |
|--------|-----|
| Docs, comments, tests only (no app behavior) | `./scripts/verify.sh` |
| Models / utilities with no UI or runtime surface | `./scripts/verify.sh` |
| Views, Settings, HUD, menu bar, hotkeys, Services, `AppStateMachine`, Packaging, Resources | `./scripts/dev-loop.sh --runtime` |
| Install / AppDelegate / status-item / packaging path only | `./scripts/dev-loop.sh --runtime` or `VERIFY_RUNTIME=1 ./scripts/verify.sh` |
| Already installed; quick relaunch only | `./scripts/open-local.sh` |
| Open Settings on installed app | `./scripts/open-local.sh --args --show-settings` |
| Check what's running without reinstall | `./scripts/check-local.sh` |

**Default after UI / workflow / Services / Views changes:** `./scripts/dev-loop.sh --runtime`

## What dev-loop does

1. `./scripts/verify.sh` — packaging, debug build, unit tests
2. `CLIPDICTATE_OPEN=1 ./scripts/install-local.sh release` — release `.app` to `~/Applications`
3. With `--runtime`: `VERIFY_RUNTIME=1 CLIPDICTATE_KEEP_RUNNING=1 ./scripts/verify.sh` — menu-bar probe

Flags: `--no-open` (skip launch), `--settings` (open Settings after install).

## Do not

- Mark TODO §3 smoke done from `swift build` or verify alone — installed `.app` required.
- Skip reinstall after changes under globs in rule `clipdictate-reinstall`.
- Use `swift run` as proof the daily-driver install works.

## Related

- Install details: skill `local-install`
- Verify phases: skill `verify-pipeline`
- Human hold→transcribe: skill `workflow-smoke`
- Tracker: `TODO.md`
