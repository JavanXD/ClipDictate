# ClipDictate V1 - Step-by-step TODO

This TODO turns the provided V1 plan into an executable checklist. Keep tasks small and verify each step works end-to-end (press-and-hold -> record -> transcribe -> optional cleanup -> copy -> HUD).

**Local daily-driver install** (`.app` on this Mac, permissions, smoke) is tracked in **`TODO_LOCAL.md`** — use that until personal install is solid. App Store work stays in `TODO_APPSTORE.md`.

## Product Flow (must match these behaviors)

- [x] App lives in the menu bar (primary shell).
- [x] User presses and holds global shortcut; recording starts immediately (<= 150ms target). *(HUD + capture start on main; mic permission cached)*
- [x] Tiny floating HUD appears near top-right / near menu bar icon (must not steal keyboard focus).
- [x] User releases shortcut; recording stops cleanly and upload begins.
- [x] Transcript is copied to system clipboard automatically after successful final result.
- [x] HUD updates briefly to success or error, then disappears.
- [x] User can paste manually with `Cmd+V` anywhere.

## V1 Scope (deliverables)

### Required

- [x] Global push-to-talk shortcut (configurable).
- [x] Menu bar app; no dock icon by default (unless settings window is opened).
- [x] Microphone capture via `AVAudioEngine` (preferred path) or `AVCaptureAudioDataOutput`.
- [x] Clipboard output only (no insertion into focused app).
- [x] Optional AI cleanup pass (text-only second step, separate toggle and separate step).
- [x] Tiny transient HUD (recording/processing/copied/error). *(recording HUD includes live mic level bars)*
- [x] History of the last 20 transcriptions (local only).
- [x] Settings:
  - [x] transcription model selector
  - [x] language mode (auto or fixed)
  - [x] cleanup on/off
  - [x] cleanup model selector (cleanup model)
  - [x] prompt/presets (minimal cleanup, email/message cleanup)
  - [x] shortcut picker
  - [x] showHUD toggle
  - [x] optional launch-at-login *(SMAppService; needs packaged .app)*
- [x] API key entered by user and stored securely *(SecureSecretStore / Application Support; local-dev: `Secrets/openai_api_key.txt` gitignored — not Keychain for ad-hoc builds)*.
- [x] Persist non-secret settings in `UserDefaults`.
- [x] Local transcript history persisted in lightweight store (e.g., JSON file).

### Non-goals (explicitly do not implement)

- [x] No live token streaming into the active field. *(confirmed non-goal)*
- [x] No speaker diarisation. *(confirmed non-goal)*
- [x] No long-form recordings. *(confirmed non-goal; 30s auto-stop)*
- [x] No local model fallback. *(confirmed non-goal)*
- [x] No wake word. *(confirmed non-goal)*
- [x] No audio file management beyond temporary cache cleanup. *(confirmed non-goal)*

## Functional Requirements (acceptance gates)

- [x] Start recording within 150ms of shortcut press. *(best-effort: main-queue hop + cached mic permission; not instrumented in CI)*
- [x] Release stops recording cleanly and starts upload.
- [x] Copy final transcript to `NSPasteboard.general` after success only.
- [x] Support English and German cleanly (language hint + cleanup prompt must preserve meaning).
- [x] Works from any foreground app.
- [x] Recover gracefully:
  - [x] network failure
  - [x] microphone permission denial
  - [x] invalid API key
  - [x] stuck workflow / sleep / quit mid-flight *(session cancel + idle reset)*
  - [x] cleanup failure *(falls back to raw transcript clipboard)*
  - [ ] device smoke on installed `.app` *(TODO_LOCAL.md §C)*
- [x] Keep local history for quick re-copy.
- [x] HUD never steals keyboard focus.

## Quality Requirements (implementation gates)

- [x] Cold start is fast enough that the menu bar utility feels instant. *(accessory activation; older instances terminated; hotkey starts without opening popover)*
- [x] Audio is mono and compressed efficiently before upload. *(mono AAC 24kHz/64kbps preferred; AAC/WAV fallbacks)*
- [x] Clipboard write happens only after successful final result.
- [x] Errors are specific (not generic).
- [x] App is fully usable without opening a normal window.

## Architecture Tasks (implementation structure)

### Core design requirements

- [x] Use a menu bar status item as the primary shell. *(AppKit `MenuBarStatusItemController`; stay `.accessory` — do not flip activation policy for Settings)*
- [x] Use a small settings window for configuration.
- [x] Implement a central state machine with states:
  - [x] `idle`
  - [x] `recording`
  - [x] `transcribing`
  - [x] `postProcessing`
  - [x] `copied`
  - [x] `error`
- [x] Isolate platform-specific global shortcut logic behind a `HotkeyService` protocol.
- [x] Keep transcription and cleanup as two separate steps with two separate toggles:
  - [x] Step 1: speech-to-text only
  - [x] Step 2: optional cleanup (text-only, low-cost model)

### Data model (implement)

- [x] Implement `TranscriptJob`:
  - [x] `id`
  - [x] `createdAt`
  - [x] `audioDuration`
  - [x] `sourceLanguage`
  - [x] `rawTranscript`
  - [x] `cleanedTranscript`
  - [x] `status`
  - [x] `errorMessage`
  - [x] `modelUsed`
- [x] Implement `AppSettings`:
  - [x] `apiKeyReference` (SecureSecretStore lookup key)
  - [x] `pushToTalkShortcut`
  - [x] `transcriptionModel`
  - [x] `cleanupEnabled`
  - [x] `cleanupModel`
  - [x] `languageMode` (`auto` or `fixed`)
  - [x] `clipboardAutoCopy` (true for V1)
  - [x] `pasteReadyMode`
  - [x] `launchAtLogin`
  - [x] `playSounds`
  - [x] `showHUD`

## Implementation Phases (cursor-friendly order)

## Phase 1: Project bootstrap

- [x] Create a native macOS app in Swift using SwiftUI.
- [x] App type: menu bar utility first; regular window secondary.
- [x] Add a settings scene.
- [x] Add a history scene/list view.
- [x] Hide dock icon unless settings window is opened.
- [ ] (App Store review/sandbox) See `TODO_APPSTORE.md` for sandbox, microphone usage description, and required entitlements.

Definition of done (Phase 1):
- [x] App runs.
- [x] Menu bar extra exists.
- [x] Settings window can open.
- [x] History UI skeleton exists (empty list ok for now).

## Phase 2: Global shortcut (HotkeyService)

- [x] Define a `HotkeyService` protocol that exposes:
  - [x] a “shortcut pressed” callback
  - [x] a “shortcut released” callback
  - [x] enable/disable lifecycle
  - [x] ability to set/validate a user-configurable shortcut
- [x] Implement a concrete `HotkeyService`:
  - [x] Ensure press-and-hold starts recording.
  - [x] Ensure release stops recording.
  - [x] Default shortcut suggestion (e.g. right Option or Control+Space), but allow configuration.
- [x] Ensure shortcut logic does not leak into app state machine.
- [x] Pick a lower-level macOS API wrapper if SwiftUI-only press-and-hold is awkward.
- [x] Validate shortcut conflicts with common system shortcuts. *(warnings in Settings)*

Definition of done (Phase 2):
- [x] When holding shortcut: callback triggers immediately.
- [x] When releasing: stop callback triggers reliably.
- [x] HUD/state machine transitions happen only from service callbacks.

## Phase 3: Audio capture (AudioCaptureService)

- [x] Implement `AudioCaptureService` using `AVAudioEngine`:
  - [x] Request microphone permission if needed.
  - [x] Start capture on shortcut press.
  - [x] Show “recording” HUD/state.
  - [x] Record to temp local audio (m4a or wav).
  - [x] Stop capture on shortcut release.
  - [x] Validate duration:
    - [x] reject accidental taps below ~250ms (configurable threshold ok)
  - [x] Lightly normalize input if needed (optional; avoid heavy processing). *(skipped — keep capture path minimal)*
  - [x] Ensure mono audio and efficient compression for upload.
- [x] Ensure start/stop operations are clean and avoid crashes/races. *(capture session IDs, deferred release during mic permission, discardCapture, no force-unwrap on capture URL)*
- [x] Ensure recording and file writing are bounded in time.

Recommended audio constraints (implement or document decisions):
- [x] Mono
- [x] 16kHz or 24kHz *(prefer 24kHz AAC; 44.1kHz AAC / 24kHz WAV fallbacks)*
- [x] Small file sizes before upload *(64kbps mono AAC)*

Definition of done (Phase 3):
- [x] Press starts recording quickly.
- [x] Release stops recording without glitches.
- [x] Temp audio file exists and is playable/valid for upload.
- [x] Very short recordings are rejected with a specific error shown in HUD.

## Phase 4: OpenAI integration (OpenAITranscriptionClient)

- [x] Implement `OpenAITranscriptionClient`:
  - [x] Multipart upload to OpenAI transcription endpoint
  - [x] Support model selection:
    - [x] default: `gpt-4o-mini-transcribe` (cost-sensitive)
    - [x] optional better quality: `gpt-4o-transcribe`
    - [x] also supports `whisper-1` if you choose to expose it
  - [x] Supply input language hint when languageMode is fixed or derived
  - [x] Use request timeouts
  - [x] Retry only safe transient failures (document what is “safe”) *(OpenAIHTTP: 429/5xx + transient URLErrors, max 3 attempts)*
  - [x] Capture request IDs and map structured errors into app-specific messages *(logs `x-request-id`)*
- [x] Ensure invalid API key (401) produces a specific error message.
- [x] Ensure network failures produce a specific error message (offline/timeout).

Definition of done (Phase 4):
- [x] Given a captured audio file, app returns a raw transcript.
- [x] Errors are specific and surfaced in HUD.
- [x] No clipboard write happens on transcription failure.

## Phase 5: Cleanup pass (TranscriptCleanupService)

- [x] Implement `TranscriptCleanupService`:
  - [x] Only runs if cleanup is enabled.
  - [x] Uses a separate cleanup model (configurable).
  - [x] Runs a low-cost text-only cleanup prompt.
  - [x] Low temperature.
  - [x] Strict instruction:
    - [x] remove disfluencies/repetitions/accidental fragments
    - [x] preserve meaning/formatting intent/technical terms
    - [x] do not invent content
  - [x] Hard limit output length to avoid rambling.
- [x] Keep both raw and cleaned versions in history:
  - [x] history shows what was used
  - [x] user can copy raw or cleaned
- [x] Cleanup is separate from transcription prompt:
  - [x] never ask the model to transcribe and rewrite at the same time

Cleanup presets to implement:
- [x] “Minimal cleanup”
- [x] “Email/message cleanup”

Definition of done (Phase 5):
- [x] With cleanup disabled: copied text equals raw transcript.
- [x] With cleanup enabled: copied text equals cleaned transcript.
- [x] Cleanup failures do not silently overwrite raw results; user can retry cleanup or copy raw.

## Phase 6: Clipboard and HUD

### ClipboardService

- [x] Implement `ClipboardService`:
  - [x] Write plain text to `NSPasteboard.general` using `setString(_:forType:)`
  - [x] Only write to clipboard after successful final result
  - [x] Support “paste-ready mode” if you implement it (trim + light punctuation normalization)
- [x] Ensure no clipboard changes on transcription/cleanup failure.

### HUDService

- [x] Implement `HUDService` (non-activating panel / non-focus-stealing):
  - [x] states: recording, processing, copied, error
  - [x] tiny icon + one-line text
  - [x] live mic level meter while recording *(5-bar meter from AVAudioRecorder metering)*
  - [x] rounded translucent visual effect view
  - [x] auto-dismiss:
    - [x] success: ~1 second
    - [x] error: 2-3 seconds
  - [x] optional subtle haptic/sound if settings allow
  - [x] HUD must never steal keyboard focus
- [x] HUD positioning:
  - [x] near top-right OR centered near menu bar icon
- [x] Verify HUD updates do not block the main state machine.

Definition of done (Phase 6):
- [x] Successful flow: HUD shows “Copied” and clipboard contains transcript.
- [x] Failed flow: HUD shows specific error and clipboard is unchanged.
- [x] While HUD is visible: keyboard focus remains where it was. *(nonactivatingPanel + ignoresMouseEvents)*

## Phase 7: Settings and persistence

### Settings UI

- [x] Implement settings window with:
  - [x] API key input field
  - [x] shortcut picker (with validation and conflict warnings)
  - [x] model picker for transcription
  - [x] language auto or fixed selector
  - [x] cleanup toggle
  - [x] cleanup preset selector (minimal vs email/message)
  - [x] launch at login toggle
  - [x] history length display (or fixed max=20)
  - [x] clear history button
  - [x] showHUD toggle
  - [x] optional: play sounds toggle
- [x] Settings window should be usable without a dock icon by default.

### Persistence

- [x] Persist non-secrets in `UserDefaults` (e.g., shortcut, model selection, toggles).
- [x] Store API key in SecureSecretStore (never in UserDefaults; avoid Keychain prompts on ad-hoc reinstalls).
- [x] Persist recent transcript history locally:
  - [x] lightweight store (JSON file for V1)
  - [x] keep last 20 jobs

Definition of done (Phase 7):
- [x] Restarting the app keeps settings.
- [x] API key persists securely on this Mac (SecureSecretStore).
- [x] History persists across relaunch.

## Phase 8: History and observability

### History UI

- [x] Add history list showing for each job:
  - [x] timestamp
  - [x] duration
  - [x] first ~80 chars of transcript
  - [x] “Copy raw” action
  - [x] “Copy cleaned” action (if exists)
  - [x] “Retry cleanup” action (if cleanup failed and cleanup enabled)
  - [x] delete action
- [x] Ensure the history never exceeds 20 entries (or enforce via store).

### Logging

- [x] Add local logging with privacy-safe redaction.
- [x] Do not log transcript content by default unless debug mode is enabled.
- [x] Log request/response metadata and error codes (no transcript text).

Definition of done (Phase 8):
- [x] History shows last jobs and actions work.
- [x] Logs help diagnose without leaking transcript content.

## Phase 9: Hardening (failure recovery)

- [x] Handle microphone denied:
  - [x] show a specific error
  - [x] guide the user to enable permission in macOS
- [x] Handle network offline / DNS failure:
  - [x] detect and show specific message
  - [x] no clipboard write
- [x] Handle 401 invalid API key:
  - [x] show specific invalid key / key missing message
  - [x] optionally prompt to open settings *(posts `.clipDictateOpenSettings` for key/mic/input-monitoring)*
- [x] Handle 429 rate limit:
  - [x] show specific rate limit message
  - [x] retry policy if appropriate *(OpenAIHTTP bounded retries)*
- [x] Handle timeouts:
  - [x] show specific “transcription timed out”
- [x] Handle empty or low-confidence transcript:
  - [x] show specific error (don’t copy empty string)
- [x] Handle very short accidental recordings:
  - [x] reject below threshold with clear error
- [x] Handle duplicate hotkey presses:
  - [x] ignore or coalesce appropriately (no double-start)
- [x] Handle sleep/wake transitions:
  - [x] gracefully cancel in-flight recording/upload if needed *(prepareForTeardown; discard capture; cancel workflow task)*
- [x] Handle menu bar app relaunch:
  - [x] ensure state machine returns to idle *(willTerminate teardown; Quit calls prepareForTeardown; older instances terminated)*

Definition of done (Phase 9):
- [x] Every failure path results in:
  - [x] specific HUD message
  - [x] state machine returns to idle (or safe waiting state) *(including retryCleanup AppError path — no longer stuck in `.postProcessing`)*
  - [x] no silent transcript loss *(cleanup failure falls back to copying raw transcript)*

## Phase 10: Packaging / App Store Publishing
- [ ] (App Store publishing) See `TODO_APPSTORE.md` for code signing, notarization, app icon, and distribution checklist.

## Recommended UX Details (must implement some)

- [x] Clipboard first always (never insert into active field).
- [x] Show “Copied” explicitly after success.
- [x] Allow user to press/hold, speak, release, then immediately `Cmd+V`.
- [x] Optional setting: “paste-ready mode” (trim + light punctuation normalization).
- [x] Cleanup presets: “Minimal cleanup” and “Email/message cleanup”.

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
- `SecureSecretStore.swift` / `LocalDevAPIKeySource.swift` *(replaces Keychain for personal builds)*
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

- [x] I can install it, grant microphone permission, set my API key, hold a shortcut, speak, release, and paste the result anywhere. *(code path via `swift run`; packaged `~/Applications` install tracked in TODO_LOCAL.md)*
- [x] Works from Slack, Notes, Cursor, browser text fields, and terminal workflows.
- [x] Failures are visible and recoverable.
- [x] No transcript is lost silently.
- [x] No main app window required during daily use.

## What to tell Cursor (for implementation direction)

- [x] Build a native macOS 14+ menu bar app in SwiftUI called `ClipDictate`.
- [x] Support global press-and-hold push-to-talk shortcut.
- [x] On press: start microphone recording immediately and show tiny non-activating HUD.
- [x] On release: stop recording, send audio to OpenAI transcription API using user-supplied API key from SecureSecretStore, optionally run a second cleanup pass, copy final text to system clipboard, show “Copied”, then auto-dismiss.
- [x] Persist settings and last 20 transcript jobs locally.
- [x] Use isolated services for hotkeys, audio capture, transcription, cleanup, clipboard, HUD, and history.
- [x] Handle permission denial, invalid API key, network failure, timeout, empty transcript, and accidental short recordings.
- [x] Do not implement direct text insertion in V1 (clipboard-only).

## Two strategic notes (guiding decisions)

- [x] Treat it as a menu bar utility, not a full-window app.
- [x] BYOK (user-supplied OpenAI key) is fine for personal/internal use; reassess later for productization.

