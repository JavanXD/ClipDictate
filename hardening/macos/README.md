# macOS app hardening (ClipDictate)

Canonical packaging lives under `Packaging/` and `scripts/package-app.sh`. This folder documents settings that are applied in-repo or at sign time.

## Hardened Runtime (distribution)

GitHub Release sets `CLIPDICTATE_HARDENED_RUNTIME=1`, which adds `codesign --options runtime` (Apple Hardened Runtime). Required for notarization and restricts dangerous dynamic library loads.

Local ad-hoc installs often omit it so Input Monitoring / mic permissions survive rebuilds. To match Release signing locally:

```bash
export CLIPDICTATE_HARDENED_RUNTIME=1
export CLIPDICTATE_CODESIGN_IDENTITY="Developer ID Application: …"
./scripts/install-local.sh release
```

## Entitlements (`Packaging/ClipDictate-local.entitlements`)

- **No App Sandbox** — intentional for reliable CGEventTap / global hotkeys on personal builds.
- **`com.apple.security.device.audio-input`** — microphone only.
- **`com.apple.security.network.client`** — outbound HTTPS/API calls only (no network server).

Do not add broad entitlements (e.g. `com.apple.security.get-task-allow` for release).

## App Transport Security (`Packaging/Info.plist`)

- `NSAllowsLocalNetworking` — allows `http://127.0.0.1` / LAN OpenAI-compatible servers documented in `docs/self-hosted-speech.md`.
- Does **not** set `NSAllowsArbitraryLoads` — public cleartext HTTP is not globally allowed; users see a warning in Settings for non-local HTTP URLs.