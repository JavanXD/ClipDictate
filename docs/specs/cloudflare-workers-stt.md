# Spec: Cloudflare Workers speech-to-text

Status: **implemented** (2026-09-03). Settings preset **Cloudflare** + example Worker. Direct `api.cloudflare.com/.../ai/run` from the Mac app is still out of scope.

Goal: anyone who can deploy a Cloudflare Worker should be able to use **Workers AI Whisper** from ClipDictate without a new HTTP client in the Mac app.

---

## 1. Product intent

ClipDictate stays clipboard-only. The speech backend is already pluggable: OpenAI (default), Groq, or **Custom server**. Custom speaks OpenAI `/v1` (`POST /audio/transcriptions`, optional `POST /chat/completions`, optional `GET /models`).

Cloudflare does **not** expose that transcription route. Workers AI OpenAI compatibility is only [`/v1/chat/completions` and `/v1/embeddings`](https://developers.cloudflare.com/workers-ai/configuration/open-ai-compatibility/). AI Gateway’s compat endpoint is the same story (chat first).

So “support Cloudflare” means:

1. **Ship a reference Worker** that *is* an OpenAI-compatible Custom server, and internally calls `env.AI.run(...)`.
2. **Document** Settings → Custom server → that Worker URL + a shared secret.
3. **Do not** put a Cloudflare account ID / API token into ClipDictate. The Worker holds the AI binding; the Mac app only sees `https://…` + optional Bearer key (same as LocalAI / Speaches).

Settings includes a first-class **Cloudflare** row (Worker URL + secret, same HTTP adapter, prefilled Whisper + GLM/Llama model ids).

---

## 2. Research notes (do not skip)

### Models worth using

| Model | Input | Price (docs) | Use |
|-------|--------|--------------|-----|
| `@cf/openai/whisper-large-v3-turbo` | **base64 string** (`audio`) + `task`, `language`, `vad_filter`, `initial_prompt` | ~$0.00051 / audio min (46.63 neurons/min) | **Default.** Newer, batch-capable, cheaper JSON than a byte array. |
| `@cf/openai/whisper` | binary **or** `{ audio: number[] }` (docs sample: `[...new Uint8Array(blob)]`) | ~$0.00045–$0.0005 / min (41.14 neurons/min) | Playground snippet only. Spreading bytes into a JS array is memory-heavy on the 128 MB isolate. |
| `@cf/deepgram/nova-3` | different body / often WebSocket | ~$0.0052 / min HTTP, more on WS | Out of scope for v1. ~10× Whisper cost; ClipDictate is batch, not live captions. |
| `openai/gpt-4o-transcribe` via Workers AI catalog | data URI / URL, **third-party**, billed through CF | OpenAI-class | Not “self-hosted Whisper.” Skip for this spec. |

Free allocation: **10,000 Neurons/day** on Workers Free and Paid. Whisper is ~42–47 neurons per audio minute → on the order of **200+ minutes/day** before paid Neurons. ASR rate limit: **720 req/min**. Fine for personal dictation.

ClipDictate already caps hold at **2 minutes** / **25 MB**. Typical AAC is well under 1 MB. Cloudflare’s own chunking tutorial exists because *long* files hit isolate memory / inference limits — **do not** byte-split AAC/M4A (that breaks frames). For ClipDictate lengths, one `AI.run` per take is the design.

Community reports: original `@cf/openai/whisper` has failed on multi-minute / multi-MB files (limits unpublished). Turbo + base64 + 2-minute clips is the safe envelope. Verify with a real 2-minute m4a before calling it done.

### Why the playground snippet is not the product

The snippet that fetches a GitHub WAV and returns `Response.json({ inputs, response })`:

- Has **no auth** (anyone can burn Neurons / read audio).
- Is **not** `POST /v1/audio/transcriptions`.
- Echoes the **entire audio array** back (`inputs`) — huge and leaks speech.
- Uses the old whisper + `[...Uint8Array]` path.

ClipDictate would get a parse error (`text` missing at the top level) even if the Worker were reachable.

### Audio format risk

ClipDictate records **AAC `.m4a`** (24 kHz / 64 kbps) first, then 44.1 kHz AAC, then 24 kHz WAV.

Workers AI docs show WAV/MP3 examples. Official format lists are incomplete. `workers-ai-provider` even special-cases “number array vs base64 vs Nova body.”

**v1 assumption:** pass ClipDictate’s file bytes through unchanged (m4a or wav) as turbo `audio` base64. **Must smoke** a real hold→m4a before documenting success.

If turbo rejects AAC:

1. Prefer a Worker-side error ClipDictate already surfaces (`transcriptionFailed`).
2. Fallback options (pick one in implementation, don’t do all): document WAV-only; or add a ClipDictate capture hint later; or embed a small WASM decoder (reject for v1 — size/CPU).

Do **not** depend on Media Transformations (video→audio). Dictation is already audio.

### Platform limits (Worker)

| Limit | Value | Relevance |
|-------|--------|-----------|
| Request body | 100 MB on Free/Pro zones | ClipDictate 25 MB is fine. |
| Isolate memory | 128 MB | Never expand audio to `number[]`. Use base64. Don’t `JSON.stringify` the audio back. |
| CPU time | 10 ms Free / 30s default Paid | Inference wait is I/O, not CPU. Free-plan CPU is tight only if we decode/chunk in JS. Keep the Worker thin. |
| Duration | no hard HTTP wall clock while client is connected | ClipDictate transcription timeout is 90s request / 180s resource. Stay inside that. |

---

## 3. Architecture

```
Mac ClipDictate
  POST multipart {file, model, language?}
  Authorization: Bearer <user secret>
        │
        ▼
User’s Worker  (Custom server URL)
  GET  /v1/models
  POST /v1/audio/transcriptions   → env.AI.run('@cf/openai/whisper-large-v3-turbo', { audio: base64, language? })
  POST /v1/chat/completions       → env.AI.run(<chat model>)   // optional cleanup
        │
        ▼
Workers AI  (Cloudflare-hosted Whisper / chat)
```

**Rejected for v1**

| Approach | Why not |
|----------|---------|
| ClipDictate → `https://api.cloudflare.com/client/v4/accounts/{id}/ai/run/@cf/openai/whisper*` | Different body (JSON + base64, not multipart). Needs account token in the app. New Swift client + error mapping. |
| ClipDictate → Workers AI OpenAI base `.../ai/v1` | No `/audio/transcriptions`. |
| Shared public ClipDictate Worker | We would pay Neurons and hold everyone’s audio. Out of scope. Each user deploys their own. |
| Byte-chunking from the CF tutorial | Wrong for compressed audio; unnecessary at 2 minutes. |

---

## 4. Worker contract (must match ClipDictate)

ClipDictate Custom server already does this ([`OpenAITranscriptionClient`](../../Sources/ClipDictate/Services/OpenAITranscriptionClient.swift), [`TranscriptCleanupService`](../../Sources/ClipDictate/Services/TranscriptCleanupService.swift), [`docs/self-hosted-speech.md`](../self-hosted-speech.md)).

### `POST /v1/audio/transcriptions` — required

- `Content-Type: multipart/form-data`
- Fields: `file` (required), `model` (required, may be ignored if we pin turbo), `language` (optional ISO code from Settings → fixed language)
- Auth: `Authorization: Bearer <CLIPDICTATE_WORKER_SECRET>` (reject 401 if missing/wrong). Empty key is allowed in the app for *local* servers; a public Worker **must** require a secret.
- Success `200`: JSON `{ "text": "<transcript>" }` only. No `inputs`. Do not include word timings unless we later want them (app ignores extras except `usage`).
- Errors: JSON `{ "error": { "message": "…" } }` with 4xx/5xx so [`OpenAIAPIError`](../../Sources/ClipDictate/Utilities/OpenAIAPIError.swift) can map them.
- Empty/whitespace transcript → still return `{ "text": "" }`; the app turns that into `emptyTranscript`. Prefer that over inventing text.

**Implementation sketch (not the playground):**

```ts
const form = await request.formData();
const file = form.get("file");
if (!(file instanceof File)) return jsonError(400, "missing file");
const language = optionalString(form.get("language"));
const bytes = await file.arrayBuffer();
const audio = bufferToBase64(bytes); // not [...new Uint8Array(bytes)]

const result = await env.AI.run("@cf/openai/whisper-large-v3-turbo", {
  audio,
  task: "transcribe",
  ...(language ? { language } : {}),
});

return Response.json({ text: result.text ?? "" });
```

Accept both `/v1/audio/transcriptions` and `/audio/transcriptions` if the user pastes a URL that already includes `/v1` (ClipDictate normalizes `https://host` → `https://host/v1`).

### `GET /v1/models` — strongly recommended

Settings **Check** lists models. Without this route, Check may only prove reachability and the app falls back to `whisper-1`.

Return at least:

```json
{
  "data": [
    { "id": "whisper-1", "object": "model" },
    { "id": "@cf/openai/whisper-large-v3-turbo", "object": "model" }
  ]
}
```

Alias `whisper-1` → turbo so the Custom default just works. If cleanup is enabled, also list the chat model id the Worker implements.

### `POST /v1/chat/completions` — optional (cleanup)

Same JSON shape ClipDictate already sends (`model`, `messages[]`, non-streaming). Return OpenAI-shaped `{ choices: [{ message: { content } }], usage? }`.

Map `model` to a small Workers AI chat model (e.g. `@cf/zai-org/glm-4.7-flash` or whatever is current and Free-plan-safe). If the Worker has no chat, omit the route: user leaves Cleanup **off** (raw transcript still copies). Same as Speaches / whisper.cpp.

### Other routes

- `GET /` or `GET /health` → `200` `{ "ok": true }` for humans. Not required by the app.
- Reject everything else with 404.

### Security / ops

- Secret in `wrangler secret` (`CLIPDICTATE_API_KEY`). Never commit it.
- Do not `console.log` transcript or audio.
- Do not return the audio payload.
- Custom domain is the user’s choice. If *we* deploy a personal instance later: attach the domain and set `workers_dev: false` / `preview_urls: false` (standing Cloudflare rule). The **example** in-repo may show `*.workers.dev` for first deploy; docs must say “add a Bearer secret before the URL is public.”
- CORS unused (native URLSession). No need.

---

## 5. ClipDictate changes (app)

**Shipped:**

| Change | Why |
|--------|-----|
| `SpeechProviderID.cloudflare` | Settings picker next to Groq / Custom. |
| Reference Worker (`examples/cloudflare-speech-worker/`) | Copy-deploy path for STT + cleanup LLM. |
| Section in [`docs/self-hosted-speech.md`](../self-hosted-speech.md) | Quick-pick row + deploy steps. |
| README Speech APIs blurb | Cloudflare listed with Groq / Custom. |
| Tests | Provider URL + health copy. No live CF calls in CI. |

**Still out of scope:**

- Native REST `/ai/run` client (account token in the Mac app)
- Usage USD for CF Neurons (Custom/CF record $0 estimates)
- Deepgram Nova / streaming
- Changing the default recorder to WAV

If Settings Check against a Worker without `/models` is confusing, reuse the existing “dictation still uses `whisper-1`” behavior and document the alias.

---

## 6. User settings (happy path)

1. Deploy the example Worker (`wrangler deploy`), set secret.
2. ClipDictate: Speech API → **Cloudflare** (or Custom server with the same URL).
3. Server address: `https://<worker>.workers.dev` or custom domain (no trailing path; app adds `/v1`).
4. API key: the Worker secret.
5. Transcription model: `whisper-1` (alias) or `@cf/openai/whisper-large-v3-turbo`.
6. Cleanup: off until chat route exists; then pick the listed chat model.
7. **Check**, then hold → speak → Copied.

---

## 7. Verification

Automated:

- `./scripts/verify.sh` after any app/docs-only change.
- Unit: Worker request parser (if we add a small TS test) and/or Swift tests unchanged if the app only gets docs.

Manual (required before marking smoke done — skill `workflow-smoke`):

1. Deploy Worker + secret.
2. Settings Check succeeds (or documents `/models` missing).
3. Short hold → German or English → clipboard matches speech.
4. **2-minute** hold (AAC m4a) → success, not 413 / isolate OOM / empty text.
5. Wrong Bearer → clear error → idle.
6. Cleanup off: raw text copies. Cleanup on (if implemented): cleaned text copies; chat failure still falls back to raw.

Do not mark TODO smoke from `wrangler deploy` alone.

---

## 8. Non-goals

- ClipDictate-hosted / multi-tenant STT
- App Store / StoreKit / fair-use proxy ([`TODO_APPSTORE.md`](../../TODO_APPSTORE.md))
- Live / streaming captions
- Logging transcripts
- Inserting text into the focused app

---

## 9. Implementation order

1. Example Worker: auth + `/v1/audio/transcriptions` + `{ text }` + turbo/base64 + `/v1/models` alias.
2. Docs: self-hosted guide + README pointer.
3. Manual smoke on the installed `.app` with Custom server.
4. Optional: chat completions for cleanup on the same Worker.
5. Optional later: Settings preset “Cloudflare Worker” (same adapter).

---

## 10. References

- [Workers AI Whisper](https://developers.cloudflare.com/workers-ai/models/whisper/)
- [whisper-large-v3-turbo](https://developers.cloudflare.com/workers-ai/models/whisper-large-v3-turbo/)
- [Workers AI OpenAI compatibility](https://developers.cloudflare.com/workers-ai/configuration/open-ai-compatibility/) (chat + embeddings only)
- [Workers AI pricing](https://developers.cloudflare.com/workers-ai/platform/pricing/)
- [Workers AI limits](https://developers.cloudflare.com/workers-ai/platform/limits/)
- [Workers platform limits](https://developers.cloudflare.com/workers/platform/limits/)
- [Chunking tutorial](https://developers.cloudflare.com/workers-ai/guides/tutorials/build-a-workers-ai-whisper-with-chunking/) (do not copy the 1 MB byte-split for ClipDictate)
- ClipDictate Custom contract: [`docs/self-hosted-speech.md`](../self-hosted-speech.md)
