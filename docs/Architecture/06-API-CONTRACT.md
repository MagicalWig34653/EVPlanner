# GoingElectric API Contract (App-Side View)

Status: Accepted and implemented for Slice 4, extended in Slice 7 (bbox/pagination) ·
Module: `EVChargingAPIClient` · Related: ADR-0019, ADR-0021, ADR-0024.

`GoingElectricClient` is the only component that knows the provider wire format.
It calls GoingElectric directly from the device and returns normalized
`EVDomain.ChargingStation` values through `ChargingStationPort`.

## Confirmed request contract

- Base endpoint: `https://api.goingelectric.de/chargepoints/`.
- Authentication: API key in the `key` query parameter, not a header.
- Implemented radius search: `lat`, `lng`, and `radius`; radius is an integer
  number of kilometers (the client rounds the requested distance upward).
- Implemented bounding-box search: `sw_lat`, `sw_lng`, `ne_lat`, and `ne_lng`
  are sent for each ordered corridor tile.
- Connector filter: `plugs`, comma-separated. Slice 4 maps `.type2` to `Typ2`
  and `.chademo` to `CHAdeMO`. GoingElectric's confirmed vocabulary does not
  represent CCS or NACS, so a request containing only those types omits `plugs`
  instead of sending an incorrect filter.
- Pagination supports at most 500 results per request via `startkey`. Corridor
  queries fetch sequential pages and stop after a short page or 10 pages per
  tile. GoingElectric does not document the continuation value's semantics in
  the available contract, so the client defensibly sends the running number of
  raw results already fetched for that tile as a zero-based offset.

No documented rate limits were found; the client still maps HTTP 429 to
`.rateLimited`.

## Confirmed response mapping

The response's `chargelocations` entries consume these provider fields:

| GoingElectric field | Normalized use |
|---|---|
| `ge_id` | Opaque upstream string in `ChargingDataObservation.upstreamStationID`; a fresh local UUID-backed `ChargingSiteID` is generated because `ge_id` is not a UUID |
| `name` | Decoded provider field; the current domain station has no name field |
| `coordinates.lat`, `coordinates.lng` | `ChargingStation.coordinate`; invalid coordinates are skipped |
| `operator` | Display name and slugified `OrganizationIdentity.id`, role `.chargePointOperator` |
| `network` | Decoded but not mapped; the confirmed schema exposes no roaming/MSP identity shape |
| `url` | `ChargingDataObservation.detailURL`; protocol-relative `//…` becomes absolute `https://…` |
| `chargepoints[].type`, `.power`, `.count` | Type/power normalize into connector capabilities; `count` is decoded but the current domain connector shape has no count field |
| `openinghours."24/7"` | `OpeningHours.Availability.alwaysOpen` when true |
| `openinghours.days` | Retained only as raw text; not parsed as a weekly schedule because its exact structure is not confirmed |
| `barrierfree` | Decoded but not mapped because the current domain has no accessibility field |
| `verified` | Decoded user-verification flag; never treated as a timestamp |

GoingElectric exposes no freshness timestamp. `ChargingDataObservation.fetchedAt`
is therefore always this app's client-side fetch instant from `ClockProviding`.
Each mapped station is single-source: one observation,
`identity.confidence == .singleSource`, and one source in `mergedFrom`.

Two provider limitations are explicit, not mapper defects:

- No access-restriction field exists, so GoingElectric-sourced stations always use
  `.unknown`.
- No documented standalone station-by-ID endpoint exists. `station(id:)` throws
  `.providerFailure` explaining that callers must radius-search and filter by
  upstream ID; it does not guess an endpoint pattern.

## API-key configuration and runtime injection

The local credential file is git-ignored `Config/Secrets.xcconfig`; the checked-in
`Config/Secrets.template.xcconfig` documents `GOINGELECTRIC_API_KEY`. The app target
correctly references the local file as its base configuration and the variable
resolves as an Xcode build setting. `GoingElectricClient` receives the value only
through `SecretProviding`; it never reads `Bundle` or logs a query URL.

ADR-0024 resolves the runtime gap recorded in Slice 4. The app target now uses the
checked-in `EVPlanner/Info.plist` with `GENERATE_INFOPLIST_FILE = NO`; it preserves
the platform key sets captured from real generated Debug build products and adds
`GoingElectricAPIKey = $(GOINGELECTRIC_API_KEY)`. A synchronized-folder membership
exception prevents Xcode from also copying that Info.plist as a resource.

A key shipped in an app bundle is extractable by static analysis. This xcconfig
design is a configuration mechanism, not access control (ADR-0021).

## Cache and freshness

`GoingElectricCache` applies a fixed 24-hour TTL: `expiresAt = fetchedAt + 24h`.
`ChargingStationCacheRecord` lives only in `LocalStore`. Reads return an entry only
while `now < expiresAt`; equality is expired. Physical cleanup is opportunistic,
while logical invalidation is immediate. Full deletion exists for future local
disablement and for a future provider-confirmed credential-revocation path.

GoingElectric publishes no documented credential-revocation response signature.
Following ADR-0019's safe default, every 401/403 is classified as ordinary
per-request `.credentialRejected`, never `.credentialRevoked`, and does not wipe
the cache. `GoingElectricErrorClassifier` contains one clearly marked extension
point for a signature if GoingElectric later documents one.

`ChargingDataObservation.detailURL` carries the provider's own station URL. Slice
6 now presents visible source attribution and available detail links on station
rows and details. It also discloses the fetch time when station data is strictly
more than one hour old; exactly one hour remains recent.

## Failure behavior and limitations

Missing/blank credentials, transport failures, non-HTTP responses, rate limiting,
provider failures, credential rejection, and malformed JSON are typed
`ChargingStationError` failures. Arbitrary transport descriptions are not reflected
because they may contain the query URL and API key.

The radius path remains one unpaginated request; pagination is implemented for
corridor tiles. No single-station lookup exists. Live MapKit/GoingElectric smoke
tests are deferred; CI tests use fakes and representative payloads.
