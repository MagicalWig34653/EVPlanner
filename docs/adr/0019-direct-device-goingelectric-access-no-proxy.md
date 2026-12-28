# ADR-0019: Direct-from-Device GoingElectric Access — No Proxy

Status: Accepted · Supersedes ADR-0009 · Narrows ADR-0010's scope to void

## Context

ADR-0009 chose "Backend Variant B": a thin PHP proxy (`EVPlannerAPI`, a sibling
repo) holding the GoingElectric API key server-side, so the key would never ship
in the app bundle, per `CLAUDE.md`'s "No secrets in the app bundle or repository"
and "Server-side credentials... belong behind a backend boundary."

GoingElectric's current API usage terms require direct on-device access rather
than server-side proxying/redistribution of their data — the operator has
reviewed those terms and this ADR implements the resulting constraint. This is a
hard external requirement, not a preference: it cannot be satisfied by keeping
the proxy in any form (thin cache, pass-through, or otherwise), because the
terms specifically govern how the *data itself* may be fetched, cached, and
attributed, not just how the API key is protected.

This directly reopens the tradeoff ADR-0009 rejected in its own "Alternatives
considered" (Variant A: device-only, embedded key) — the situation has changed
since that decision, not the reasoning that produced it.

## Decision

Remove the proxy architecture entirely. `EVChargingAPIClient` implements
`ChargingStationPort` by calling GoingElectric's API directly from the device.
Concretely:

1. **`GoingElectricClient`** (in `EVChargingAPIClient`) is the sole component
   that knows GoingElectric's transport schema — same insulation principle
   ADR-0009 established for the proxy, just moved one layer down. `EVDomain`/
   `EVApplication` still only ever see `ChargingStation`/`ChargingDataObservation`
   values, never GoingElectric's wire format.
2. **API key configuration** via a git-ignored `Config/GoingElectric.xcconfig`,
   injected into the app target's build settings (never hardcoded in source, never
   committed). A checked-in `Config/GoingElectric.xcconfig.example` documents the
   required key so a fresh checkout fails to build with a clear error rather than
   silently shipping a placeholder.
3. **Local cache with a strict 24-hour TTL.** Every cached station record carries
   `fetchedAt: Date` and `expiresAt: Date` (`fetchedAt + 24h`, never longer,
   regardless of any cache-control hint GoingElectric's response might carry —
   24 hours is this app's own ceiling, not a negotiable ceiling).
4. **Age disclosure.** Any displayed station whose `fetchedAt` is more than one
   hour old shows its fetch time in the UI, not just a silent "may be outdated"
   implication — matching `CLAUDE.md`'s "If station data is uncertain or
   conflicting, surface uncertainty" extended to *staleness*, not just conflict.
5. **Visible source attribution and a clickable link** to the station's
   GoingElectric detail page on every station card/detail view that shows
   GoingElectric-sourced data — required by GoingElectric's terms, not optional
   UI polish.
6. **Unique per-source labeling when data is merged.** Stage 6 of the planning
   pipeline (`05-PLANNING-PIPELINE.md`) already deduplicates/merges observations
   from multiple sources into one `ChargingStation`; each contributing
   `ChargingDataObservation` keeps its own `source`/link, and the UI must show
   which fields came from which source when more than one source contributed —
   never present a merged record as if it were a single provider's own data.
7. **Cache deletion** on three distinct triggers, each with the guarantee it can
   actually meet — not one uniform "immediate" claim, because iOS/macOS cannot
   guarantee app execution at an arbitrary future instant while suspended or
   terminated, and because some triggers are external events the app can only
   learn about by actually running:
   - **TTL expiry** — purely time-based, checkable locally without any network
     call. **Logical invalidation is immediate and unconditional**: any read
     path can trivially compare `now` against the stored `expiresAt` on every
     access, so an expired entry is never returned as usable data regardless of
     whether its row still physically exists. **Physical row deletion is
     best-effort and opportunistic** (next launch, next access of that record,
     or next background-refresh opportunity) — not deferred to an occasional
     cleanup job with no bound at all, but not claimed to happen at the exact
     instant of `expiresAt` either, which no app can guarantee.
   - **Locally-initiated disablement** — the user turns off GoingElectric
     integration in-app (a future settings toggle), or logs out (no login
     exists in this app today, but if one is added later, this rule applies to
     it). Both are foregrounded user actions the app is actively executing
     when they happen, so **both logical invalidation and physical deletion
     are immediate and synchronous** with the triggering action.
   - **Externally-initiated key revocation/rotation** (GoingElectric revokes or
     rotates the key on their end, independent of anything the user does in
     the app) — this is **not** a foreground user action and cannot be treated
     as one: the app has no way to know it happened until it actually attempts
     a GoingElectric request and gets back a response GoingElectric has
     documented as meaning "this credential is invalid," which requires the
     app to be running, online, and mid-request at some point after the
     revocation — an arbitrary, unbounded delay is possible if the app stays
     backgrounded or offline. Until detected, cached entries continue to be
     governed by ordinary TTL rules (this is correct, not a gap — the cache
     isn't "wrong" to still treat pre-revocation data as fresh under its 24h
     TTL if the app genuinely doesn't know yet).

     **A bare `401`/`403` is not, by itself, evidence of revocation.** `403`
     in particular commonly means "authenticated but not authorized for this
     specific resource/action" — a narrower, request-level denial, not "the
     credential is globally invalid." Treating every `403` as revocation would
     risk a destructive full-cache wipe triggered by an unrelated
     request-specific denial. The exact response GoingElectric uses to signal
     genuine credential invalidity (status code, error body field, or
     documented error code) must be confirmed against their real API
     documentation at Slice 6/7 implementation time, not assumed here — this
     ADR intentionally does not assert it, the same posture it already takes
     on GoingElectric's wire format generally. Until that classification is
     confirmed and implemented, `401`/`403` responses are handled as ordinary
     per-request transport failures (a typed error for that one call), never
     as a cache-wide trigger.

     **Once classified**, a response matching the confirmed revocation
     signature — not any auth-adjacent status code — triggers, upon detection
     (necessarily while the app is executing), immediate and synchronous
     invalidation and deletion of **the entire GoingElectric cache, not just
     the one record involved in the request that surfaced it**: the key is
     shared across every GoingElectric request this app makes, so a
     *classified* revocation invalidates everything fetched with it, not one
     station — the same full-wipe action taken for locally-initiated
     disablement. There is no partial-revocation case to reason about, because
     there is only one key; there is, however, a real distinction between "the
     key is dead" and "this one request was denied," and only the former
     triggers the wipe.
8. **No CloudKit sync of raw GoingElectric data**, ever. `ChargingStationCacheRecord`/
   `RawProviderPayloadRecord` already live in `LocalStore` only per
   `04-PERSISTENCE-AND-SYNC.md`'s existing storage table — this ADR makes that an
   explicit, permanent constraint for this data specifically (not just today's
   default), not something a future schema change could casually promote to the
   synced store.
9. **Persisted routes store a minimal snapshot, never a durable full copy.** A
   `TripPlanRevision`/`ChargingStopPlan` that references a GoingElectric station
   stores the station's provider ID (`ChargingSiteID` / GoingElectric upstream
   ID) and the plan-relevant fields actually needed to render/resume the trip
   (coordinate, connector, the price/availability *at planning time*) — never a
   retained full raw record. Before navigation starts or a plan is re-edited, any
   referenced station whose cache entry has expired (or was never cached on this
   device) is refetched; a plan is never silently navigated against data known to
   be stale past the 24-hour ceiling.
10. Corridor queries — which GoingElectric only supports as radius/bbox, not as a
    single corridor request (already noted in ADR-0009) — are now decomposed into
    multiple radius/bbox calls **on-device**, once per planning request, since
    there is no longer a shared server-side cache to do this once for every
    concurrent user.

## Consequences

- Positive: no second deployable system, no hosting/TLS/monitoring burden — the
  `EVPlannerAPI` sibling repo's entire premise (a proxy for GoingElectric
  specifically) no longer applies to this project. **That repo's status is now an
  open question for the project owner** (delete, archive, or repurpose for a
  different provider/purpose) — not decided by this ADR, and not touched by this
  change (cross-repo work stays out of scope per this project's existing session
  discipline).
- Positive: this satisfies GoingElectric's current terms, which is not optional —
  ADR-0009's proxy approach would now be a terms violation, not just an
  architectural preference against.
- Positive: the "no work on later slices" discipline this project already
  follows is naturally preserved — `GoingElectricClient` itself is not
  implemented yet (it needs `ChargingStationPort`, `ChargingStation`, and geo
  primitives that don't exist until Slice 4/7); this ADR records the *decision*
  and updates the architecture/testing/persistence documentation so Slice 6/7
  build against the right design from the start, without writing throwaway code
  against types that don't exist.
- **Negative, stated plainly, not hidden: the GoingElectric API key is
  extractable from the compiled app binary** by anyone willing to do static
  analysis, exactly as ADR-0009's "Alternatives considered" section warned about
  Variant A. This is now an accepted, terms-driven tradeoff rather than a
  rejected one — GoingElectric's terms apparently anticipate and permit this
  (a per-app, not per-user, key model), but it means key rotation is the only
  mitigation if the key leaks or is abused, and there is no way to revoke access
  for a single misbehaving client without rotating for everyone.
- **Negative, stated plainly: GoingElectric's rate limit is now a single shared
  budget across every install of this app**, not something this app can shape,
  queue, or protect via a server-side cache the way the proxy could (ADR-0009's
  original Positive #3, now void). The 24-hour per-device TTL cache (requirement
  #3 above) is the only mitigation available at this layer — it bounds *repeat*
  calls for the *same* device/station pair, but does nothing for the aggregate
  call volume across a growing user base. If this becomes a real constraint,
  the mitigation is on GoingElectric's side (a higher-tier key) or a future
  product-level throttle, not a re-introduction of the proxy — reintroducing the
  proxy would violate the terms this ADR exists to satisfy.
- **Negative: corridor-query tiling now runs once per device per planning
  request** instead of once server-side, shared across all concurrent users
  (ADR-0009's original Positive #3). Direct consequence of removing the shared
  cache layer; accepted as unavoidable given the terms constraint, and partially
  offset by the 24h client-side TTL cache for repeated/overlapping queries on the
  same device.
- Negative: `06-API-CONTRACT.md`'s previous content (the proxy's own invented
  response contract) is now void; the direct contract with GoingElectric's real
  API must be confirmed against GoingElectric's own current API documentation at
  Slice 6/7 implementation time — this ADR and the updated `06-API-CONTRACT.md`
  intentionally do not assert GoingElectric's exact endpoint paths or response
  field names as fact, to avoid documenting an invented contract the way ADR-0009's
  proxy contract necessarily was (that one got to invent its own shape; this one
  must match a real upstream exactly).

## Alternatives considered

- **Keep the proxy, add on-device attribution/link/TTL logic on top of it.**
  Rejected: does not address the actual constraint. GoingElectric's terms
  reportedly govern direct-vs-proxied *access*, not just what the app displays —
  a proxy in front of the data is the thing that must go, regardless of what the
  app does with the data once it arrives.
- **Hybrid: proxy only for corridor-tiling/caching, direct calls for everything
  else.** Rejected as unnecessary complexity that still keeps a server-side
  component redistributing GoingElectric data, which is exactly what the current
  terms rule out — a partial proxy is still a proxy for this purpose.
- **Obfuscate/split the API key across multiple embedded fragments to raise the
  bar for extraction.** Rejected: security theater against a determined attacker
  (any obfuscation reversible at runtime is reversible via a debugger/binary
  dump), adds real complexity and a false sense of protection, and the terms
  apparently already anticipate a client-distributed key — there's no compliance
  reason to obfuscate it, only a marginal, easily-defeated deterrence which isn't
  worth the added code path.
