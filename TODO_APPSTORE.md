# ClipDictate — App Store (later)

> **Maintainer notes only.** This file is a possible future paid edition — not a product promise.
> The MIT GitHub project is BYOK (your OpenAI key). None of the subscription / cap / StoreKit work below is implemented.

Day-to-day open work lives in [`TODO.md`](TODO.md). Public estimate rates: [`docs/usage-estimates.md`](docs/usage-estimates.md). Cost math for a hypothetical store SKU is in the appendix at the bottom of this file.

## Order

1. Sandbox + review-critical config  
2. Packaging / notarization / TestFlight  
3. App Store Connect + review notes  
4. Monetization (subscription, fair-usage cap, BYOK)

---

## 1. Sandbox + Review-Critical Configuration
- [ ] Enable App Sandbox and outgoing network connections. (macOS app review requirement)
- [ ] Add `NSMicrophoneUsageDescription` to `Info.plist`.
- [ ] Add required entitlements for microphone + network in sandbox.

Definition of done:
- [ ] App can request microphone permission and successfully reach your transcription backend under sandbox.

## 2. Packaging + Distribution (Code Signing, Notarization, TestFlight)
- [ ] Add code signing, notarization, and app icon.
- [ ] Implement launch-at-login helper if needed.
- [ ] Beta distribution plan:
  - [ ] TestFlight-style (if going through Apple)
  - [ ] Or distribution outside store (if review friction exists)
- [ ] Decide whether App Store distribution is feasible now based on hotkey implementation approach.

Definition of done (packaging):
- [ ] Release build runs on a clean machine and behaves as expected.

## 3. App Store Connect & Review Checklist
- [ ] Create an App Store Connect app record (bundle ID, SKU, versioning, build submission).
- [ ] Configure signing (certificates/profiles) so CI/local releases can produce consistent release artifacts.
- [ ] Create/confirm in-app purchases (subscription product IDs) in App Store Connect.
- [ ] Provide required app metadata (name, subtitle, description, keywords, support URL, marketing URL if needed).
- [ ] Prepare screenshots + App Store preview assets.
- [ ] Set privacy disclosures / Privacy Nutrition Label accurately:
  - [ ] microphone access usage
  - [ ] data collection (do you store/transmit audio/transcripts?)
  - [ ] clipboard usage (clipboard read/write behavior)
  - [ ] network transmission (upload to transcription endpoint)
- [ ] Provide any required privacy policy URL / Terms if your review requires it.
- [ ] Prepare review notes explaining “clipboard-only” behavior:
  - [ ] no insertion into the active field of other apps
  - [ ] menu bar utility behavior
  - [ ] what is uploaded (audio/transcript) and how long it’s retained (if applicable)

Definition of done (review):
- [ ] App submission is accepted and subscription purchases can be tested in TestFlight.

## 4. Subscription Monetization + Fair Usage Cap + BYOK (StoreKit 2)

Goal: Monetize with App Store subscriptions only, enforce a fair-usage cap that stops usage, and optionally allow paying “advanced” users to continue using BYOK (their own OpenAI key) after they hit the cap.

## Product / Policy Decisions (lock these in early)
- [ ] Subscription-only: no one-time credit packs (no consumables).
- [ ] Charging policy: “charge for everything” (include in T&C).
  - [ ] Define exactly what counts as a “charged job” (recommended: any submission that reaches server and starts processing, even if transcription later fails).
- [ ] Fair usage cap:
  - [ ] Credits/cap unit is based on audio duration (recommended: credits = audio-minutes, i.e. 12h = 720 minutes).
  - [ ] Cap size: **12 hours of spoken text per user per month** (measured by recorded audio duration server-side).
  - [ ] Reset cadence: **monthly**, but **anchored to the user’s subscription start day** (subscription can start any day; we remember that day).
  - [ ] Define what happens when cap is exceeded:
    - [ ] stop server-transcription calls
    - [ ] return `cap_exceeded` error code
    - [ ] optionally show a BYOK offer
- [ ] BYOK mode:
  - [ ] BYOK is only available to users who have an active subscription and are over the fair-usage cap.
  - [ ] BYOK is unavailable for non-paying users (even if they have an OpenAI key).
  - [ ] Decide whether BYOK is “client-direct to OpenAI” (recommended) or “proxy via backend” (less ideal because backend would still need to handle user keys).

Definition of done (policy):
- [ ] You can explain to a user (in 2-3 sentences) what’s counted and when the cap resets.

## “Cleanup” (what it means in this product)
- [ ] Cleanup is an optional second pass that takes the **raw transcript text** from speech-to-text and runs a **text-only rewrite** for clipboard quality.
- [ ] Cleanup is **enabled by default** for subscriptions (cleanup toggle exists, but default state = ON).
- [ ] Cleanup must not change intent or add facts: remove obvious disfluencies/repetitions/fragments while preserving meaning and technical terms.
- [ ] Cleanup is separate from transcription (two separate steps/toggles) to keep debugging transparent.

## Architecture Additions (StoreKit + Backend Metering)
### Add a backend metering layer (authoritative)
- [ ] Create a server (your own) with an endpoint that performs:
  - [ ] subscription entitlement check (Apple subscription)
  - [ ] usage accounting + cap enforcement
  - [ ] OpenAI transcription + optional cleanup if enabled (or cleanup can remain in app; transcript is still from server)
  - [ ] return transcript + updated usage stats
- [ ] Ensure the server is the single source of truth for “credits remaining”.
- [ ] Implement job idempotency:
  - [ ] client sends a `clientJobId` (UUID)
  - [ ] server returns same result if `clientJobId` was already processed

### Credits computation (authoritative + consistent)
- [ ] Pick a credits formula:
  - [ ] If credits are audio-minutes: `creditsUsed = max(1, ceil(durationSeconds / 60))` (or whatever you define)
  - [ ] If credits are audio-seconds: `creditsUsed = max(1, ceil(durationSeconds))`
- [ ] Determine where duration comes from:
  - [ ] prefer server-measured duration after decoding audio (recommended)
  - [ ] optionally also parse any `duration`/`usage` fields from OpenAI responses for display only
- [ ] Decide rounding rules and ensure the same rules apply for “failures” (empty/too short) since you’re charging for everything.

Definition of done (credits):
- [ ] For a given recorded clip, app and server report the same credits used (within your rounding expectations).

## Phase 1: Subscription Integration (StoreKit 2 in the macOS app)
- [ ] Add StoreKit 2 capability in the macOS app:
  - [ ] fetch available subscription products from App Store Connect
  - [ ] start purchase flow for chosen plan
  - [ ] restore purchases
  - [ ] track current entitlements in app state
- [ ] Implement a “payment gating” UX:
  - [ ] if no active subscription: show “subscribe” and disable server transcription
  - [ ] if active subscription: enable transcription
- [ ] Create a secure way for the app to prove entitlement to your backend:
  - [ ] use Apple receipt / StoreKit transaction data to obtain a token/assertion
  - [ ] send this to backend to validate subscription status

Definition of done (Phase 1):
- [ ] Subscribed users can trigger backend transcription.
- [ ] Non-subscribed users are blocked with a dedicated error code.

## Phase 2: Backend: Transcribe endpoint + metering + cap enforcement
- [ ] Create endpoint: `POST /v2/transcriptions`
  - [ ] input: audio file (multipart), transcription parameters (model, language mode), cleanup toggle/preset
  - [ ] input: `clientJobId` (idempotency key)
  - [ ] input: `authorization` / entitlement proof
  - [ ] output:
    - [ ] `jobId`
    - [ ] `rawTranscript`
    - [ ] `cleanedTranscript` (if cleanup enabled)
    - [ ] `creditsUsed`
    - [ ] `creditsRemaining`
    - [ ] `capPeriodEndsAt`
    - [ ] `modelUsed`
  - [ ] error codes:
    - [ ] `401/403`: not entitled
    - [ ] `429`: rate limits (optional)
    - [ ] `402` or custom: `cap_exceeded` (authoritative cap block)
    - [ ] `422`: invalid request (e.g. missing params)
    - [ ] `5xx`: transient server failures
- [ ] Implement metering:
  - [ ] compute duration server-side
  - [ ] compute credits used per policy (including “charge for everything” edge cases)
  - [ ] compute cap window server-side by anchoring `capPeriodStartAt` to the user’s subscription start day, then set `capPeriodEndsAt` = next month boundary of that same day
  - [ ] deduct credits (atomic transaction) at the defined stage in your pipeline
    - [ ] stage must be consistent with your T&C (recommended: deduct once audio is accepted and a processing attempt begins)
- [ ] Implement retry logic:
  - [ ] retry OpenAI calls on safe transient failures
  - [ ] do not double-deduct credits on retries (idempotency)
- [ ] Add privacy-safe logging:
  - [ ] log job id, timestamps, model, durations, error codes
  - [ ] do NOT log transcript content by default

Definition of done (Phase 2):
- [ ] You can simulate cap exceed and see `cap_exceeded` returned reliably.
- [ ] Credits never go negative and are not double-deducted on retries.

## Phase 3: App: usage display + “stop at cap” behavior
- [ ] Add a lightweight “credits / fair usage” UI for debugging and clarity:
  - [ ] in settings: show `creditsRemaining` and `capPeriodEndsAt` (fetched from backend)
  - [ ] in HUD or history rows: show `creditsUsed` per job (optional but useful)
- [ ] When backend returns `cap_exceeded`:
  - [ ] stop server transcription attempts
  - [ ] show a clear HUD message like “Fair usage cap reached. Subscribe or continue with your own API key.”
  - [ ] reveal BYOK option only if user is subscribed (and meets your “advanced” policy)

Definition of done (Phase 3):
- [ ] After cap is reached, server calls stop (no more paid backend usage).
- [ ] User gets a specific, non-generic error and an appropriate next action.

## Phase 4: BYOK Mode (only after cap, only for subscribed users)
### Decision: BYOK implementation route
- [ ] Implement BYOK as client-direct to OpenAI (recommended):
  - [ ] user enters their own API key in-app (stored in Keychain)
  - [ ] app calls OpenAI transcription endpoint directly
  - [ ] clipboard behavior remains identical to V1/V2
- [ ] Alternative option (if you choose proxy): backend would need to accept user API keys, which is usually worse for security and review.

### Policy gating
- [ ] BYOK toggle / button is shown only when:
  - [ ] entitlement is active
  - [ ] backend says `cap_exceeded` for the current period
- [ ] If subscription expires, BYOK must be disabled immediately.

### Metrics
- [ ] BYOK usage should NOT decrement your subscription credits (since user pays directly).
  - [ ] In history, mark jobs as `billingMode = byok` and `creditsUsed = 0` (or null).

Definition of done (Phase 4):
- [ ] Over-cap users can continue via BYOK without server transcription.
- [ ] Non-paying users cannot use BYOK.

## Phase 5: T&C-aligned “charge for everything” edge cases
- [ ] Enumerate edge cases and map to charging outcomes:
  - [ ] too-short recordings (<250ms threshold)
  - [ ] network failure during upload
  - [ ] transcription request timeout
  - [ ] invalid API key (server-side key) / 5xx
  - [ ] empty transcript
- [ ] Implement charging stage so it matches those outcomes:
  - [ ] if you charge “for everything the user submits”, deduct once server accepts the audio upload
  - [ ] if you charge “for every processing attempt”, deduct once the processing attempt starts
- [ ] Add explicit user messaging:
  - [ ] when a job is charged but fails (HUD should show an error, but also avoid confusion about “what happened”)

Definition of done (Phase 5):
- [ ] Your error handling + billing stage match what users see in T&C.

## Phase 6: Credits parsing (from OpenAI JSON) for display
- [ ] Implement parsing of any available OpenAI response fields for:
  - [ ] `duration` (if present)
  - [ ] `usage` (tokens/billing-related, if present)
- [ ] Use these for:
  - [ ] “estimated cost” display
  - [ ] debugging only
- [ ] Do NOT use these for enforcement; enforcement must be server-side.

Definition of done (Phase 6):
- [ ] App can show estimated vs metered values for transparency (optional).

## Phase 7: V2 History row upgrades
- [ ] Update history items to include:
  - [ ] `billingMode` (`subscription` or `byok`)
  - [ ] `creditsUsed` (0 for BYOK)
  - [ ] model used
  - [ ] whether cleanup ran
- [ ] Keep last 20 jobs locally (V1 behavior) + store extra fields.

Definition of done (Phase 7):
- [ ] Users can audit what happened and why jobs were blocked.

## Acceptance Criteria (App Store)
- [ ] App can be installed and used by subscribed users (subscription gating).
- [ ] Fair usage cap is enforced server-side; once exceeded, server transcription stops with `cap_exceeded`.
- [ ] HUD/messages are specific and show the next step.
- [ ] BYOK works only for subscribed users after cap is exceeded, and does not affect subscription credits.
- [ ] Charging policy is consistent with T&C and implemented deterministically.

## Open Questions (need your answers)
- [ ] Should cleanup be charged separately or included in the same credits unit?

---

## Appendix: hypothetical store cost model

Scratch math for a **possible** App Store SKU. Not used by the open-source BYOK app.

Assumptions (edit when pricing a store edition):

- Fair-usage cap billed to the subscriber: **12 hours** spoken audio per month (`720` minutes)
- Apple take: **30%** (`netRevenueFraction = 0.70`)
- Cleanup (text-only second pass): **~$0.10**/user-month placeholder
- Transcription: **$0.003/min** (mini) or **$0.006/min** (full)

At cap:

| Scenario | Transcription | + cleanup | Break-even list price (`cost / 0.70`) |
|----------|---------------|-----------|----------------------------------------|
| Mini | $2.16 | $2.26 | ~$3.23 |
| Full | $4.32 | $4.42 | ~$6.31 |

If the listed price `P` includes **19% VAT** and commission applies to pre-tax proceeds: `preTaxPrice = P / 1.19`, then `netRevenue = 0.70 * preTaxPrice`.

For a 50% profit-of-net-revenue target (`P = cost / 0.35`): mini ~$6.46 (round to $6.99 / $7.49); full ~$12.63 (round to $12.99 / $13.99).

Replace placeholders with live OpenAI rates and measured cleanup token use before locking a price.

