# ADR-0014: Materiality Thresholds for Traffic-Triggered Replanning

Status: Proposed — becomes Accepted when Slice 11 begins and threshold values are
validated against realistic traffic-delta scenarios.

## Context

`docs/product/PRODUCT_SPEC.md`: "Re-route only when a configurable material benefit
or safety condition exists." `docs/product/ACCEPTANCE_SCENARIOS.md`: "Given active
navigation and a material traffic delay or closure, when reevaluation finds a
better feasible plan, then it recalculates route, energy, chargers, costs and
arrival SoC and explains the change." A naive "replan on any ETA change" policy
would replan constantly during ordinary traffic noise, which is disruptive (route/
charging-stop churn, wasted computation, distracting UI updates) and not what
"material" means in the product requirement.

## Decision (proposed)

`TrafficReevaluationPolicy` polls `DirectionsPort` periodically while
`ActiveTrip.state == .driving`. `TrafficReplanDecision.isMaterial` is true only when
**either**:
- ETA delay exceeds **both** an absolute threshold (e.g. 5 minutes) **and** a
  relative threshold (e.g. 10% of remaining trip time) — requiring both prevents a
  small absolute delay on a long trip and a small relative delay on a short trip
  from each triggering replans independently, at the wrong sensitivity for their
  respective trip lengths;
- **or** current-plan feasibility is violated (a planned charging stop becomes
  closed/unreachable, or a station's identity/confidence is invalidated upstream) —
  this always triggers regardless of ETA delta, because it's a correctness issue,
  not a preference optimization.

Threshold values are fields on `TrafficReevaluationPolicy` (versioned, testable
data — matching the same "no hidden magic constants" principle as ADR-0011), not
literals embedded in the decision function.

## Consequences (anticipated)

- Positive: replanning is triggered by genuine materiality, not by ordinary traffic
  measurement noise, directly satisfying "Re-route only when a configurable
  material benefit ... exists."
- Positive: because thresholds are data, they can be tuned from observed behavior
  (e.g. "too many replans on short urban trips") without touching the policy's
  decision logic — and each threshold value is independently unit-testable at its
  boundary.
- Risk to validate during Slice 11: threshold values are provisional estimates
  (5 minutes / 10%) pending real-world tuning; the "no flapping" test
  (`docs/Architecture/07-TESTING-STRATEGY.md`) — repeated small deltas around the
  threshold must not cause repeated replans — needs to pass with whatever final
  values are chosen, which may require hysteresis (a higher threshold to *trigger*
  replanning than to *avoid* re-triggering immediately after) beyond the simple
  dual-threshold check described above.

## Alternatives considered

- **Replan on any ETA increase.** Rejected: produces constant replanning under
  ordinary traffic noise, directly contradicting the "material benefit" requirement
  and creating a poor, distracting navigation experience.
- **Fixed time-based replan interval only (e.g. "recompute every 10 minutes"),
  ignoring materiality.** Rejected: doesn't distinguish a genuinely stale plan from
  one still perfectly valid, and would either replan too often (wasting computation,
  causing UI churn) or too rarely (missing a genuinely material delay) depending on
  the chosen interval — materiality-based triggering responds to the actual
  condition instead of a proxy for it.
