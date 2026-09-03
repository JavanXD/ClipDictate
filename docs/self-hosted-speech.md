# Self-hosted and free speech backends

ClipDictate can use any server that speaks the OpenAI **`/v1`** HTTP API. In **Settings → Speech API → Custom server**, set one base address (for example `127.0.0.1:8080`) and an optional API key. ClipDictate normalizes that to `http://127.0.0.1:8080/v1`.

| ClipDictate needs | HTTP route | Required? |
|-------------------|------------|-----------|
| Transcription | `POST /v1/audio/transcriptions` | **Yes** — multipart upload with `file` + `model` |
| Cleanup | `POST /v1/chat/completions` | Optional — turn off **Cleanup** if the server has no chat |
| Model picker / Check | `GET /v1/models` | Optional — if missing, dictation defaults to `whisper-1`; cleanup defaults to `gpt-4o-mini` when enabled |

ClipDictate caps recordings at **2 minutes** and uploads at most **25 MB** (OpenAI’s documented transcription limit). Most local Whisper stacks handle that easily; very slow CPU setups may feel sluggish on long clips.

---

## Quick pick

| Your goal | Start here | Cleanup on same URL? | Mac notes |
|-----------|------------|----------------------|-----------|
| Hosted Whisper + cleanup without a local GPU | [Cloudflare Worker](#cloudflare-worker-workers-ai) | Yes | Settings preset **Cloudflare**; you deploy the example Worker |
| One server for transcribe **and** cleanup | [LocalAI](#localai-full-stack) | Yes | Prefer native binary/DMG over Docker on Apple Silicon (Metal) |
| Simple Docker transcribe-only | [Speaches](#speaches-whisper-only-docker) | No — disable Cleanup, or add [LiteLLM](#litellm-proxy-one-url-multiple-backends) | CPU image runs on M-series via Docker |
| Fastest native Mac transcribe-only | [whisper.cpp server](#whispercpp-server-native-transcribe-only) | No | Build with Metal; no `/models` |
| Wire Speaches + Ollama behind one address | [LiteLLM](#litellm-proxy-one-url-multiple-backends) | Yes (with config) | Runs in Docker or Python venv |
| Linux/GPU Whisper API | [vLLM](#vllm-whisper-stt-gpufocused) | No (Whisper-only process) | macOS support is experimental |

**Not self-hosted on your Mac:** **Groq** (cloud preset, API key only) and **Cloudflare** (you deploy a Worker; inference runs on Workers AI). This doc also covers OSS you run yourself.

**Does not work alone:** [Ollama](https://ollama.com) has chat models but **no** `POST /v1/audio/transcriptions`. Pair it with Speaches or whisper.cpp via LiteLLM, or use LocalAI instead.

---

## Cloudflare Worker (Workers AI)

**Example:** [`examples/cloudflare-speech-worker`](../examples/cloudflare-speech-worker) · **Docs:** [whisper-large-v3-turbo](https://developers.cloudflare.com/workers-ai/models/whisper-large-v3-turbo/) · [GLM-4.7-Flash](https://developers.cloudflare.com/workers-ai/models/glm-4.7-flash/)

Workers AI does **not** speak `POST /v1/audio/transcriptions`. The example Worker does: ClipDictate talks OpenAI `/v1`; the Worker calls `env.AI.run`. Do not point Settings at `api.cloudflare.com/.../ai/run`.

| | |
|---|---|
| **Endpoints** | `POST /v1/audio/transcriptions`, `POST /v1/chat/completions`, `GET /v1/models` |
| **Example address** | `https://clipdictate-speech.<account>.workers.dev` |
| **Example models** | Transcribe: `whisper-1` (alias for turbo). Cleanup: `@cf/zai-org/glm-4.7-flash` |
| **Cleanup** | Yes, same Worker |
| **Hardware** | Cloudflare GPU; your Mac only uploads the clip |

### Deploy

```bash
cd examples/cloudflare-speech-worker
npx wrangler login
npx wrangler secret put CLIPDICTATE_API_KEY
npx wrangler deploy
```

In ClipDictate: **Speech API → Cloudflare**, paste the Worker HTTPS URL and the same secret, then **Check**.

### Caveats

- A Bearer secret is **required**. An open Worker can burn Neurons and receive audio.
- Default capture is AAC `.m4a`. API smoke (2026-09-03): turbo accepted both 16 kHz WAV and AAC `.m4a` from `say`/`afconvert`.
- ClipDictate’s 2-minute cap fits one `AI.run`. Do not byte-split compressed audio.
- Usage USD estimates stay **OpenAI-only**. Cloudflare Neurons are billed on your Cloudflare account (10,000 free Neurons/day).
- Design notes: [`docs/specs/cloudflare-workers-stt.md`](specs/cloudflare-workers-stt.md)

---

## ClipDictate settings (all options)

1. Turn **Auto mode** off if you want to pick models and toggle Cleanup explicitly.
2. **Speech API → Custom server**
3. **Server address:** host and port only is fine — `127.0.0.1:8000` becomes `http://127.0.0.1:8000/v1`.
4. **API key:** leave empty for most local servers; set one if the server requires `Authorization: Bearer …`.
5. Tap **Check** when `/models` exists; otherwise keep the default transcription model (`whisper-1`) or type the model id your server expects.
6. **Cleanup:** enable only if the same base URL serves `POST /chat/completions`. Whisper-only servers should leave Cleanup off (raw transcript still copies to the clipboard).

---

## LocalAI (full stack)

**Project:** [mudler/LocalAI](https://github.com/mudler/LocalAI) · **Docs:** [Audio to text](https://localai.io/docs/features/audio-to-text/)

LocalAI is the most straightforward **single-URL** option: transcription, chat completions, and model listing on one OpenAI-compatible API.

| | |
|---|---|
| **Endpoints** | `POST /v1/audio/transcriptions`, `POST /v1/chat/completions`, `GET /v1/models` |
| **Example address** | `127.0.0.1:8080` |
| **Example models** | Transcribe: `whisper-1` (or whatever you installed). Cleanup: e.g. `qwen3-4b`, `gpt-4o-mini` if listed |
| **Cleanup** | Yes, same server |
| **Hardware** | CPU in Docker; **native macOS build/DMG** uses Metal and is much faster than Docker on M-series Macs |

### Docker (quick functional test)

LocalAI’s docs recommend **against Docker on Apple Silicon** for performance — the container runs CPU-only. Still useful to verify ClipDictate wiring:

```bash
docker run -p 8080:8080 --name local-ai localai/localai:latest
```

Open `http://127.0.0.1:8080`, install a Whisper model and a small chat model, then in ClipDictate use `127.0.0.1:8080`.

### Native macOS (recommended on M-series)

Follow [Getting started → macOS](https://localai.io/docs/getting-started/) (DMG or build with Metal). Same API port convention: **`127.0.0.1:8080`**.

### Verify transcription

```bash
curl http://127.0.0.1:8080/v1/audio/transcriptions \
  -F file=@sample.wav \
  -F model=whisper-1
```

### Caveats

- Models are **not** bundled — install Whisper + a chat model before dictating.
- First request after idle can be slow while models load.
- Docker on Mac: expect higher latency than OpenAI or native Metal builds.

---

## Speaches (Whisper-only, Docker)

**Project:** [speaches-ai/speaches](https://github.com/speaches-ai/speaches) · **Docs:** [Installation](https://speaches.ai/installation/) · [Speech-to-text](https://speaches.ai/usage/speech-to-text/)

Speaches exposes OpenAI **`/v1/audio/transcriptions`** (and TTS), powered by [faster-whisper](https://github.com/SYSTRAN/faster-whisper). It does **not** implement **`/v1/chat/completions`** — disable Cleanup in ClipDictate, or front it with LiteLLM + Ollama.

| | |
|---|---|
| **Endpoints** | `POST /v1/audio/transcriptions`, `GET /v1/models` (TTS at `/v1/audio/speech`, not used by ClipDictate) |
| **Example address** | `127.0.0.1:8000` |
| **Example models** | `Systran/faster-whisper-small`, `Systran/faster-distil-whisper-small.en` (download before first use) |
| **Cleanup** | No — transcribe-only |
| **Hardware** | CPU Docker image works on Apple Silicon; CUDA image for NVIDIA GPUs |

### Docker one-liner (CPU, Apple Silicon friendly)

```bash
docker run --rm -d \
  --name speaches \
  -p 8000:8000 \
  -v speaches-hf-cache:/home/ubuntu/.cache/huggingface/hub \
  ghcr.io/speaches-ai/speaches:latest-cpu
```

Download a model (host needs Python/`uv` or use the container):

```bash
export SPEACHES_BASE_URL=http://127.0.0.1:8000
uvx speaches-cli model download Systran/faster-distil-whisper-small.en
```

In ClipDictate: **`127.0.0.1:8000`**, transcription model **`Systran/faster-distil-whisper-small.en`** (must match what you installed). Leave Cleanup **off**.

### Caveats

- OpenAI SDKs (and some clients) insist on a non-empty API key even when Speaches does not — ClipDictate allows an empty key.
- Model ids are HuggingFace-style strings, not `whisper-1`, unless you alias them.
- Project is pre-1.0 — pin the Docker tag you tested.

---

## whisper.cpp server (native, transcribe-only)

**Project:** [ggml-org/whisper.cpp](https://github.com/ggml-org/whisper.cpp)

The bundled **`whisper-server`** can speak OpenAI’s transcription route when started with compatible path flags ([PR #2270](https://github.com/ggerganov/whisper.cpp/pull/2270)). No chat, usually no `/models`.

| | |
|---|---|
| **Endpoints** | `POST /v1/audio/transcriptions` (with flags below) |
| **Example address** | `127.0.0.1:9010` |
| **Example model** | `whisper-1` in ClipDictate, or the GGML model filename if the server requires it |
| **Cleanup** | No |
| **Hardware** | **Native build with Metal** on Apple Silicon — best transcribe-only latency on a Mac |

### Build and run (example)

```bash
# After building whisper.cpp (see upstream README)
./build/bin/whisper-server \
  --host 127.0.0.1 \
  --port 9010 \
  -m models/ggml-large-v3-turbo-q8_0.bin \
  --inference-path /v1/audio/transcriptions \
  --convert
```

Alternative flag pair used in the wild: `--request-path /v1/audio/transcriptions --inference-path ""`.

ClipDictate: **`127.0.0.1:9010`**, Cleanup **off**, transcription model **`whisper-1`** (or match your `-m` model name if Check fails).

### Caveats

- You manage GGML model files and rebuilds yourself.
- No `/models` — Settings **Check** may only confirm reachability via defaults.
- `--convert` helps with non-WAV uploads from ClipDictate’s recorder.

---

## LiteLLM proxy (one URL, multiple backends)

**Project:** [BerriAI/litellm](https://github.com/BerriAI/litellm) · **Docs:** [Audio transcription](https://docs.litellm.ai/docs/audio_transcription) · [Proxy config](https://docs.litellm.ai/docs/proxy/configs)

LiteLLM is an **OpenAI-compatible gateway**. Point ClipDictate at the proxy; route transcription to Speaches (or whisper.cpp) and chat to **Ollama** on the same `/v1` root.

| | |
|---|---|
| **Endpoints** | `POST /v1/audio/transcriptions`, `POST /v1/chat/completions`, `GET /v1/models` (when configured) |
| **Example address** | `127.0.0.1:4000` |
| **Cleanup** | Yes, when a chat model is in `model_list` |
| **Hardware** | Lightweight proxy; backends define CPU/GPU needs |

### Example `config.yaml`

Assumes Speaches on port **8000** and Ollama on **11434**:

```yaml
model_list:
  - model_name: whisper
    litellm_params:
      model: openai/Systran/faster-distil-whisper-small.en
      api_base: http://127.0.0.1:8000/v1
      api_key: none
    model_info:
      mode: audio_transcription

  - model_name: gpt-4o-mini
    litellm_params:
      model: ollama/llama3.2
      api_base: http://127.0.0.1:11434

general_settings:
  master_key: sk-local
```

```bash
pip install 'litellm[proxy]'
litellm --config /path/to/config.yaml
# listens on http://0.0.0.0:4000
```

ClipDictate: **`127.0.0.1:4000`**, API key **`sk-local`**, transcription model **`whisper`**, cleanup model **`gpt-4o-mini`** (maps to Ollama above).

### Caveats

- Three moving parts (LiteLLM + STT backend + Ollama) — more setup, maximum flexibility.
- `model_name` values must match what you select in ClipDictate.
- Pull the Ollama model (`ollama pull llama3.2`) before enabling Cleanup.

---

## vLLM (Whisper STT, GPU-focused)

**Project:** [vllm-project/vllm](https://github.com/vllm-project/vllm) · **Docs:** [Speech to text](https://docs.vllm.ai/en/latest/serving/online_serving/speech_to_text/)

vLLM serves **`POST /v1/audio/transcriptions`** for Whisper-family models. A single `vllm serve openai/whisper-…` process is **transcribe-only** — no chat on that same server.

| | |
|---|---|
| **Endpoints** | `POST /v1/audio/transcriptions` |
| **Example address** | `127.0.0.1:8000` |
| **Example models** | `openai/whisper-large-v3-turbo`, `openai/whisper-large-v3` |
| **Cleanup** | No on the Whisper server — use LiteLLM + chat backend if needed |
| **Hardware** | NVIDIA/AMD GPU on Linux is the happy path; **macOS Apple Silicon support is experimental** |

### Example

```bash
pip install 'vllm[audio]'
vllm serve openai/whisper-large-v3-turbo --host 127.0.0.1 --port 8000
```

ClipDictate: **`127.0.0.1:8000`**, model **`openai/whisper-large-v3-turbo`**, Cleanup **off**.

### Caveats

- Heavier install than Speaches or whisper.cpp.
- For maximum Mac performance without the OpenAI API shape, upstream docs often point to native **mlx-whisper** — that path is **not** ClipDictate-compatible without a separate OpenAI adapter.

---

## Troubleshooting

| Symptom | Likely cause |
|---------|----------------|
| Check succeeds but dictation fails | Transcription model id wrong — use exact id from `/v1/models` or server docs |
| HTTP 404 on dictation | Server missing `/v1/audio/transcriptions` or wrong base URL (ClipDictate adds `/v1` — don’t double it) |
| Cleanup fails, raw text OK | Server has no chat — disable Cleanup or add LiteLLM/LocalAI chat |
| Timeouts on long clips | CPU inference; try a smaller/faster model or native Metal build |
| “Recording too long” | ClipDictate limit (2 min / 25 MB), not the server |

---

## Privacy reminder

With Custom server, audio and transcript text go to **your** HTTP endpoint only. ClipDictate still does not log transcript content by default. Prefer `127.0.0.1` or LAN addresses; Settings warns on public **HTTP** hosts.

---

## References

- [OpenAI — Create transcription](https://platform.openai.com/docs/api-reference/audio/createTranscription)
- [OpenAI — Chat completions](https://platform.openai.com/docs/api-reference/chat/create)
- ClipDictate cleanup prompt: [`cleanup-prompt.md`](cleanup-prompt.md)
