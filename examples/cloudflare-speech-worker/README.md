# ClipDictate Cloudflare speech Worker

OpenAI-compatible adapter so ClipDictate can use **Workers AI** for dictation and optional cleanup.

| ClipDictate route | Workers AI model |
|-------------------|------------------|
| `POST /v1/audio/transcriptions` | `@cf/openai/whisper-large-v3-turbo` (`whisper-1` is an alias) |
| `POST /v1/chat/completions` | `@cf/zai-org/glm-4.7-flash` (or `@cf/meta/llama-3.1-8b-instruct-fast`) |
| `GET /v1/models` | lists the models above |

Audio is sent as turbo **base64**, not a JS byte array. Do not log transcript content.

## Deploy

```bash
cd examples/cloudflare-speech-worker
npx wrangler login
npx wrangler secret put CLIPDICTATE_API_KEY   # any long random string
./deploy.sh
```

`./deploy.sh` copies the Worker to `/tmp` before upload. Needed when the repo path contains a literal `*` (this workspace: `*.rasok.at`); wrangler/esbuild otherwise treats that as a glob.

Copy the `https://….workers.dev` URL (no path). In ClipDictate:

1. Settings → Speech API → **Cloudflare**
2. Server: the Worker URL
3. API key: the same secret
4. **Check**, then dictate

ClipDictate appends `/v1`. Cleanup uses the same URL; leave it on if you want GLM/Llama polish.

## Local

```bash
printf 'CLIPDICTATE_API_KEY=dev-secret\n' > .dev.vars
npx wrangler dev
```

Use `http://127.0.0.1:8787` in Settings (LAN/localhost HTTP is allowed).

## Custom domain

If you attach a production hostname, disable the `workers.dev` route so the Worker is not an open alternate origin. See Cloudflare Workers routing docs (`workers_dev` / `preview_urls`).
