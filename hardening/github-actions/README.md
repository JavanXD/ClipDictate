# GitHub Actions hardening

Applied in `.github/workflows/ci.yml` and `.github/workflows/release.yml`:

| Control | Purpose |
|--------|---------|
| Workflow `permissions: contents: read` | Default least-privilege `GITHUB_TOKEN` |
| Job `permissions: contents: write` (Release only) | Create releases / push tags when dispatching |
| `actions/checkout` `persist-credentials: false` | Do not leave repo credentials on the runner |
| Third-party actions pinned to full commit SHA | Supply-chain: immutable action ref |
| `concurrency` + `cancel-in-progress` | No overlapping runs on the same ref |
| Job `timeout-minutes` | Bound runaway jobs |

Dependabot watches `github-actions` in `.github/dependabot.yml`.

No `pull_request_target` workflows are defined (avoids untrusted fork code with write secrets).