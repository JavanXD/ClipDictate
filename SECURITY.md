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

- `~/Projects/.secrets/clipdictate-openai.txt` (canonical OpenAI key)
- `Secrets/openai_api_key.txt` (symlink or gitignored copy)
- `Secrets/codesign-identity.txt`
- `.env` files
- Real OpenAI API keys anywhere in the tree

Use the committed `*.example` templates only.
