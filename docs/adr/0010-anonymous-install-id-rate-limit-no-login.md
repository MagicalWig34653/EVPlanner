# ADR-0010: Anonymous Install-ID Rate Limiting Instead of Login

Status: **Superseded by ADR-0019** — this ADR's entire mechanism (proxy-side
token-bucket rate limiting keyed on an install ID) protected `EVPlannerAPI`,
which no longer exists. There is no server-side component left to rate-limit
against; GoingElectric enforces its own limits directly against the shared
embedded API key (see ADR-0019's Consequences for the resulting tradeoff).
Kept for historical record; do not implement against this ADR.

## Context

The user explicitly wants no user login for `EVPlannerAPI` — but a proxy with no
identity check at all is an open relay: anyone who discovers its URL can consume
the operator's GoingElectric quota, unbounded. Without login, there is no strong
identity to rate-limit against; this is a fundamental limitation, not something a
clever design fully solves. Full protection (Apple App Attest, verifying the
request genuinely comes from an unmodified instance of this app) requires a paid
Apple Developer Program membership, which does not exist yet
(`docs/engineering/PLATFORM_STRATEGY.md`).

## Decision

The app generates an anonymous UUID on first launch, stores it in the Keychain, and
sends it as `X-EVP-Install` on every request (`docs/Architecture/06-API-CONTRACT.md`).
The proxy applies a token-bucket rate limit keyed on this install ID **and**
independently on request IP, plus a hard daily cap on total GoingElectric upstream
calls regardless of client identity. When the daily cap is reached, the proxy serves
stale cached data (marked via `X-EVP-Freshness: stale`) rather than failing outright,
matching `CLAUDE.md`'s "Navigation must degrade safely." App Attest is planned as an
additive hardening layer once Developer Program membership exists — at that point
the install-ID header becomes cryptographically verifiable rather than a
self-asserted value, without changing the app-facing contract shape.

## Consequences

- Positive: no login friction, matching the explicit user requirement — the proxy
  never sees or stores any personal identifier, satisfying `CLAUDE.md`'s
  location/privacy-minimization intent by construction (nothing personal is even
  collected).
- Positive: the daily-cap-with-stale-fallback design means a worst-case abuse
  scenario degrades UX (stale station data) rather than causing an outage or a
  GoingElectric contract violation from excess calls.
- Positive: the migration path to App Attest later doesn't require redesigning the
  request contract — `X-EVP-Install` already exists as a header; App Attest adds a
  second header/verification step alongside it.
- Negative — stated plainly, not hidden: an anonymous, self-asserted install ID is
  **spoofable**. A motivated actor can generate arbitrary UUIDs and evade the
  per-install-ID bucket, falling back only on the IP-based bucket and the global
  daily cap. This is why the daily cap (a limit no per-identity scheme can bypass)
  is the actual backstop, not the install-ID bucket alone.
- Negative: IP-based rate limiting has known false-sharing problems under carrier-
  grade NAT (many real mobile users behind one IP). Accepted as a secondary signal,
  not the primary one, precisely because of this weakness — the install-ID bucket is
  primary, IP is a coarse secondary layer, and the daily cap is the hard floor.

## Alternatives considered

- **Require user login (Sign in with Apple or similar).** Rejected: explicit user
  requirement is no login. Login would provide a strong per-user identity for rate
  limiting but adds account-management scope (`CLAUDE.md`'s "no secrets," privacy
  minimization) not asked for.
- **App Attest from day one.** Rejected for now, not permanently: requires paid
  Developer Program membership that does not currently exist
  (`docs/engineering/PLATFORM_STRATEGY.md`), which would block the entire charging-
  data integration (Slice 6/7) on an unrelated business decision. Planned as an
  additive upgrade once membership exists (see Decision).
- **IP-only rate limiting, no install ID.** Rejected: weaker in both directions —
  worse false-positive rate under NAT and trivially defeated by an attacker
  rotating IPs, with no install-level signal at all to fall back on.
