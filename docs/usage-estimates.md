# Usage estimates

ClipDictate keeps a **local** usage file (`~/Library/Application Support/ClipDictate/usage-ledger.json`) so Settings can show this-month and all-time estimates. Nothing here is sent to a ClipDictate server. **USD estimates apply only to the OpenAI provider.** Groq / custom endpoints record call counts and duration with `$0` estimated cost. **OpenAI’s billing dashboard is the source of truth** for actual OpenAI charges.

## What is counted

After each **successful** transcription or cleanup API call:

- Audio duration (transcription)
- Token counts when OpenAI returns them
- An estimated USD cost

Failed or cancelled jobs are not added.

## Rates used in the app

Approximate OpenAI **list** prices (standard API, not Batch or cached-input discounts). Implemented in `OpenAIUsagePricing.swift`.

**Source:** [OpenAI API pricing](https://platform.openai.com/docs/pricing) — verified **2026-10-12** for `gpt-transcribe`; older 4o rates still used for legacy models.

| Kind | Model(s) | Rate |
|------|----------|------|
| Transcription | `gpt-transcribe` (default) | **$0.0045** / minute of audio |
| Transcription | `gpt-4o-mini-transcribe` | **$0.003** / minute of audio (duration fallback) |
| Transcription | `gpt-4o-transcribe`, `whisper-1`, other | **$0.006** / minute of audio |
| Transcription with token `usage` | `gpt-4o-mini-transcribe` | **$1.25** input / **$5.00** output per 1M tokens |
| Transcription with token `usage` | `gpt-4o-transcribe` | **$2.50** input / **$10.00** output per 1M tokens |
| Cleanup | `gpt-4o-mini` | **$0.15** input / **$0.60** output per 1M tokens |
| Cleanup | `gpt-4o` | **$2.50** input / **$10.00** output per 1M tokens |
| Cleanup without full token `usage` | any cleanup model | Character → token fallback (~4 chars/token + system-prompt overhead) |

### Cleanup cost calculation order

1. **Both** `prompt_tokens` and `completion_tokens` from the API → bill at model rates.
2. **One side + `total_tokens`** → derive the missing side (`total − known`).
3. **Otherwise** → estimate tokens from raw transcript length (conservative overhead for the system prompt).

ClipDictate does **not** apply prompt-caching or Batch API discounts; real bills may be lower.

Reset in Settings clears the **local** file only. It does not affect OpenAI billing.

## Savings comparison

Settings also shows an **estimated saving** versus a typical consumer dictation subscription of **~$15/month** (2026 list-price ballpark — not a specific vendor).

- This month: `max(0, $15 − estimated ClipDictate spend)`
- All-time: each calendar month that had any recorded usage counts as one subscription month

These figures are illustrative. Your real alternative might be cheaper, more expensive, or unused.
