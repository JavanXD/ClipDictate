/**
 * OpenAI-shaped adapter for ClipDictate → Workers AI.
 *
 *   POST /v1/audio/transcriptions  → @cf/openai/whisper-large-v3-turbo
 *   POST /v1/chat/completions      → cleanup LLM (GLM Flash by default)
 *   GET  /v1/models
 *
 * Set CLIPDICTATE_API_KEY with `wrangler secret put CLIPDICTATE_API_KEY`.
 * Do not log transcript or audio.
 */

type WorkersAI = {
  run(model: string, input: Record<string, unknown>): Promise<unknown>;
};

export interface Env {
  AI: WorkersAI;
  CLIPDICTATE_API_KEY: string;
}

const TRANSCRIBE_MODEL = "@cf/openai/whisper-large-v3-turbo";
const DEFAULT_CHAT_MODEL = "@cf/zai-org/glm-4.7-flash";
const CHAT_MODELS = [
  DEFAULT_CHAT_MODEL,
  "@cf/meta/llama-3.1-8b-instruct-fast",
] as const;
const MAX_UPLOAD_BYTES = 25 * 1024 * 1024;

const MODEL_LIST = [
  { id: "whisper-1", object: "model" as const },
  { id: TRANSCRIBE_MODEL, object: "model" as const },
  ...CHAT_MODELS.map((id) => ({ id, object: "model" as const })),
];

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const path = normalizePath(url.pathname);

    if (request.method === "GET" && (path === "/" || path === "/health")) {
      return json({ ok: true, service: "clipdictate-speech" });
    }

    if (!authorize(request, env.CLIPDICTATE_API_KEY)) {
      return jsonError(401, "Missing or invalid API key.");
    }

    try {
      if (request.method === "GET" && path === "/models") {
        return json({ object: "list", data: MODEL_LIST });
      }

      if (request.method === "POST" && path === "/audio/transcriptions") {
        return await transcribe(request, env);
      }

      if (request.method === "POST" && path === "/chat/completions") {
        return await chat(request, env);
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : "Worker failed.";
      return jsonError(502, message);
    }

    return jsonError(404, "Not found.");
  },
};

async function transcribe(request: Request, env: Env): Promise<Response> {
  const form = await request.formData();
  const file = form.get("file");
  if (!(file instanceof File)) {
    return jsonError(400, "Missing multipart file field.");
  }
  if (file.size > MAX_UPLOAD_BYTES) {
    return jsonError(413, "Audio is larger than 25 MB.");
  }

  const language = optionalString(form.get("language"));
  const requested = optionalString(form.get("model"));
  const model = resolveTranscribeModel(requested);
  const audio = arrayBufferToBase64(await file.arrayBuffer());

  const result = (await env.AI.run(model, {
    audio,
    task: "transcribe",
    ...(language ? { language } : {}),
  })) as { text?: string };

  return json({ text: result.text ?? "" });
}

async function chat(request: Request, env: Env): Promise<Response> {
  const body = (await request.json()) as {
    model?: string;
    messages?: Array<{ role?: string; content?: string }>;
    temperature?: number;
    max_tokens?: number;
  };

  const messages = (body.messages ?? [])
    .filter((message) => typeof message.content === "string")
    .map((message) => ({
      role: message.role === "system" || message.role === "assistant" ? message.role : "user",
      content: message.content ?? "",
    }));

  if (messages.length === 0) {
    return jsonError(400, "Missing messages.");
  }

  const model = resolveChatModel(body.model);
  const maxTokens = body.max_tokens;
  const result = (await env.AI.run(model, {
    messages,
    temperature: body.temperature,
    max_tokens: maxTokens,
    // Reasoning models (GLM Flash) can spend max_tokens on thinking; keep an output budget.
    ...(typeof maxTokens === "number" ? { max_completion_tokens: maxTokens } : {}),
  })) as Record<string, unknown>;

  const content = extractChatText(result);
  return json({
    id: "clipdictate-chat",
    object: "chat.completion",
    model,
    choices: [
      {
        index: 0,
        message: { role: "assistant", content },
        finish_reason: "stop",
      },
    ],
    usage: result.usage ?? undefined,
  });
}

function authorize(request: Request, secret: string | undefined): boolean {
  if (!secret) {
    return false;
  }
  const header = request.headers.get("Authorization") ?? "";
  return secureEqual(header, `Bearer ${secret}`);
}

/** Constant-time string compare for bearer tokens (mitigates trivial timing leaks). */
function secureEqual(a: string, b: string): boolean {
  if (a.length !== b.length) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

function normalizePath(pathname: string): string {
  let path = pathname;
  while (path.length > 1 && path.endsWith("/")) {
    path = path.slice(0, -1);
  }
  if (path.startsWith("/v1/")) {
    return path.slice(3);
  }
  if (path === "/v1") {
    return "/";
  }
  return path;
}

function resolveTranscribeModel(requested: string | undefined): typeof TRANSCRIBE_MODEL | "@cf/openai/whisper" {
  if (requested === "@cf/openai/whisper") {
    return "@cf/openai/whisper";
  }
  return TRANSCRIBE_MODEL;
}

function resolveChatModel(requested: string | undefined): string {
  if (requested && (CHAT_MODELS as readonly string[]).includes(requested)) {
    return requested;
  }
  return DEFAULT_CHAT_MODEL;
}

function extractChatText(result: Record<string, unknown>): string {
  if (typeof result.response === "string") {
    return result.response;
  }
  const choices = result.choices;
  if (Array.isArray(choices) && choices[0] && typeof choices[0] === "object") {
    const message = (choices[0] as { message?: { content?: unknown } }).message;
    if (typeof message?.content === "string") {
      return message.content;
    }
  }
  return "";
}

function optionalString(value: FormDataEntryValue | null): string | undefined {
  if (typeof value !== "string") {
    return undefined;
  }
  const trimmed = value.trim();
  return trimmed.length === 0 ? undefined : trimmed;
}

function arrayBufferToBase64(buffer: ArrayBuffer): string {
  const bytes = new Uint8Array(buffer);
  let binary = "";
  const chunkSize = 0x8000;
  for (let i = 0; i < bytes.length; i += chunkSize) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunkSize));
  }
  return btoa(binary);
}

function json(value: unknown, status = 200): Response {
  return Response.json(value, { status });
}

function jsonError(status: number, message: string): Response {
  return json({ error: { message } }, status);
}
