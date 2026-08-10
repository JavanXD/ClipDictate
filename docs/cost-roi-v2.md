# ClipDictate V2 Cost & ROI

## Overview
This doc estimates your **per-subscriber monthly cost** for the V2 fair-usage cap and the **subscription price** you need to cover costs and hit a target margin, assuming Apple takes **30%** of subscription revenue.

## Assumptions (edit these)
- Fair usage cap billed to the end user: **12 hours spoken text per month**
- Audio duration used for pricing: **recorded audio duration server-side**
- Minutes per month at cap:
  - `minutesPerMonth = 12 * 60 = 720`
- Apple take rate: **30%**
  - You keep `netRevenueFraction = 0.70`
- Cleanup:
  - Cleanup definition: optional **text-only** second pass on raw transcript (no audio)
  - Cleanup is **enabled by default** for the typical subscription user.
  - Cleanup cost estimate (all-in): `cleanupCostPerMonth = $0.10` (adjust once you know your real cleanup token usage)

### Transcription model cost assumptions (update with your real OpenAI model pricing)
Because token/audio-token pricing can change, treat these as placeholders until you plug in the **actual rates from your OpenAI pricing/dashboard**.

- Scenario A (default / cheaper): `transcribeCostPerMinute = $0.003`
- Scenario B (higher quality): `transcribeCostPerMinute = $0.006`

> If you later switch models, update only `transcribeCostPerMinute`.

## Per-user monthly cost (at cap)
Define:
- `transcriptionCost = minutesPerMonth * transcribeCostPerMinute`
- `totalCostPerMonth = transcriptionCost + cleanupCostPerMonth`

### Scenario A: mini (`$0.003/min`)
- `transcriptionCost = 720 * 0.003 = $2.16`
- `totalCostPerMonth = $2.16 + $0.10 = $2.26`

### Scenario B: full (`$0.006/min`)
- `transcriptionCost = 720 * 0.006 = $4.32`
- `totalCostPerMonth = $4.32 + $0.10 = $4.42`

## Break-even subscription price (with 30% Apple take)
Let:
- `P = subscription price per month (what you list)`
- Your net revenue per user: `netRevenue = 0.70 * P`

Break-even means `netRevenue = totalCostPerMonth`.

So:
- `P_breakEven = totalCostPerMonth / 0.70`

### Scenario A
- `P_breakEven = 2.26 / 0.70 = $3.23`

### Scenario B
- `P_breakEven = 4.42 / 0.70 = $6.31`

## “Good margin” pricing
Choose a margin definition and compute accordingly.

## Tax note (if $P includes tax)
If the customer-facing price `P` includes **19% tax**, and Apple’s commission is effectively applied to the pre-tax proceeds (typical for VAT flows):
- `preTaxPrice = P / 1.19`
- `netRevenue = 0.70 * preTaxPrice`

Then reuse the same formulas below with `netRevenue` based on pre-tax revenue.

### Option 1 (recommended): target profit as a fraction of net revenue
Let:
- `m = desired profit fraction of net revenue` (e.g. `m = 0.70` means you want profit = 70% of net revenue)
- Costs fraction of net revenue = `(1 - m)`

Equation:
- `totalCostPerMonth = (1 - m) * netRevenue = (1 - m) * 0.70 * P`

Solve:
- `P_required = totalCostPerMonth / ((1 - m) * 0.70)`

Example: **m = 0.50 profit of net revenue** (i.e. costs are 50% of net revenue)
- Denominator = `(1 - m) * 0.70 = 0.50 * 0.70 = 0.35`
- `P_required = totalCostPerMonth / 0.35`

#### Scenario A (mini)
- Denominator = `0.50 * 0.70 = 0.35`
- `P_required = 2.26 / 0.35 = $6.46`  (round to a price like `$6.99` or `$7.49`)

#### Scenario B (full)
- `P_required = 4.42 / 0.35 = $12.63`  (round to a price like `$12.99` or `$13.99`)

### Option 2: target profit as a fraction of your *listed price* (gross)
If instead you define “profit margin” on the listed price `P`, then:
- Profit per month = `0.70*P - totalCostPerMonth`
- ROI (as profit/P) = `(0.70*P - totalCostPerMonth) / P = 0.70 - (totalCostPerMonth / P)`

Solve for ROI target `r` (e.g. `r = 0.50` means profit is 50% of `P`):
- `0.70 - (totalCostPerMonth / P) = r`
- `totalCostPerMonth / P = 0.70 - r`
- `P_required = totalCostPerMonth / (0.70 - r)`

## ROI definition you can use in dashboards
Two common options:

1. **ROI on listed price (gross)**:
   - `ROI = profit / P = (0.70*P - totalCostPerMonth) / P`
2. **ROI on cost (cost-return)**:
   - `ROI_costBased = profit / totalCostPerMonth`

Pick one and keep it consistent.

## Billing/cap note (important)
This cost model uses the assumption that at cap usage, you’re effectively paying the transcription+cleanup cost per user-month.

If your “charge for everything” policy deducts credits before transcription success (upload accepted / processing started), your **cost at cap** stays similar, but your **effective cost per successful clipboard copy** will differ.

## What to update next (to make this exact)
- [ ] Replace `transcribeCostPerMinute` placeholders with your actual OpenAI billing rates for the transcription model you ship in V2
- [ ] Measure actual cleanup token usage under:
  - cleanup enabled rate (percentage of users opting in)
  - average transcript length
  - chosen cleanup model + prompt length

Once you plug those in, you can compute “best margin” pricing with far tighter bounds.

