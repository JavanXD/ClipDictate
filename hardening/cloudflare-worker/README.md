# Cloudflare speech Worker hardening

Canonical config: `examples/cloudflare-speech-worker/wrangler.jsonc` and `src/index.ts`.

Apply to your account:

```bash
cd examples/cloudflare-speech-worker
npx wrangler secret put CLIPDICTATE_API_KEY
./deploy.sh
```

After you attach a **custom domain**, set `workers_dev: false` in `wrangler.jsonc` and redeploy so the Worker is not reachable on an alternate `*.workers.dev` hostname.

Do not add `limits.cpu_ms` on Free plans (Cloudflare upload error 100328).