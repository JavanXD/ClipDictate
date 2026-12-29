/**
 * Regression tests for clipdictate-speech Worker HTTP behavior (no live deploy).
 */
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { buildSync } from "esbuild";
import test from "node:test";

const root = new URL("..", import.meta.url).pathname;
const bundleDir = mkdtempSync(join(tmpdir(), "clipdictate-worker-test-"));
const bundlePath = join(bundleDir, "worker.bundle.mjs");

buildSync({
  entryPoints: [join(root, "src/index.ts")],
  bundle: true,
  format: "esm",
  outfile: bundlePath,
  platform: "neutral",
  target: "es2022",
});

const { default: worker } = await import(bundlePath);

const env = {
  CLIPDICTATE_API_KEY: "unit-test-secret-value",
  AI: {
    run: async () => ({ text: "ok", response: "ok" }),
  },
};

test("GET /health is public", async () => {
  const res = await worker.fetch(new Request("https://example.test/health"), env);
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.ok, true);
});

test("GET /v1/models requires bearer", async () => {
  const res = await worker.fetch(new Request("https://example.test/v1/models"), env);
  assert.equal(res.status, 401);
});

test("GET /v1/models accepts valid bearer", async () => {
  const res = await worker.fetch(
    new Request("https://example.test/v1/models", {
      headers: { Authorization: "Bearer unit-test-secret-value" },
    }),
    env,
  );
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.object, "list");
  assert.ok(Array.isArray(body.data) && body.data.length > 0);
});

test("wrong bearer is rejected", async () => {
  const res = await worker.fetch(
    new Request("https://example.test/v1/models", {
      headers: { Authorization: "Bearer wrong" },
    }),
    env,
  );
  assert.equal(res.status, 401);
});

test("POST /v1/audio/transcriptions requires file", async () => {
  const form = new FormData();
  const res = await worker.fetch(
    new Request("https://example.test/v1/audio/transcriptions", {
      method: "POST",
      headers: { Authorization: "Bearer unit-test-secret-value" },
      body: form,
    }),
    env,
  );
  assert.equal(res.status, 400);
  const body = await res.json();
  assert.match(body.error?.message ?? "", /file/i);
});

test.after(() => {
  rmSync(bundleDir, { recursive: true, force: true });
});