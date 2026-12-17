# Security hardening inventory (ClipDictate)

Infrastructure and runtime settings defined in this repository. Status: **applied** = in tree/CI; **proposed** = needs deployer decision; **n/a** = not used by this project.

## macOS menu bar app (Swift / SwiftPM)

| Setting | Status | Notes |
|--------|--------|-------|
| `LSUIElement` (no Dock icon) | applied | `Packaging/Info.plist` |
| `NSMicrophoneUsageDescription` | applied | `Packaging/Info.plist` |
| ATS `NSAllowsLocalNetworking` (no global arbitrary HTTP) | applied | `Packaging/Info.plist`; verify in `scripts/verify.sh` |
| Entitlements: audio-input + network.client only | applied | `Packaging/ClipDictate-local.entitlements` |
| No App Sandbox (hotkey reliability) | applied | Documented tradeoff in `hardening/macos/README.md` |
| Hardened Runtime on Release DMG | applied | `CLIPDICTATE_HARDENED_RUNTIME=1` in `.github/workflows/release.yml` |
| Hardened Runtime on local ad-hoc install | proposed | Enable via env when using Developer ID locally |
| Keychain for API keys (ad-hoc) | n/a | `SecureSecretStore` (AES-GCM, 0600 files) by design |
| Swift dependency surface | applied | `Package.swift` — no external packages |

## Cloudflare Workers (example: `examples/cloudflare-speech-worker`)

| Setting | Status | Notes |
|--------|--------|-------|
| Secret via `wrangler secret put` | applied | Documented; not `vars` |
| Binding least privilege (AI only) | applied | `wrangler.jsonc` |
| `compatibility_date` pinned | applied | `wrangler.jsonc` |
| `preview_urls: false` | applied | `wrangler.jsonc` |
| `observability.enabled` | applied | `wrangler.jsonc` |
| `workers_dev: false` | proposed | `*.workers.dev` referenced in docs/UI; disable after custom domain |
| `limits.cpu_ms` | n/a | Not set (Free plan rejects upload — error 100328) |
| Bearer auth constant-time compare | applied | `src/index.ts` |
| Health `GET /` without auth | applied | Intentional; no sensitive data |
| Deploy from repo CI | n/a | **Manual:** `./deploy.sh` on maintainer account |

## GitHub Actions

| Setting | Status | Notes |
|--------|--------|-------|
| Default `permissions: contents: read` | applied | `ci.yml`, `release.yml` |
| Release job `contents: write` only | applied | `release.yml` |
| Actions pinned to SHA | applied | checkout, cache, setup-node |
| `persist-credentials: false` | applied | checkout steps |
| Worker `wrangler deploy --dry-run` job | applied | `ci.yml` `speech-worker` |
| `pull_request_target` | n/a | Not used |

## Dependabot

| Setting | Status | Notes |
|--------|--------|-------|
| `github-actions` | applied | `.github/dependabot.yml` |
| `npm` (speech worker) | applied | `.github/dependabot.yml` |
| `swift` | applied | `.github/dependabot.yml` |

## Secrets / gitignore

| Setting | Status | Notes |
|--------|--------|-------|
| API keys, `.env`, certs gitignored | applied | `.gitignore` |
| Example templates only in git | applied | `Secrets/*.example`, `.dev.vars.example` |

## Not in this repo

| Component | Status |
|-----------|--------|
| Docker / compose images | n/a (docs only in `docs/self-hosted-speech.md`) |
| nginx / Apache / PHP | n/a |
| systemd (Raspberry Pi) | n/a |
| Electron / mobile | n/a |
| Managed production Worker URL | n/a — per-user deploy |

## Deploy & verification (this change)

- **Push to `main`:** runs macOS `verify` + Ubuntu `speech-worker` dry-run.
- **Release Worker:** manual `cd examples/cloudflare-speech-worker && ./deploy.sh` after `wrangler secret put`.
- **Live smoke:** no fixed production URL in repo; CI badge / workflow success is the automated check.