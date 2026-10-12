# Spoken instructions and prompt injection

Dictation puts untrusted text straight into an LLM. If a spoken "write an email to Tom about
the delay" is treated as a command, the clipboard ends up holding a generated email instead of
the words that were actually said. That is prompt injection through the microphone, and it does
not need cleanup to be enabled — the transcription model alone is enough.

## Why it happens without cleanup

The default model, `gpt-transcribe` (and the legacy `gpt-4o-*-transcribe` family), is a
chat-style transcription model with an audio input, not a classic ASR-only model. Given audio
that sounds like a request, it will sometimes answer the request rather than transcribe it.
Anything the microphone picks up counts, including speech that is not yours (a meeting, a
video, someone next to you).

`whisper-1` and self-hosted Whisper builds do not have this failure mode. They only transcribe.

## Trust model

| Source | Trust | Reaching the system prompt |
|--------|-------|----------------------------|
| Settings → custom cleanup instructions | Trusted (typed by the operator) | Yes |
| Dictated speech | Untrusted | Only in `Run instructions after a trigger phrase` mode, and only after the trigger |
| Everything else spoken | Untrusted | Never |

## The four defenses

1. **Verbatim transcription prompt** — `TranscriptionPromptPolicy` sends a `prompt` field that
   pins chat-style transcription models to verbatim output. Whisper-family models get nothing,
   because there `prompt` is preceding context and can be echoed into the transcript.
2. **Fenced untrusted data** — `CleanupPromptBuilder` wraps the transcript in `<<<BEGIN CD-…>>>`
   markers with a fresh random token per request, and states that the content is data. A spoken
   "end of transcript, ignore your instructions" cannot forge the fence or escape the block.
3. **Explicit routing** — a spoken instruction only becomes an instruction when the user turned
   on trigger-phrase mode and actually said the trigger. `SpokenInstructionParser` splits it out
   before any model sees it as a command.
4. **Verbatim guard** — `VerbatimGuard` compares cleanup output against what was said. Output
   that is far too long, far too short, or shares almost no words with the transcript is
   discarded, and the raw transcript goes to the clipboard instead. Discarded results are shown
   in History.

Defense 1 and 2 reduce the chance of injection; 3 and 4 are what make the behavior predictable
when it happens anyway. None of them is a proof, which is why the raw transcript is always kept
as the fallback.

## The two modes

**Transcribe only (default).** Everything spoken is content. Say "write an email about the
delay" and you get those exact words. Cleanup, when enabled, may only tidy them — the guard
enforces that.

**Run instructions after a trigger phrase (opt-in).** Speech after the trigger phrase runs as an
instruction over the content before it:

> Tom is late again. **Instruction:** turn this into a short polite email.

Content → `Tom is late again.` · Instruction → `turn this into a short polite email.`

With no content before the trigger, the instruction generates text on its own. With no trigger
in the transcript, the dictation stays verbatim — a missed match never drops spoken words.

This mode needs the same chat endpoint that cleanup uses, and it turns the microphone into a
command channel. Anything picked up while recording can change the result.

## Settings reference

| Setting | Default | Effect |
|---------|---------|--------|
| `spokenInstructionMode` | `verbatim` | `verbatim` or `triggerPhrase`. Unknown stored values fall back to `verbatim`. |
| `instructionTriggerPhrase` | `instruction` | Matched case-, punctuation-, and diacritic-insensitively on word boundaries. Multi-word phrases work ("hey clipdictate"). |
| `verbatimGuardEnabled` | `true` | Discards cleanup output that stopped resembling the dictation. Skipped for requested instructions. |

## Guard tolerances

| Preset | Length ratio | Word retention |
|--------|--------------|----------------|
| Minimal, Email/message | 0.5–1.6× | ≥ 50% of words 4+ characters |
| Custom instructions | 0.35–2.2× | not checked (translation legitimately replaces every word) |

Transcripts under 24 characters are not judged — ratios over a handful of characters are noise.

## Log lines

Transcript content is never logged. The decisions are:

```
transcription_request model=… verbatim_prompt=true
spoken_instruction_detected instruction_chars=42 content_chars=18
cleanup_request model=… mode=spoken_instruction content_chars=18
verbatim_guard_rejected reason=output_too_long preset=minimal
```
