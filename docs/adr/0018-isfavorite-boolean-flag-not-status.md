# ADR-0018: `isFavorite` as an Orthogonal Boolean Flag, Not a `TripPlan.Status` Value

Status: Accepted

## Context

`docs/product/PRODUCT_SPEC.md` §"Route library and continuity" states: "Routes
are first-class `TripPlan` objects with drafts, planned, active, completed,
favorite and archived states" — literally listing `favorite` as one value of a
single lifecycle-status enumeration, alongside `draft`/`planned`/`active`/
`completed`/`archived`.

`docs/Architecture/03-DOMAIN-MODEL.md` (written during the architecture
phase, before this slice) already flagged this as a "deliberate deviation"
and modeled `isFavorite` as an orthogonal `Bool` instead, but left it listed
as an open decision blocking Slice 2
(`docs/Architecture/08-IMPLEMENTATION-SLICES.md`'s open-decisions table:
"`isFavorite` as flag vs. status (deviation from `PRODUCT_SPEC.md`) |
Slice 2"). This ADR is Slice 2 formally closing that decision, per this
project's `CLAUDE.md`/session instructions, which require the choice to be
recorded explicitly rather than picked silently in code.

A single-status model where `favorite` is a sibling of `active`/`completed`
cannot represent the state every user of a "favorite trip" feature actually
wants: marking a currently-`active` or already-`completed` trip as a
favorite. Under a single enum, favoriting a trip would have to either (a)
overwrite its lifecycle status — losing the fact that it's still active or
already completed — or (b) be modeled as a sixth, mutually-exclusive state
that a trip falls out of the moment it changes lifecycle stage, which
contradicts the ordinary meaning of "favorite" as a durable user preference
independent of where the trip currently is in its lifecycle.

## Decision

`TripPlan.status: Status` keeps exactly the five lifecycle values from the
state machine already specified in `03-DOMAIN-MODEL.md`
(`draft`/`planned`/`active`/`completed`/`archived`), and `TripPlan.isFavorite:
Bool` is a separate, orthogonal field. A trip can be `.active` and
`isFavorite == true` simultaneously; favoriting/unfavoriting never
participates in the `Status` transition graph (`allowedTransitions` in
`EVDomain/TripPlan.swift`) and is never itself a "transition" with allowed/
forbidden predecessors — it is a plain mutable field set directly by a future
`ToggleFavoriteUseCase` (not yet built; out of Slice 2's scope).

## Consequences

- Positive: a trip can be favorited at any point in its lifecycle without
  losing or ambiguating its actual status — matches how "favorite" is used
  in every comparable product (a durable tag, not a lifecycle stage).
- Positive: the `TripPlan.Status` state machine (`draft → planned → active →
  completed`, `{draft, planned} → archived`, `completed → archived`) stays
  exactly as small as `03-DOMAIN-MODEL.md` already specifies — no sixth
  state, no additional forbidden-transition cases to reason about or test.
- Positive: `docs/Architecture/04-PERSISTENCE-AND-SYNC.md` already lists a
  separate `FavoriteRecord` in the synced-store table (independent of
  `TripPlanRecord`'s own columns) — this decision is consistent with, and
  was likely the reason for, that persistence-layer design; Slice 3 can map
  `TripPlan.isFavorite` to (or through) `FavoriteRecord` without revisiting
  this ADR.
- Negative: `PRODUCT_SPEC.md`'s literal wording ("...active, completed,
  favorite and archived states") no longer matches the implementation
  exactly. Accepted: the spec's intent (a user can mark a trip as a
  favorite) is fully served; only the literal mechanism (single enum vs.
  orthogonal flag) differs, and the deviation is now recorded here instead
  of silently diverging.

## Alternatives considered

- **`favorite` as a sixth `Status` case, exactly per `PRODUCT_SPEC.md`'s
  wording.** Rejected: cannot represent "active and favorited" or
  "completed and favorited," which are the two most common real cases for a
  favorite-trip feature (a trip is usually favorited *after* completing it,
  or a frequently-driven active route is favorited to make it discoverable
  again).
- **A `Set<Status>`-like "tags" field generalizing `isFavorite` into a
  broader tagging system.** Rejected as speculative scope: no acceptance
  scenario or product-spec requirement asks for arbitrary tags, only for
  favoriting; a single `Bool` is the smallest type that satisfies the actual
  requirement, and a richer tagging model can be introduced later as a
  non-breaking addition (an additive field) if a real requirement emerges.
