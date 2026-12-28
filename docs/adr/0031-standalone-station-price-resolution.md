# ADR-0031: Standalone Station Price Resolution

Status: Accepted

## Context

Map markers and station detail need to show a price only when the existing
pricing rules can resolve one. Previously, `EffectivePriceResolver` was reached
through the trip-planning pipeline, while station detail always displayed an
unavailable value.

This codebase has no price-observation pipeline: `PriceObservation` has no
producer, and `PlanTripUseCase` passes `observations: []` to price resolution.
Consequently, a station price can currently come only from a user-entered
`PersonalTariff`. The target mockup's widespread price labels are visual
references, not authority to fabricate missing values.

Country matching creates a second constraint. A visible map viewport can cross
country borders, while reverse-geocoding every station after every pan would add
unbounded network work and still race superseded viewport searches.

## Decision

`EVApplication/UseCases/ResolveStationPricesUseCase.swift` wraps the existing
`EffectivePriceResolver` and `PersonalTariffRepository`. It introduces no new
pricing rule and always resolves with `observations: []` until an observation
producer exists.

Price resolution uses two country tiers:

- `ChargingStationsModel` resolves every completed viewport result with
  `country: nil`. Only personal tariffs without a country scope can match.
  Resolution runs after each viewport search, and the same search-generation
  guard prevents a superseded search from publishing stale prices.
- `AppRootView.resolveStationDetailPrice(for:)` reverse-geocodes only the single
  selected station, then resolves it with the real country code. This permits a
  country-scoped personal tariff to apply in station detail. If reverse geocoding
  or resolution fails, detail falls back to any map-wide result and otherwise
  remains unavailable.

`StationDetailSheetView` receives an `EffectivePrice?` and formats its amount or
range. It does not infer which `PersonalTariff` matched, because duplicating
`EffectivePriceResolver`'s matching logic in SwiftUI would create a second
pricing implementation.

## Consequences

- Map and detail prices use the same effective-price policy as trip planning.
- Most stations deliberately show an unavailable price unless the user has
  configured a matching personal tariff; absence is a valid resolved outcome,
  not a loading placeholder.
- Map-wide work is bounded and does not require per-station reverse geocoding.
- Country-scoped tariffs may be absent on a map pill but appear after opening
  that station's detail, once its country is known.
- Adding a future price-observation producer requires explicit wiring; this ADR
  does not claim that public or provider prices are currently available.

## Alternatives considered

- **Copy prices from the target mockup or use provider defaults.** Rejected:
  neither is domain data, and fabricated prices would violate the app's honest
  unavailable-state policy.
- **Reverse-geocode every visible station.** Rejected: a pan can return many
  stations across several countries, making this too expensive and prone to
  stale asynchronous results.
- **Never apply country-scoped tariffs while browsing.** Rejected: one bounded
  reverse-geocode for the station the user selected provides materially better
  detail without imposing viewport-wide work.
- **Add matching logic directly to the map and detail views.** Rejected: pricing
  belongs in the application layer and must continue to use
  `EffectivePriceResolver` as its single rule implementation.
