# ADR-0009: Backend Variant B — Thin Proxy, GoingElectric as Upstream

Status: **Superseded by ADR-0019** — GoingElectric's current API usage terms
require direct on-device access; the proxy architecture decided here no longer
exists. Kept for historical record of the reasoning that was valid at the time;
do not implement against this ADR.

## Context

`docs/engineering/ENGINEERING_BRIEF.md` requires an ADR comparing: (A) device-only
MVP using MapKit plus one charger source directly, (B) a thin backend proxy/
aggregator, (C) a full routing/charging backend — stating variant B as the likely
target, to be validated by the architect. `CLAUDE.md` requires "No secrets in the
app bundle or repository" and "Server-side credentials and aggregation logic belong
behind a backend boundary." The user has selected GoingElectric (goingelectric.de)
as the charging-data source and explicitly wants the API key kept off-device via a
proxy on their own infrastructure, with no user login.

## Decision

Confirm variant B. Build `EVPlannerAPI`, a thin PHP proxy (own, separate project), sitting
between the app and GoingElectric. The proxy holds the GoingElectric API key
server-side, normalizes GoingElectric's response shape into the app-facing contract
in `docs/Architecture/06-API-CONTRACT.md`, performs corridor-query tile
decomposition and caching in MariaDB, and enforces rate limiting. The app never
talks to GoingElectric directly.

## Consequences

- Positive: variant A (direct client-to-GoingElectric) is structurally impossible to
  reach for by accident — the only `ChargingStationPort` implementation shipped is
  `EVChargingAPIClient`, which only knows how to talk to `EVPlannerAPI`.
- Positive: `EVDomain`/`EVApplication` are completely insulated from GoingElectric's
  schema (ADR-0008's same reasoning, applied to charging data instead of routing) —
  a future second or replacement data source changes the proxy and
  `EVChargingAPIClient`'s mapping only.
- Positive: corridor-query tile decomposition (needed because GoingElectric only
  offers radius/bbox queries, not corridor queries) happens once, server-side,
  shared across all app installs via the MariaDB cache — doing it client-side would
  multiply GoingElectric API calls by the number of concurrent users.
- Negative: the proxy is now a second deployable system with its own operational
  burden (hosting, TLS, monitoring) — accepted as the necessary cost of not shipping
  a secret in the app bundle, which is a `CLAUDE.md` hard constraint, not a
  preference.
- Negative: proxy availability becomes a dependency for fresh charging data; the
  app must degrade gracefully when the proxy is unreachable
  (`docs/Architecture/06-API-CONTRACT.md` failure handling section), per
  `CLAUDE.md`'s "Navigation must degrade safely."

## Alternatives considered

- **A: Device-only, GoingElectric API key embedded in the app.** Rejected: directly
  violates `CLAUDE.md`'s no-secrets-in-bundle rule; the key would be extractable
  from the app binary, and GoingElectric's rate limits would apply per-key across
  all installs simultaneously with no way to shape or cache traffic.
- **C: Full routing/charging backend** (backend also performs route calculation,
  not just charging-data aggregation). Rejected for this phase: the EV energy
  simulation and route planning are explicitly required to be client-side domain
  logic (`docs/Architecture/05-PLANNING-PIPELINE.md`, `CLAUDE.md`'s "deterministic
  domain use cases remain authoritative"), and a full backend would duplicate that
  logic server-side or move authority away from the client for no stated
  requirement. Revisiting is possible later if a genuine need for server-side route
  computation emerges (e.g. cross-device background replanning), but nothing
  currently requires it.
