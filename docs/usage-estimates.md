# Usage estimates

ClipDictate keeps a **local** usage file (`~/Library/Application Support/ClipDictate/usage-ledger.json`) so Settings can show this-month and all-time estimates. Nothing here is sent to a ClipDictate server. **OpenAI’s billing dashboard is the source of truth** for actual charges.

## What is counted

After each **successful** transcription or cleanup API call:

- Audio duration (transcription)
- Token counts when OpenAI returns them
- An estimated USD cost

Failed or cancelled jobs are not added.

## Rates used in the app

Approximate OpenAI list prices (may drift; update `OpenAIUsagePricing` if they change):

| Kind | Assumption |
|------|------------|
| Transcription (`gpt-4o-mini-transcribe`) | **$0.003** per minute of audio (duration fallback) |
| Transcription (`gpt-4o-transcribe`, `whisper-1`, other) | **$0.006** per minute of audio |
| Transcription with token `usage` | Token rates for that model, when present |
| Cleanup (`gpt-4o-mini`-class) | ~$0.15 / $0.60 per 1M input/output tokens |
| Cleanup (other chat models) | ~$2.50 / $10.00 per 1M input/output tokens |
| Cleanup without token `usage` | Character → token fallback (~4 chars/token + a small prompt overhead) |

Reset in Settings clears the **local** file only. It does not affect OpenAI billing.

## Savings comparison

Settings also shows an **estimated saving** versus a typical consumer dictation subscription of **~$15/month** (2026 list-price ballpark — not a specific vendor).

- This month: `max(0, $15 − estimated ClipDictate spend)`
- All-time: each calendar month that had any recorded usage counts as one subscription month

These figures are illustrative. Your real alternative might be cheaper, more expensive, or unused.
