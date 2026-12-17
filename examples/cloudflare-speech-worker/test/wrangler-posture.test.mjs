/**
 * Config posture: wrangler.jsonc must keep hardened fields.
 */
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import test from "node:test";

const root = new URL("..", import.meta.url).pathname;
const raw = readFileSync(join(root, "wrangler.jsonc"), "utf8");

test("preview_urls disabled", () => {
  assert.match(raw, /"preview_urls"\s*:\s*false/);
});

test("observability enabled", () => {
  assert.match(raw, /"observability"/);
  assert.match(raw, /"enabled"\s*:\s*true/);
});

test("no limits block in config", () => {
  assert.doesNotMatch(raw, /"limits"\s*:/);
});

test("workers_dev false implies no vars secrets", () => {
  if (/\"workers_dev\"\s*:\s*false/.test(raw)) {
    assert.doesNotMatch(raw, /\"vars\"/);
  }
});