# Security hardening inventory (ClipDictate)

Status: **applied** | **applied (opt-in)** | **proposed** | **n/a**. **Tests** name CI guards that fail if the control is weakened.

## macOS menu bar app (Swift / SwiftPM)

| Setting | Status | Tests | Notes |
|--------|--------|-------|-------|
| `LSUIElement` | applied | `verify.sh` packaging | `Packaging/Info.plist` |
| `NSMicrophoneUsageDescription` | applied | `verify.sh` packaging | `Packaging/Info.plist` |
| ATS `NSAllowsLocalNetworking` | applied | `verify.sh` packaging, `security-posture.sh` | No global arbitrary HTTP |
| Entitlements: audio-input + network.client | applied | manual review | `Packaging/ClipDictate-local.entitlements` |
| No App Sandbox | applied | n/a | Hotkey reliability (`hardening/macos/README.md`) |
| Hardened Runtime on Release DMG | applied | `security-posture.sh` | `CLIPDICTATE_HARDENED_RUNTIME=1` in `release.yml` |
| Hardened Runtime on local install | applied (opt-in) | `security-posture.sh`, `package-app.sh` | `CLIPDICTATE_HARDENED_RUNTIME=1` + non-ad-hoc identity via `install-local.sh` → `package-app.sh` |
| Cloudflare UI copy (no `workers.dev` in app) | applied | `SecurityPostureTests` | Placeholder `https://speech.example.com` |
| Keychain for API keys (ad-hoc) | n/a | n/a | `SecureSecretStore` by design |
| Swift dependency surface | applied | `Package.swift` | No external packages |

## Cloudflare Workers (`examples/cloudflare-speech-worker`)

| Setting | Status | Tests | Notes |
|--------|--------|-------|-------|
| Secret via `wrangler secret put` | applied | `security-posture.sh`, `wrangler-posture.test.mjs` | Not `vars` |
| AI binding only | applied | `wrangler deploy --dry-run` (CI) | `wrangler.jsonc` |
| `compatibility_date` pinned | applied | `wrangler-posture.test.mjs` | |
| `preview_urls: false` | applied | `wrangler-posture.test.mjs`, `security-posture.sh` | |
| `observability.enabled` | applied | `wrangler-posture.test.mjs`, `security-posture.sh` | |
| `workers_dev: false` | proposed | `security-posture.sh` (if set: no `workers.dev` in `Sources/`) | Disables default `*.workers.dev` URL on first deploy without custom route |
| `limits.cpu_ms` | n/a | `wrangler-posture.test.mjs` | Free plan upload error 100328 |
| Bearer auth (constant-time) | applied | `worker-behavior.test.mjs`, `security-posture.sh` | `src/index.ts` |
| Health `GET /` without auth | applied | `worker-behavior.test.mjs` | No sensitive payload |
| Deploy from repo CI | n/a | n/a | Manual `./deploy.sh` on maintainer account |

## GitHub Actions

| Setting | Status | Tests | Notes |
|--------|--------|-------|-------|
| Default `permissions: contents: read` | applied | `security-posture.sh` | `ci.yml`, `release.yml` |
| Release job `contents: write` only | applied | `security-posture.sh` | `release.yml` |
| Actions pinned to SHA | applied | `security-posture.sh` | checkout, cache, setup-node |
| `persist-credentials: false` | applied | `security-posture.sh` | checkout steps |
| Worker dry-run + npm tests + posture | applied | `ci.yml` `speech-worker` | |
| `pull_request_target` | n/a | `security-posture.sh` | Not used |

## Dependabot

| Setting | Status | Tests | Notes |
|--------|--------|-------|-------|
| `github-actions` | applied | `security-posture.sh` | `.github/dependabot.yml` |
| `npm` (speech worker) | applied | `security-posture.sh` | |
| `swift` | applied | `security-posture.sh` | |

## Secrets / gitignore

| Setting | Status | Tests | Notes |
|--------|--------|-------|-------|
| API keys, `.env`, certs gitignored | applied | `security-posture.sh` | `.gitignore` |
| Example templates only in git | applied | manual | `Secrets/*.example` |

## Not in this repo

| Component | Status |
|-----------|--------|
| Docker / compose (runtime) | n/a — docs only |
| nginx / PHP / systemd | n/a |
| Electron / mobile | n/a |
| robots.txt / public site | n/a — no web front-end in repo |
| Managed production Worker URL | n/a — per-user deploy |

## Verification

| Check | Where |
|-------|--------|
| macOS build + unit tests + posture | `verify` job on push (`./scripts/verify.sh`) |
| Worker behavior + wrangler posture | `speech-worker` job (`npm test`, dry-run, `security-posture.sh`) |
| Live Worker deploy smoke | manual after `./deploy.sh` (no CI secret / fixed prod URL) |