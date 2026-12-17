# Security Policy

## Supported versions

ClipDictate is under active development. Please report issues against the latest `main` commit (or the newest GitHub Release).

## Reporting a vulnerability

Please **do not** open a public GitHub issue for security-sensitive reports (credential leaks, privilege issues, unexpected network exfiltration, and similar).

Prefer a **private GitHub security advisory** on this repository. If that is unavailable, contact the maintainer via the email on the GitHub profile.

Include:

- ClipDictate version or commit
- macOS version
- Steps to reproduce
- Impact assessment

## Secrets hygiene

Never commit:

- `Secrets/openai_api_key.txt` (gitignored copy or symlink)
- `Secrets/codesign-identity.txt`
- `~/Projects/.secrets/` or other out-of-repo key files
- `.env` files
- Real OpenAI API keys anywhere in the tree

Use the committed `*.example` templates only.

## Automated secret scanning

Every push and pull request runs [**gitleaks**](https://github.com/gitleaks/gitleaks) against the full git history (see `.gitleaks.toml` and the `gitleaks` job in [.github/workflows/ci.yml](.github/workflows/ci.yml)). Before making the repository public, also run gitleaks and [TruffleHog](https://github.com/trufflesecurity/trufflehog) locally if you change signing or API-key handling.
