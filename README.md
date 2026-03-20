# ClipDictate (V1 scaffolding)

This workspace contains the initial Swift source scaffolding for the macOS menu bar dictation utility.

## What this is
- A macOS menu bar app (SwiftUI + SwiftPM scaffolding) that will support press-and-hold dictation and clipboard output.

## Requirements
- Xcode 15+ (macOS 14+ SDK recommended)

If SwiftPM complains about Xcode/Apple SDK licenses, accept them once:
- `sudo xcodebuild -license`

## Build
- App Sandbox enabled
- Microphone + outgoing network permissions

Build the SwiftPM target:
- `swift build -c debug`

## CI
GitHub Actions runs `swift build -c debug` on `macos-14` for every push and pull request.

## Defaults (from your choices)
- Push-to-talk shortcut: press-and-hold `Control + Space`
- Cleanup language mode: `language auto`

## Next step
Install/point to Xcode, then tell me and I’ll iterate on:
- global push-to-talk implementation (hotkey service)
- AVFoundation/AVAudioEngine capture
- OpenAI transcription + optional cleanup
- clipboard write only after successful completion
- transient non-activating HUD + local history (last 20 jobs)

