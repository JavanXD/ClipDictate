# Security Policy

## Supported versions

ClipDictate is under active development. Please report issues against the latest `main` commit.

## Reporting a vulnerability

Please **do not** open a public GitHub issue for security-sensitive reports (credential leaks, privilege issues, unexpected network exfiltration, etc.).

Email the maintainer via the address on the GitHub profile, or open a **private** security advisory on the repository if enabled.

Include:

- ClipDictate version / commit
- macOS version
- Steps to reproduce
- Impact assessment

## Secrets hygiene

Never commit:

- `Secrets/openai_api_key.txt`
- `Secrets/codesign-identity.txt`
- `.env` files
- Real OpenAI API keys anywhere in the tree

Use the committed `*.example` templates only.
