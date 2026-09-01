---
name: macos-menubar-agent
description: >-
  Hard-won ClipDictate macOS menu-bar agent rules: keep the status item visible,
  packaging Info.plist invariants, no activation-policy flips, local Secrets key
  (gitignored), and verify/runtime probes. Use when changing menu bar, AppDelegate,
  packaging, install scripts, Settings presentation, LSUIElement, icons, or API key
  bootstrap — or when the mic/Dictate item disappears again.
---

# macOS menu-bar agent (ClipDictate lessons)

## Ownership (do not mix casually)

| Concern | Owner |
|---------|--------|
| Menu-bar presence | AppKit `MenuBarStatusItemController` (`NSStatusItem`) — label **mic + “Dictate”** |
| Finder icon | `Packaging/AppIcon.icns` + `CFBundleIconFile=AppIcon` |
| Settings window | `AppDelegate.presentSettings()` (NSWindow + NSHostingController) |
| Activation | Stay `.accessory` for the whole lifetime (`LSUIElement=true`) |
| API key (local OpenAI) | `Secrets/openai_api_key.txt` → `SecureSecretStore` on launch (maintainer may symlink to `~/Projects/.secrets/`) |

Do **not** reintroduce competing `MenuBarExtra` + `NSStatusItem` without a clear reason (double icons / races). Prefer one owner.

## Never do these (caused real outages)

1. **Flip `NSApp.setActivationPolicy(.regular)` for Settings**  
   SwiftUI `MenuBarExtra` / status items often vanish. Keep accessory; activate + order windows front.

2. **Rely on image-only status items**  
   Use text **“ Dictate”** (or similar) + SF Symbol. Crowded / Tahoe bars hide tiny icons.

3. **Omit `NSStatusItem.autosaveName`**  
   Unnamed items land in Control Center `NSStatusItem Visible Item-N` slots. Those are often `0` (hidden overflow, AX frame `0×0`). Use stable name `ClipDictate` and force `isVisible = true` + `NSStatusItem Visible ClipDictate = true` each launch.

4. **Quit when the last window closes**  
   `applicationShouldTerminateAfterLastWindowClosed` must return **`false`** or closing Settings kills the mic.

5. **Drop `CFBundleIconFile` from Info.plist**  
   Blank Finder icon. Install script must hard-fail if icon / `LSUIElement` wiring is wrong.

6. **Treat `swift run` as “install works”**  
   Input Monitoring + Login Items need a real `~/Applications/ClipDictate.app`.

7. **Commit API keys**  
   In-repo file is fine if **gitignored**: `Secrets/openai_api_key.txt`. Template: `Secrets/openai_api_key.txt.example`.

8. **Use Keychain for ad-hoc personal builds**  
   Reinstalls spam auth prompts. Use `SecureSecretStore` (Application Support AES-GCM).

9. **Ad-hoc codesign (`-`) for the installed `.app`**  
   Every rebuild gets a new CDHash → macOS re-asks **Microphone** and **Input Monitoring**.  
   Sign with a stable **Apple Development** identity (`Secrets/codesign-identity.txt` or auto-detect). Bundle id alone is not enough for ad-hoc.

## Packaging invariants (must stay true)

Canonical templates live only under **`Packaging/`** (not root `Info.plist` / entitlements one-offs).

- Bundle id: `de.javan.ClipDictate`
- `LSUIElement` = true
- `CFBundleIconFile` = `AppIcon`
- `NSMicrophoneUsageDescription` present
- Local entitlements: **no App Sandbox** for personal Input Monitoring (`Packaging/ClipDictate-local.entitlements`)

## Verify after changes

```bash
./scripts/verify.sh
# menu-bar / AppDelegate / packaging / install:
VERIFY_RUNTIME=1 ./scripts/verify.sh
```

Runtime phase checks process alive + menubar diagnostic `visible=true` + non-zero frame.

## If the mic disappears again (checklist)

1. Is process running? `pgrep -lf ClipDictate`
2. Version in `~/Applications/ClipDictate.app` match what you just built?
3. Look for **“Dictate”** text near Wi‑Fi / clock — not only a tiny mic.
4. Overflow / Control Center: `NSStatusItem Visible Item-N = 0` → ⌘-drag extras back, or set Visible for named `ClipDictate`.
5. Confirm activation stays accessory (diagnostic logs `activation=1`).
6. Confirm `applicationShouldTerminateAfterLastWindowClosed == false`.
7. Re-run `VERIFY_RUNTIME=1 ./scripts/verify.sh` and inspect  
   `~/Library/Application Support/ClipDictate/menubar-diagnostic.log`.

## Related skills

- `verify-pipeline` — always run after meaningful changes
- `local-install` — package + permissions
- `workflow-smoke` — hold → clipboard (manual/API)
