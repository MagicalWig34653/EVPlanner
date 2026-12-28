# ADR-0012: Price Resolution with Explicit Confidence and Range

Status: Accepted — validated in Slice 9 against real `EffectivePriceResolver` code
and fixture data (see "Validation and deviations" below for what changed during
implementation and what remains open).

## Context

`docs/product/PRODUCT_SPEC.md`: "Prices may be uncertain or unavailable and must
never be presented as guaranteed" and "Cost calculation stores assumptions and an
estimated range when inputs are incomplete." `docs/engineering/PRICING_PROVIDER_AND_POI_MODEL.md`
requires `PersonalTariff` to never mutate provider-observed data, with resolution as
a deterministic application/domain service. GoingElectric provides pricing only
partially (Open Decision #3), so most `EffectivePrice` values will initially rest on
user-entered `PersonalTariff` data rather than a rich public price feed.

## Decision (proposed)

`EffectivePriceResolver` (pure `EVDomain` service) resolves in strict priority
order: matching, currently-valid `PersonalTariff` (by `priority`, filtered by
`countryScope`/`validity`) first; `PriceObservation` from the charging-data source
second; otherwise unresolved. `EffectivePrice` carries either a point `amount` (only
when inputs are complete and unambiguous) or a `range` (when a required component —
e.g. session fee — is missing or a currency mismatch requires an explicit
assumption), always paired with a `DataConfidence` and a `PlanExplanation.Fact`
naming which source/tariff won. No component of a `PersonalTariff` or
`PriceObservation` is ever mutated by the resolver — resolution produces a new
`EffectivePrice` value, leaving both inputs intact for audit and later re-resolution.

## Consequences (anticipated)

- Positive: "never presented as guaranteed" becomes a type-level property — UI code
  consuming `EffectivePrice` must handle the `range` case, it cannot accidentally
  treat every price as a confident point value.
- Positive: because `PersonalTariff` and `PriceObservation` are never mutated,
  changing or removing a personal tariff later doesn't corrupt any historical
  `TripPlanRevision`'s frozen cost estimate (which stored the *resolved*
  `EffectivePrice`, not a live reference).
- Risk to validate during Slice 9: with GoingElectric pricing data sparse (Open
  Decision #3), most early `EffectivePrice` results may fall back to `range` or
  remain unresolved absent a `PersonalTariff` — acceptable per the product
  requirement, but the UI's empty/uncertain-price state (`docs/product/DESIGN_QUALITY.md`
  degraded states) needs to be genuinely good, not an afterthought, given how often
  it will be shown initially.

## Alternatives considered

- **Silently default to zero or a rough estimate when price data is missing.**
  Rejected outright: directly violates "must never be presented as guaranteed" and
  would produce a confidently wrong total-cost figure.
- **Block plan creation entirely when price data is incomplete.** Rejected:
  contradicts the product requirement that incomplete price data still produces a
  usable plan with a *range*, not a hard failure — pricing is one optimizer input
  among several (`docs/Architecture/05-PLANNING-PIPELINE.md`), not a gate on
  planning itself.

## Validation and deviations (Slice 9)

- **Gap-filling and range construction, validated against real code.** A
  winning `PersonalTariff` may be partial (e.g. only `energyRate`);
  `EffectivePriceResolver` fills a missing component from the winning
  `PriceObservation` only when the currencies agree, never mixing currencies
  silently. When `energyRate` or `sessionFee` is still unresolved, the
  returned `range`'s bounds are derived only from real values found anywhere
  in the supplied observations/tariffs — never a fabricated number — and
  degrade to a degenerate (zero-width) range when genuinely no evidence
  exists anywhere, which is the honest answer to "we have zero information,"
  not a bug.
- **Tariffs are matched to the candidate's organization, not just country and
  validity** (Codex review, two rounds) — a `PersonalTariff` only prices a
  station whose operator or mobility-provider identity it actually names.
  The same organization scoping applies to the "scan other tariffs for real
  range evidence" step, so an unrelated organization's tariff can never
  bound a candidate's range either.
- **`PriceObservation.validFrom` is honored both for winning-observation
  selection and for range-evidence scanning** (Codex review, two rounds — the
  first fix only stopped a future-dated observation from winning outright;
  it could still silently inflate a range's upper bound via the evidence
  scan until the second round's fix applied the same filter there).
- **Price data source beyond `PersonalTariff` remains open.** GoingElectric
  supplies no live price field (`06-API-CONTRACT.md`), so `PriceObservation`
  is fully built, resolved, and tested against fixtures, but is never
  populated by any live adapter yet — most early `EffectivePrice` results
  rest on `PersonalTariff` data alone, exactly as this ADR anticipated.
