# Agent guide (ClipDictate)

Onboarding for Cursor agents and other automation working in this repo.

## Product goal

Ship and **keep** a workable **local `.app` install** (`~/Applications/ClipDictate.app`) for daily use. Menu bar utility; press-and-hold → transcribe → **clipboard only** (never insert into focused app). App Store is out of scope unless asked — see `TODO_APPSTORE.md`.

## Source of truth

| File | Use |
|------|-----|
| `TODO.md` | Install, permissions, smoke, daily-driver sign-off |
| `CHANGELOG.md` | Release notes; version must match `Packaging/Info.plist` |
| `README.md` | User-facing setup and features |
| `.cursor/rules/*.mdc` | Always-on constraints (verify, product, todos) |

## After code changes

| Change | Command |
|--------|---------|
| Docs / tests only | `./scripts/verify.sh` |
| Views, Services, AppStateMachine, Packaging, Resources | `./scripts/dev-loop.sh --runtime` |
| Quick relaunch (no rebuild) | `./scripts/open-local.sh` |
| Health check without reinstall | `./scripts/check-local.sh` |
| Automated + manual checklist | `./scripts/agent-smoke.sh` |

Do **not** mark TODO §3 smoke done from unit tests or `swift build` alone — installed `.app` required.

## Skills (`.cursor/skills/`)

| Skill | When |
|-------|------|
| `post-change-dev-loop` | Pick verify vs dev-loop |
| `local-install` | Package / install / permissions path |
| `verify-pipeline` | What `verify.sh` phases mean |
| `workflow-smoke` | Hold→transcribe→clipboard manual cases |
| `globe-fn-setup` | Globe/Fn shortcut does nothing |
| `macos-menubar-agent` | Status item, LSUIElement, Settings window |

## Invariants (do not break)

- `LSUIElement=true`; activation stays `.accessory` (no dock icon by default).
- HUD must not steal keyboard focus.
- Failures return state machine to idle; no stuck recording/transcribing.
- Do not log transcript content by default.
- API key: `Secrets/openai_api_key.txt` (from `.example`) or Settings UI → encrypted Application Support store (not Keychain for ad-hoc builds).
- Mark TODO items done only with evidence (script output, path, or documented manual smoke).

## Release

1. Bump `Packaging/Info.plist` (`CFBundleShortVersionString` + `CFBundleVersion`).
2. Add section to `CHANGELOG.md`.
3. `./scripts/dev-loop.sh --runtime` (or `./scripts/agent-smoke.sh --runtime`).
4. Tag when ready: `git tag vX.Y.Z && git push origin vX.Y.Z` → CI publishes DMG.

## Secrets

Never commit keys. Standard clone path: **`Secrets/openai_api_key.txt`** (from `Secrets/openai_api_key.txt.example`) or paste in Settings.

**Maintainer only:** optional `~/Projects/.secrets/clipdictate-openai.txt` with `Secrets/openai_api_key.txt` symlink — do not document this in README onboarding.
