---
name: workflow-smoke
description: >-
  Run or guide ClipDictate end-to-end smoke checks for the press-hold-transcribe-clipboard
  workflow and common timing edge cases. Use after workflow/state-machine/capture/HUD changes,
  after local install, or when the user reports crashes, stuck processing, or flaky hotkeys.
---

# ClipDictate workflow smoke

## When to use

After changes under `Sources/ClipDictate/Core` or `Services`, after local install, or when debugging “stuck” / crash / hotkey flakes.

## Happy path (must pass)

1. App idle in menu bar (no unexpected dock icon).
2. Hold push-to-talk → HUD “Recording…” within a beat.
3. Speak ≥1s → release → HUD processing → **Copied**.
4. `Cmd+V` in Notes/Slack/Cursor pastes the text.
5. History shows the job; raw/cleaned copy buttons work if cleanup was on.

## Edge cases (reliability)

| Case | Expect |
|------|--------|
| Accidental tap (&lt;250ms) | Error “Recording too short”; back to idle; hotkey works again |
| No API key | Error before/without useful recording; settings prompt OK |
| Offline / bad key | Specific error; no clipboard overwrite with empty |
| Transcription network fail after a take | Error + History keeps audio; **Retry** re-uploads; Reveal in Finder works |
| Disk almost full (&lt;200 MB) | Error “Disk almost full” — **not** Microphone access; mic never starts |
| Low disk (&lt;1 GB) | Recording still works; HUD caption “Low disk space” |
| Cleanup fails | Raw still copied (fallback); Retry cleanup available |
| Retry cleanup fails | State becomes `.error` then idle — **not** stuck in Cleaning up |
| Re-hold during Transcribing / Cleaning up | Second take records immediately; each finish replaces clipboard in speak order (FIFO); paste after each Copied (or after release if first finished mid-hold) |
| Queue full (≥5 in flight) | New hold refused with “Still processing — wait”; earlier takes keep draining |
| Quit while Transcribing… | Clean exit; no orphan mic; relaunch → idle |
| Sleep while recording | Wake → idle; hold state not sticky; hotkey works |
| First-run mic permission | Grant → next hold records (no orphan recorder after deny/release during prompt) |

## Build sanity

```bash
./scripts/verify.sh
# after install / menu-bar changes:
VERIFY_RUNTIME=1 ./scripts/verify.sh
```

Prefer also launching the **installed** `.app` (see skill `local-install`), not only `swift run`.

## Reporting

Return a short pass/fail table. Update `TODO.md` smoke section when this is a release/install gate.
