# OpenAI model deprecations (maintainer note)

ClipDictate is **speech-to-text only** (press-hold → file upload → `/v1/audio/transcriptions`). It does **not** call OpenAI TTS (`tts-1`, `tts-1-hd`, `gpt-4o-mini-tts`) or Realtime voice agents.

## What matters for this app

Track OpenAI’s [Deprecations](https://developers.openai.com/api/docs/deprecations) page and the [file transcription guide](https://developers.openai.com/api/docs/guides/speech-to-text).

| Shutdown | Models ClipDictate may use | Replacement for file STT |
|----------|----------------------------|---------------------------|
| **2027-02-26** | `gpt-4o-mini-transcribe`, `gpt-4o-transcribe`, `whisper-1`, `gpt-4o-transcribe-diarize` | **`gpt-transcribe`** (not `gpt-live-transcribe` — that is Realtime live audio) |
| 2027-01-06 | TTS models | **N/A** — unused |
| 2027-01-20 | Dated mini-transcribe snapshots | Prefer `gpt-transcribe` |

Cleanup chat defaults (`gpt-4o-mini`, `gpt-4o`) are separate; update `SpeechProvider.openai.cleanupModels` when those are deprecated.

## How ClipDictate stays robust

1. **Curated catalog** — `OpenAIModelCatalog.preferredTranscriptionModels` leads with `gpt-transcribe`.
2. **One-shot UserDefaults migration** — `SettingsStore` remaps known deprecated OpenAI IDs once (`openaiTranscriptionMigration_v1`).
3. **Live `/v1/models` validation** — after a successful health check, saved models that are missing from the account list are resolved via successor → preferred → first listed (`OpenAIModelCatalog.resolveTranscriptionModel`).
4. **Clear errors** — `model_not_found` / HTTP 404 map to `AppError.modelUnavailable` and open Settings.
5. **Request shape** — `gpt-transcribe` sends fixed-language hints as `languages` (not `language`).

Groq / Cloudflare / Custom keep their own catalogs; OpenAI successor remaps never apply to them.

## When OpenAI announces another retirement

1. Add successors in `OpenAIModelCatalog.transcriptionSuccessors`.
2. Bump or add a migration key in `SettingsStore` if a one-shot remap is needed again.
3. Update defaults, pricing (`OpenAIUsagePricing` + `docs/usage-estimates.md`), and this table.
4. Run `./scripts/verify.sh` (and `./scripts/dev-loop.sh --runtime` if Services/Settings change).
