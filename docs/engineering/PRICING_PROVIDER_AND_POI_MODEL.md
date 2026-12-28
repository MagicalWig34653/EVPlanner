# Provider, Pricing and POI Model

## Provider rules
Model `CountryChargingPolicy` with ISO country code, preferred/allowed/excluded identities, roaming constraints, ranking weights and fallback behavior. Keep operator, charge-point operator, mobility provider and roaming network distinct.

## Tariffs
Model public observations separately from user overrides:
- `PriceObservation`: source, currency, energy rate, session fee, time/blocking fees, tax status, validity and freshness.
- `PersonalTariff`: provider identity, country scope, components, validity window and priority.
- `EffectivePrice`: resolved result plus explanation and confidence.

Never mutate provider data to store a personal tariff. Resolution is a deterministic application/domain service.

## POIs and amenities
Model `AmenityRequirement` as category or named brand/place, required/preferred, maximum walking distance, opening-hours requirement and ranking weight. Charger feasibility is evaluated before amenity desirability.

## Optimizer objective
The architect must define normalized terms for driving time, charging time, monetary cost, detour, reliability risk, provider preference and amenity fit. Avoid hidden magic constants; version and test weighting profiles.
