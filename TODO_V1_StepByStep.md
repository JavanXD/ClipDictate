# ClipDictate V1 - Step-by-step TODO

This TODO turns the provided V1 plan into an executable checklist. Keep tasks small and verify each step works end-to-end (press-and-hold -> record -> transcribe -> optional cleanup -> copy -> HUD).

## Product Flow (must match these behaviors)

- [ ] App lives in the menu bar (primary shell).
- [ ] User presses and holds global shortcut; recording starts immediately (<= 150ms target).
- [ ] Tiny floating HUD appears near top-right / near menu bar icon (must not steal keyboard focus).
- [ ] User releases shortcut; recording stops cleanly and upload begins.
- [ ] Transcript is copied to system clipboard automatically after successful final result.
- [ ] HUD updates briefly to success or error, then disappears.
- [ ] User can paste manually with `Cmd+V` anywhere.

## V1 Scope (deliverables)

### Required

- [ ] Global push-to-talk shortcut (configurable).
- [ ] Menu bar app; no dock icon by default (unless settings window is opened).
- [ ] Microphone capture via `AVAudioEngine` (preferred path) or `AVCaptureAudioDataOutput`.
- [ ] Clipboard output only (no insertion into focused app).
- [ ] Optional AI cleanup pass (text-only second step, separate toggle and separate step).
- [ ] Tiny transient HUD (recording/processing/copied/error).
- [ ] History of the last 20 transcriptions (local only).
- [ ] Settings:
  - [ ] transcription model selector
  - [ ] language mode (auto or fixed)
  - [ ] cleanup on/off
  - [ ] cleanup model selector (cleanup model)
  - [ ] prompt/presets (minimal cleanup, email/message cleanup)
  - [ ] shortcut picker
  - [ ] showHUD toggle
  - [ ] optional launch-at-login
- [ ] API key entered by user and stored in Keychain.
- [ ] Persist non-secret settings in `UserDefaults`.
- [ ] Local transcript history persisted in lightweight store (e.g., JSON file).

### Non-goals (explicitly do not implement)

- [ ] No live token streaming into the active field.
- [ ] No speaker diarisation.
- [ ] No long-form recordings.
- [ ] No local model fallback.
- [ ] No wake word.
- [ ] No audio file management beyond temporary cache cleanup.

## Functional Requirements (acceptance gates)

- [ ] Start recording within 150ms of shortcut press.
- [ ] Release stops recording cleanly and starts upload.
- [ ] Copy final transcript to `NSPasteboard.general` after success only.
- [ ] Support English and German cleanly (language hint + cleanup prompt must preserve meaning).
- [ ] Works from any foreground app.
- [ ] Recover gracefully:
  - [ ] network failure
  - [ ] microphone permission denial
  - [ ] invalid API key
- [ ] Keep local history for quick re-copy.
- [ ] HUD never steals keyboard focus.

## Quality Requirements (implementation gates)

- [ ] Cold start is fast enough that the menu bar utility feels instant.
- [ ] Audio is mono and compressed efficiently before upload.
- [ ] Clipboard write happens only after successful final result.
- [ ] Errors are specific (not generic).
- [ ] App is fully usable without opening a normal window.

## Architecture Tasks (implementation structure)

### Core design requirements

- [ ] Use a menu bar extra as the primary shell.
- [ ] Use a small settings window for configuration.
- [ ] Implement a central state machine with states:
  - [ ] `idle`
  - [ ] `recording`
  - [ ] `transcribing`
  - [ ] `postProcessing`
  - [ ] `copied`
  - [ ] `error`
- [ ] Isolate platform-specific global shortcut logic behind a `HotkeyService` protocol.
- [ ] Keep transcription and cleanup as two separate steps with two separate toggles:
  - [ ] Step 1: speech-to-text only
  - [ ] Step 2: optional cleanup (text-only, low-cost model)

### Data model (implement)

- [ ] Implement `TranscriptJob`:
  - [ ] `id`
  - [ ] `createdAt`
  - [ ] `audioDuration`
  - [ ] `sourceLanguage`
  - [ ] `rawTranscript`
  - [ ] `cleanedTranscript`
  - [ ] `status`
  - [ ] `errorMessage`
  - [ ] `modelUsed`
- [ ] Implement `AppSettings`:
  - [ ] `apiKeyReference` (Keychain reference / lookup key)
  - [ ] `pushToTalkShortcut`
  - [ ] `transcriptionModel`
  - [ ] `cleanupEnabled`
  - [ ] `cleanupModel`
  - [ ] `languageMode` (`auto` or `fixed`)
  - [ ] `clipboardAutoCopy` (true for V1)
  - [ ] `launchAtLogin`
  - [ ] `playSounds`
  - [ ] `showHUD`

## Implementation Phases (cursor-friendly order)

## Phase 1: Project bootstrap

- [ ] Create a native macOS app in Swift using SwiftUI.
- [ ] App type: menu bar utility first; regular window secondary.
- [ ] Add a settings scene.
- [ ] Add a history scene/list view.
- [ ] Hide dock icon unless settings window is opened.
- [ ] Enable App Sandbox and outgoing network connections.
- [ ] Add `NSMicrophoneUsageDescription` to `Info.plist`.
- [ ] Add required entitlements for microphone + network in sandbox.

Definition of done (Phase 1):
- [ ] App runs.
- [ ] Menu bar extra exists.
- [ ] Settings window can open.
- [ ] History UI skeleton exists (empty list ok for now).

## Phase 2: Global shortcut (HotkeyService)

- [ ] Define a `HotkeyService` protocol that exposes:
  - [ ] a “shortcut pressed” callback
  - [ ] a “shortcut released” callback
  - [ ] enable/disable lifecycle
  - [ ] ability to set/validate a user-configurable shortcut
- [ ] Implement a concrete `HotkeyService`:
  - [ ] Ensure press-and-hold starts recording.
  - [ ] Ensure release stops recording.
  - [ ] Default shortcut suggestion (e.g. right Option or Control+Space), but allow configuration.
- [ ] Ensure shortcut logic does not leak into app state machine.
- [ ] Pick a lower-level macOS API wrapper if SwiftUI-only press-and-hold is awkward.
- [ ] Validate shortcut conflicts with common system shortcuts.

Definition of done (Phase 2):
- [ ] When holding shortcut: callback triggers immediately.
- [ ] When releasing: stop callback triggers reliably.
- [ ] HUD/state machine transitions happen only from service callbacks.

## Phase 3: Audio capture (AudioCaptureService)

- [ ] Implement `AudioCaptureService` using `AVAudioEngine`:
  - [ ] Request microphone permission if needed.
  - [ ] Start capture on shortcut press.
  - [ ] Show “recording” HUD/state.
  - [ ] Record to temp local audio (m4a or wav).
  - [ ] Stop capture on shortcut release.
  - [ ] Validate duration:
    - [ ] reject accidental taps below ~250ms (configurable threshold ok)
  - [ ] Lightly normalize input if needed (optional; avoid heavy processing).
  - [ ] Ensure mono audio and efficient compression for upload.
- [ ] Ensure start/stop operations are clean and avoid crashes/races.
- [ ] Ensure recording and file writing are bounded in time.

Recommended audio constraints (implement or document decisions):
- [ ] Mono
- [ ] 16kHz or 24kHz
- [ ] Small file sizes before upload

Definition of done (Phase 3):
- [ ] Press starts recording quickly.
- [ ] Release stops recording without glitches.
- [ ] Temp audio file exists and is playable/valid for upload.
- [ ] Very short recordings are rejected with a specific error shown in HUD.

## Phase 4: OpenAI integration (OpenAITranscriptionClient)

- [ ] Implement `OpenAITranscriptionClient`:
  - [ ] Multipart upload to OpenAI transcription endpoint
  - [ ] Support model selection:
    - [ ] default: `gpt-4o-mini-transcribe` (cost-sensitive)
    - [ ] optional better quality: `gpt-4o-transcribe`
    - [ ] also supports `whisper-1` if you choose to expose it
  - [ ] Supply input language hint when languageMode is fixed or derived
  - [ ] Use request timeouts
  - [ ] Retry only safe transient failures (document what is “safe”)
  - [ ] Capture request IDs and map structured errors into app-specific messages
- [ ] Ensure invalid API key (401) produces a specific error message.
- [ ] Ensure network failures produce a specific error message (offline/timeout).

Definition of done (Phase 4):
- [ ] Given a captured audio file, app returns a raw transcript.
- [ ] Errors are specific and surfaced in HUD.
- [ ] No clipboard write happens on transcription failure.

## Phase 5: Cleanup pass (TranscriptCleanupService)

- [ ] Implement `TranscriptCleanupService`:
  - [ ] Only runs if cleanup is enabled.
  - [ ] Uses a separate cleanup model (configurable).
  - [ ] Runs a low-cost text-only cleanup prompt.
  - [ ] Low temperature.
  - [ ] Strict instruction:
    - remove disfluencies/repetitions/accidental fragments
    - preserve meaning/formatting intent/technical terms
    - do not invent content
  - [ ] Hard limit output length to avoid rambling.
- [ ] Keep both raw and cleaned versions in history:
  - [ ] history shows what was used
  - [ ] user can copy raw or cleaned
- [ ] Cleanup is separate from transcription prompt:
  - [ ] never ask the model to transcribe and rewrite at the same time

Cleanup presets to implement:
- [ ] “Minimal cleanup”
- [ ] “Email/message cleanup”

Definition of done (Phase 5):
- [ ] With cleanup disabled: copied text equals raw transcript.
- [ ] With cleanup enabled: copied text equals cleaned transcript.
- [ ] Cleanup failures do not silently overwrite raw results; user can retry cleanup or copy raw.

## Phase 6: Clipboard and HUD

### ClipboardService

- [ ] Implement `ClipboardService`:
  - [ ] Write plain text to `NSPasteboard.general` using `setString(_:forType:)`
  - [ ] Only write to clipboard after successful final result
  - [ ] Support “paste-ready mode” if you implement it (trim + light punctuation normalization)
- [ ] Ensure no clipboard changes on transcription/cleanup failure.

### HUDService

- [ ] Implement `HUDService` (non-activating panel / non-focus-stealing):
  - [ ] states: recording, processing, copied, error
  - [ ] tiny icon + one-line text
  - [ ] rounded translucent visual effect view
  - [ ] auto-dismiss:
    - [ ] success: ~1 second
    - [ ] error: 2-3 seconds
  - [ ] optional subtle haptic/sound if settings allow
  - [ ] HUD must never steal keyboard focus
- [ ] HUD positioning:
  - [ ] near top-right OR centered near menu bar icon
- [ ] Verify HUD updates do not block the main state machine.

Definition of done (Phase 6):
- [ ] Successful flow: HUD shows “Copied” and clipboard contains transcript.
- [ ] Failed flow: HUD shows specific error and clipboard is unchanged.
- [ ] While HUD is visible: keyboard focus remains where it was.

## Phase 7: Settings and persistence

### Settings UI

- [ ] Implement settings window with:
  - [ ] API key input field
  - [ ] shortcut picker (with validation and conflict warnings)
  - [ ] model picker for transcription
  - [ ] language auto or fixed selector
  - [ ] cleanup toggle
  - [ ] cleanup preset selector (minimal vs email/message)
  - [ ] launch at login toggle
  - [ ] history length display (or fixed max=20)
  - [ ] clear history button
  - [ ] showHUD toggle
  - [ ] optional: play sounds toggle
- [ ] Settings window should be usable without a dock icon by default.

### Persistence

- [ ] Persist non-secrets in `UserDefaults` (e.g., shortcut, model selection, toggles).
- [ ] Store API key in Keychain (never in UserDefaults).
- [ ] Persist recent transcript history locally:
  - [ ] lightweight store (JSON file for V1)
  - [ ] keep last 20 jobs

Definition of done (Phase 7):
- [ ] Restarting the app keeps settings.
- [ ] API key persists securely in Keychain.
- [ ] History persists across relaunch.

## Phase 8: History and observability

### History UI

- [ ] Add history list showing for each job:
  - [ ] timestamp
  - [ ] duration
  - [ ] first ~80 chars of transcript
  - [ ] “Copy raw” action
  - [ ] “Copy cleaned” action (if exists)
  - [ ] “Retry cleanup” action (if cleanup failed and cleanup enabled)
  - [ ] delete action
- [ ] Ensure the history never exceeds 20 entries (or enforce via store).

### Logging

- [ ] Add local logging with privacy-safe redaction.
- [ ] Do not log transcript content by default unless debug mode is enabled.
- [ ] Log request/response metadata and error codes (no transcript text).

Definition of done (Phase 8):
- [ ] History shows last jobs and actions work.
- [ ] Logs help diagnose without leaking transcript content.

## Phase 9: Hardening (failure recovery)

- [ ] Handle microphone denied:
  - [ ] show a specific error
  - [ ] guide the user to enable permission in macOS
- [ ] Handle network offline / DNS failure:
  - [ ] detect and show specific message
  - [ ] no clipboard write
- [ ] Handle 401 invalid API key:
  - [ ] show specific invalid key / key missing message
  - [ ] optionally prompt to open settings
- [ ] Handle 429 rate limit:
  - [ ] show specific rate limit message
  - [ ] retry policy if appropriate
- [ ] Handle timeouts:
  - [ ] show specific “transcription timed out”
- [ ] Handle empty or low-confidence transcript:
  - [ ] show specific error (don’t copy empty string)
- [ ] Handle very short accidental recordings:
  - [ ] reject below threshold with clear error
- [ ] Handle duplicate hotkey presses:
  - [ ] ignore or coalesce appropriately (no double-start)
- [ ] Handle sleep/wake transitions:
  - [ ] gracefully cancel in-flight recording/upload if needed
- [ ] Handle menu bar app relaunch:
  - [ ] ensure state machine returns to idle

Definition of done (Phase 9):
- [ ] Every failure path results in:
  - [ ] specific HUD message
  - [ ] state machine returns to idle (or safe waiting state)
  - [ ] no silent transcript loss

## Phase 10: Packaging

- [ ] Add code signing, notarization, and app icon.
- [ ] Implement launch-at-login helper if needed.
- [ ] Beta distribution plan:
  - [ ] TestFlight-style (if going through Apple)
  - [ ] Or distribution outside store (if review friction exists)
- [ ] Decide whether App Store distribution is feasible now based on hotkey implementation approach.

Definition of done (Phase 10):
- [ ] Release build runs on a clean machine and behaves as expected.

## Recommended UX Details (must implement some)

- [ ] Clipboard first always (never insert into active field).
- [ ] Show “Copied” explicitly after success.
- [ ] Allow user to press/hold, speak, release, then immediately `Cmd+V`.
- [ ] Optional setting: “paste-ready mode” (trim + light punctuation normalization).
- [ ] Cleanup presets: “Minimal cleanup” and “Email/message cleanup”.

## Recommended cleanup prompt (keep as system instruction)

System:
You clean up speech-to-text dictation for clipboard use. Remove obvious speech disfluencies, repeated words, and accidental fragments. Preserve meaning, formatting intent, and technical terms. Do not add facts. Do not change intent. Return only the cleaned text.

User:
{{rawTranscript}}

## Recommended file/module structure (target)

### App

- `ClipDictateApp.swift`

### Core

- `AppState.swift`
- `SettingsStore.swift`
- `KeychainService.swift`
- `Logger.swift`

### Services

- `HotkeyService.swift`
- `AudioCaptureService.swift`
- `OpenAITranscriptionClient.swift`
- `TranscriptCleanupService.swift`
- `ClipboardService.swift`
- `HUDService.swift`
- `HistoryStore.swift`

### Features

- `MenuBar`
- `Settings`
- `History`
- `HUD`

### Models

- `TranscriptJob.swift`
- `AppSettings.swift`
- `AppError.swift`

### Utilities

- `Permissions.swift`
- `TemporaryFileManager.swift`

## Acceptance Criteria (V1)

- [ ] I can install it, grant microphone permission, set my API key, hold a shortcut, speak, release, and paste the result anywhere.
- [ ] Works from Slack, Notes, Cursor, browser text fields, and terminal workflows.
- [ ] Failures are visible and recoverable.
- [ ] No transcript is lost silently.
- [ ] No main app window required during daily use.

## What to tell Cursor (for implementation direction)

- [ ] Build a native macOS 14+ menu bar app in SwiftUI called `ClipDictate`.
- [ ] Support global press-and-hold push-to-talk shortcut.
- [ ] On press: start microphone recording immediately and show tiny non-activating HUD.
- [ ] On release: stop recording, send audio to OpenAI transcription API using user-supplied API key from Keychain, optionally run a second cleanup pass, copy final text to system clipboard, show “Copied”, then auto-dismiss.
- [ ] Persist settings and last 20 transcript jobs locally.
- [ ] Use isolated services for hotkeys, audio capture, transcription, cleanup, clipboard, HUD, and history.
- [ ] Handle permission denial, invalid API key, network failure, timeout, empty transcript, and accidental short recordings.
- [ ] Do not implement direct text insertion in V1 (clipboard-only).

## Two strategic notes (guiding decisions)

- [ ] Treat it as a menu bar utility, not a full-window app.
- [ ] BYOK (user-supplied OpenAI key) is fine for personal/internal use; reassess later for productization.

