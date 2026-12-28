# ADR-0016: Foundation Models as an Availability-Gated Intent Layer

Status: Proposed — becomes Accepted when Phase 7 (`docs/engineering/ROADMAP_SEED.md`)
begins.

## Context

`docs/engineering/AI_AND_MCP_FUTURE.md`: Apple Foundation Models are to be "used
only as an intent and explanation layer," with typed tools (`searchDestination`,
`setCountryProviderPolicy`, `applyTariff`, `addAmenityStop`, `comparePlans`,
`requestReplan`) and domain services remaining authoritative — "no invented prices,
stations, availability or SoC." `docs/product/ACCEPTANCE_SCENARIOS.md`: "Given a
natural-language planning request, when AI produces structured intent, then
deterministic use cases validate every provider, tariff, amenity and route
constraint before the trip changes." Foundation Models require a recent OS version,
and the project's minimum OS is iOS 18/macOS 15 (ADR-0003) — meaningfully older
than Foundation Models' availability floor.

## Decision (proposed)

Foundation Models integration lives entirely in a new module, `EVIntelligence`,
depending only on `EVApplication` (same shape as `EVCarPlay` in ADR-0015 — an
observer/caller of existing use cases, never a new authority). Every model-produced
output is a typed, `Codable` structured generation result mapped to one of the named
tool calls above; each tool call is executed as a normal `EVApplication` use-case
invocation, going through the *same* validation (`ConstraintFilter`,
`CountryPolicyResolver`, `EffectivePriceResolver`, etc.) that a manually-driven UI
action would — the model never writes directly to a repository or bypasses a use
case. All Foundation Models APIs are wrapped behind `@available` checks; on an
unsupported OS or device, `EVIntelligence`'s entry points return a typed
"unavailable" result and the app's manual planning UI remains the fully-functional
fallback, per the requirement for "graceful fallback when the model is unavailable
or unsupported."

## Consequences (anticipated)

- Positive: "domain services remain authoritative" and "deterministic use cases
  validate every ... constraint before the trip changes" are structural, not
  policy — there is no code path where a Foundation Models output writes to
  persistence without passing through the same use case a human-driven UI action
  uses.
- Positive: because `EVIntelligence` depends only on `EVApplication`, it can be
  deleted with the same clean-removal property as `EVCarPlay` (ADR-0015) — the app
  is fully functional without it, matching the "future intelligence" framing in
  `docs/product/PRODUCT_SPEC.md` (an addition, not a foundation).
- Positive: the availability gate means the OS 18/15 minimum (ADR-0003) doesn't
  need to be raised for the whole app just to support this one feature area later.
- Risk to validate when Phase 7 begins: "explicit user confirmation for material
  trip changes while navigating" (a stated requirement in `AI_AND_MCP_FUTURE.md`)
  needs a concrete UX design at that time — this ADR fixes the validation
  architecture but deliberately does not pre-design that confirmation flow now,
  since it depends on UI patterns that don't exist yet.

## Alternatives considered

- **Let structured generation output write to persistence directly, validated only
  by the model's own prompt constraints.** Rejected outright: directly contradicts
  "AI must not invent route facts, prices, availability or energy feasibility" and
  the acceptance scenario's explicit requirement that deterministic use cases
  validate every change — prompt-level constraints are not a substitute for typed,
  testable domain validation.
- **Require the app's overall minimum OS to match Foundation Models' floor.**
  Rejected: would force every user, on every platform, onto a much newer OS just to
  install the app at all, for a feature area explicitly scoped as a later addition
  — contradicts ADR-0003's device-coverage reasoning for no benefit to users who
  will never touch the AI feature.
