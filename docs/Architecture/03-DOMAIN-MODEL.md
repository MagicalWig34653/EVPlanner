# Domain Model

Status: Accepted · Module: `EVDomain` (types), `EVApplication` (state ownership) ·
See `01-MODULES.md` for module boundaries and ADR-0004 for why domain types are
plain value types rather than SwiftData records.

## Completeness checklist

Every domain concept named in `ENGINEERING_BRIEF.md` is placed below. This table is
the verification artifact referenced in the plan's §10 — if a row is unchecked, the
model is incomplete.

| Concept | Modeled as | Section |
|---|---|---|
| VehicleProfile | struct | Vehicle & Energy |
| EnergyModel | struct | Vehicle & Energy |
| ChargingCurve | struct | Vehicle & Energy |
| ConnectorCapability | struct | Vehicle & Energy |
| Waypoint | struct | Route & Traffic |
| RouteRequest | struct | Route & Traffic |
| RouteCandidate | struct | Route & Traffic |
| RouteSegment | struct | Route & Traffic |
| RouteSkeleton | struct | Route & Traffic |
| RouteCorridor | struct | Route & Traffic |
| EnergyEstimate | struct | Route & Traffic |
| ChargingStation | struct | Charging Station Data |
| ChargingSiteIdentity | struct | Charging Station Data |
| ChargingDataObservation | struct | Charging Station Data |
| ChargingStopCandidate | struct | Planning Output |
| ChargingStopPlan | struct | Planning Output |
| TripPlan | struct | Trip Aggregates |
| ActiveTrip | struct | Trip Aggregates |
| TripCheckpoint | struct | Trip Aggregates |
| NavigationProgress | struct | Trip Aggregates |
| PlannerConstraint | struct | Trip Aggregates |
| ProviderPreference | struct | Provider Policy |
| ExclusionRule | struct | Provider Policy |
| ExclusionScope | enum | Provider Policy |
| DataConfidence | enum | Charging Station Data |
| OrganizationIdentity | struct | Charging Station Data |
| OrganizationRole | enum | Charging Station Data |
| AccessRestriction | enum | Charging Station Data |
| OpeningHours | struct | Charging Station Data |
| Freshness | enum | Charging Station Data |
| PlanExplanation | struct | Planning Output |
| TripPlanRevision | struct | Trip Aggregates |
| SyncMetadata | struct | Trip Aggregates |
| CountryChargingPolicy | struct | Provider Policy |
| PriceObservation | struct | Pricing |
| PersonalTariff | struct | Pricing |
| EffectivePrice | struct | Pricing |
| AmenityRequirement | struct | Amenities |
| AmenityObservation | struct | Amenities |
| TrafficReplanDecision | struct | Route & Traffic |

## Vehicle & Energy

```swift
struct VehicleProfile: Sendable, Codable, Identifiable {
    let id: VehicleProfileID
    var name: String
    var usableBatteryCapacity: Energy
    var connectors: [ConnectorCapability]
    var acChargeLimit: Power
    var dcChargeLimit: Power
    var chargingCurve: ChargingCurve
    var energyModel: EnergyModel
    var defaultReserve: StateOfCharge          // never-go-below-this margin
}

struct ConnectorCapability: Sendable, Codable {
    let connectorType: ConnectorType            // .ccs, .type2, .chademo, .nacs...
    let maxPower: Power
}

struct ChargingCurve: Sendable, Codable {
    // Ordered, non-overlapping SoC segments, each with a max charge power.
    // Deliberately data, not a formula, so real-world taper curves (which are not
    // smooth functions) are representable and testable via fixtures.
    struct Segment: Sendable, Codable {
        let socRange: ClosedRange<StateOfCharge>
        let maxPower: Power
    }
    let segments: [Segment]
}

struct EnergyModel: Sendable, Codable {
    // Speed-dependent consumption curve (Wh/km at reference speeds), plus
    // modifiers. Kept as data points + interpolation, not a single formula,
    // because manufacturer consumption curves are non-linear.
    let consumptionBySpeed: [SpeedConsumptionPoint]
    let temperatureModifier: TemperatureModifierCurve
    let auxiliaryLoad: Power                     // climate, electronics baseline
}
```

## Route & Traffic

```swift
struct Waypoint: Sendable, Codable, Hashable, Identifiable {
    let id: WaypointID
    var coordinate: Coordinate
    var name: String?
}

struct RouteRequest: Sendable, Codable, Hashable {
    let origin: Waypoint
    let destination: Waypoint
    let waypoints: [Waypoint]                    // ordered, between origin/destination
    let departureDate: Date
    let vehicleProfileID: VehicleProfileID
}

struct RouteCandidate: Sendable, Codable, Hashable, Identifiable {
    let id: RouteCandidateID
    let polyline: Polyline
    let segments: [RouteSegment]
    let expectedTravelTime: Duration
    let trafficAware: Bool
}

struct RouteSegment: Sendable, Codable, Hashable {
    let polyline: Polyline
    let distance: Distance
    let expectedSpeed: Speed
    let elevationDelta: Distance?                // nil until an elevation source exists — see Open Decision #1
    let ambientTemperature: Temperature?         // nil until a weather/temperature source exists
    let energyEstimate: EnergyEstimate?           // filled by SegmentEnergyEstimator
}

struct RouteSkeleton: Sendable, Codable, Hashable {
    struct Step: Sendable, Codable, Hashable {
        let polyline: Polyline
        let distance: Distance
    }
    let polyline: Polyline
    let totalDistance: Distance
    let expectedTravelTime: Duration
    let steps: [Step]
}

struct EnergyEstimate: Sendable, Codable {
    let consumed: Energy
    let recuperated: Energy                       // negative-grade recovery
    let confidenceNote: String?                    // e.g. "no elevation data"
}

struct TrafficReplanDecision: Sendable, Codable {
    let triggeredAt: Date
    let reason: TrafficReplanReason                // .etaDelay, .closure, .stopInvalidated
    let isMaterial: Bool
    let explanation: PlanExplanation
}
```

## Charging Station Data

```swift
struct ChargingStation: Sendable, Codable, Hashable, Identifiable {
    let id: ChargingSiteID
    let coordinate: Coordinate
    let operatorIdentity: OrganizationIdentity     // charge point operator (CPO)
    let mobilityProviders: [OrganizationIdentity]  // MSPs reachable via roaming
    let connectors: [ConnectorCapability]
    let accessRestriction: AccessRestriction?
    let openingHours: OpeningHours?
    let observations: [ChargingDataObservation]    // multi-source evidence
    let identity: ChargingSiteIdentity
}

struct ChargingSiteIdentity: Sendable, Codable, Hashable {
    let confidence: DataConfidence
    let mergedFrom: [ChargingDataObservation.SourceID]  // provenance of the merge
}

struct ChargingDataObservation: Sendable, Codable, Hashable {
    struct SourceID: Sendable, Codable, Hashable { let raw: String }
    let source: SourceID                            // e.g. "goingelectric"
    let upstreamStationID: String
    let fetchedAt: Date
    let freshness: Freshness                        // .fresh, .stale
    let detailURL: URL?                             // provider detail-page attribution
}

enum DataConfidence: Sendable, Codable, Hashable {
    case verified          // multi-source agreement, geometry sane
    case singleSource
    case uncertain          // conflicting evidence or weak geometry — see Planning
                            // Pipeline step 6; never the sole selected stop
}

struct OrganizationIdentity: Sendable, Codable, Hashable, Identifiable {
    let id: String
    let displayName: String
    let role: OrganizationRole
}

enum OrganizationRole: Sendable, Codable, Hashable {
    case chargePointOperator
    case mobilityProvider
    case roamingNetwork
}

enum AccessRestriction: Sendable, Codable, Hashable {
    case publicAccess
    case customersOnly(note: String?)
    case restricted(note: String?)
    case unknown
}

struct OpeningHours: Sendable, Codable, Hashable {
    struct DayInterval: Sendable, Codable, Hashable {
        let weekday: Int               // Calendar weekday: 1 Sunday ... 7 Saturday
        let opensAtMinute: Int          // minutes since local midnight
        let closesAtMinute: Int
    }
    enum Availability: Sendable, Codable, Hashable {
        case alwaysOpen
        case weekly([DayInterval])
        case unknown
    }
    let availability: Availability
    let rawDescription: String?
}

enum Freshness: Sendable, Codable, Hashable {
    case fresh
    case stale
    // Fresh only while now < expiresAt; equality is stale.
}
```

GoingElectric produces stations as single-source records: exactly one
observation, `identity.confidence == .singleSource`, and one source ID in
`identity.mergedFrom`. `ChargingSiteIdentityResolver` now performs same-source and
proximity-based reconciliation before planning constraints are applied.
GoingElectric has no access field, so its mapper uses `.unknown` rather than
inferring public access.

## Planning Output

```swift
struct ChargingStopCandidate: Sendable, Codable {
    let station: ChargingStation
    let arrivalSoC: StateOfCharge
    let feasible: Bool
    let detour: Distance
}

struct ChargingStopPlan: Sendable, Codable, Identifiable {
    let id: ChargingStopID
    let station: ChargingStation
    let arrivalSoC: StateOfCharge
    let departureSoC: StateOfCharge
    let estimatedDuration: Duration
    let effectivePrice: EffectivePrice
    let reasonSelected: PlanExplanation.Fact
    let alternatives: [ChargingStopCandidate]
}

struct PlanExplanation: Sendable, Codable {
    struct Fact: Sendable, Codable {
        let stage: PipelineStage       // which of the 12 planning stages produced this
        let statement: String          // human-readable, localizable key + args
        let appliedRule: String?       // e.g. "CountryChargingPolicy(DE).preferred"
    }
    let facts: [Fact]
}
```

## Provider Policy

```swift
struct CountryChargingPolicy: Sendable, Codable, Identifiable {
    let id: CountryChargingPolicyID
    let country: ISOCountryCode
    let preferred: [ProviderPreference]
    let allowed: [OrganizationIdentity]
    let excluded: [ExclusionRule]
    let roamingConstraint: RoamingConstraint?
    let rankingWeight: Double
    let fallbackBehavior: FallbackBehavior         // used when no country match exists
}

struct ProviderPreference: Sendable, Codable {
    let organization: OrganizationIdentity
    let role: OrganizationRole                     // .operator, .mobilityProvider, .roamingNetwork
    let weight: Double
}

struct ExclusionRule: Sendable, Codable {
    let organization: OrganizationIdentity
    let scope: ExclusionScope                       // .global or .country(ISOCountryCode)
    let reason: String
}
```

## Pricing

```swift
struct PriceObservation: Sendable, Codable {
    let source: ChargingDataObservation.SourceID
    let currency: CurrencyCode
    let energyRate: Money?                          // per kWh
    let sessionFee: Money?
    let blockingFee: BlockingFeeSchedule?
    let taxStatus: TaxStatus
    let validFrom: Date
    let fetchedAt: Date
}

struct PersonalTariff: Sendable, Codable, Identifiable {
    let id: PersonalTariffID
    let organization: OrganizationIdentity
    let countryScope: ISOCountryCode?
    let components: TariffComponents
    let validity: DateInterval?
    let priority: Int                                // resolution order among tariffs
}

struct EffectivePrice: Sendable, Codable {
    let amount: Money?                               // nil when unresolvable
    let range: ClosedRange<Money>?                    // populated when inputs incomplete
    let source: EffectivePriceSource                  // .personalTariff or .providerObservation
    let confidence: DataConfidence
    let explanation: PlanExplanation.Fact
}
```

## Amenities

```swift
struct AmenityRequirement: Sendable, Codable {
    let category: AmenityCategory                    // or .named(brand/place)
    let necessity: Necessity                          // .required, .preferred
    let maxWalkingDistance: Distance
    let requireOpenAtArrival: Bool
    let rankingWeight: Double
}

struct AmenityObservation: Sendable, Codable {
    let category: AmenityCategory
    let coordinate: Coordinate
    let distanceFromStation: Distance
    let openingHours: OpeningHours?
    let source: ChargingDataObservation.SourceID
}
```

## Trip Aggregates and state machines

The four aggregates and their persistence boundary are specified in full in
`04-PERSISTENCE-AND-SYNC.md` (which is synchronized vs. local, migration strategy).
This section defines their state machines.

### TripPlan.status

```
draft ──(complete required fields)──► planned
planned ──(start navigation)──► active
active ──(arrive)──► completed
{draft, planned} ──(user archives)──► archived
completed ──(user archives)──► archived
```
`isFavorite` is an orthogonal `Bool`, not a status (deliberate deviation from
`PRODUCT_SPEC.md` — see Open Decision #9 in the plan and `08-IMPLEMENTATION-SLICES.md`).
Starting navigation from `planned` creates a new `ActiveTrip` bound to
`plan.headRevisionID`. `StartNavigationUseCase` persists `TripPlan.status = .active`
and the new `ActiveTrip`+initial `TripCheckpoint` as **separate** persistence
operations (`tripPlans.savePlan` then `transitions.recordTransition`), not one
transaction (Codex stop-hook review, Slice 10, round 2 — an earlier version of
this line overclaimed that they were). If a failure happens between the two, the
plan is left `.active` with no `ActiveTrip` yet; per ADR-0006 and Slice 3's
established pattern, a plan's status is independently recoverable and
re-derivable from whether an `ActiveTrip` actually exists for it, so this gap is
detectable and not silently corrupting. The trip/checkpoint pair itself is the
one durability guarantee this document states explicitly — see "ActiveTrip.state"
below for exactly what `ActiveTripTransitionRecording` does and doesn't guarantee
for that pair.

### ActiveTrip.state

```
preparing ──► driving(legIndex: 0)
driving(i) ──(reach stop i)──► approachingCharger(stopID)
approachingCharger ──(arrive)──► charging(stopID)
charging ──(depart)──► driving(i+1)                  // or arrived, if last leg
driving(last) ──► arrived
{driving, approachingCharger, charging} ──(user pause)──► paused
paused ──(resume)──► driving(i) | approachingCharger | charging  // same as before pause
{any} ──(user abandons)──► abandoned
```
Every transition writes a `TripCheckpoint` through `ActiveTripTransitionRecording`
(`04-PERSISTENCE-AND-SYNC.md`), which saves the `ActiveTrip` first and the
`TripCheckpoint` second as two explicitly-ordered separate writes, not one
cross-store atomic transaction — `ActiveTrip` and `TripCheckpoint` live in
different SwiftData stores (`LocalStore`/`SyncedStore`), and no API commits two
different store configurations as one indivisible write. A failure between the
two leaves the transitioned `ActiveTrip` durable (satisfying the same-device
resume guarantee below) with its `TripCheckpoint` at most one transition behind,
never corrupted, and never silently swallowed. This is what makes "Resume after
charging" and "App termination" in `docs/product/ACCEPTANCE_SCENARIOS.md` hold:
the last successful trip-state transition is always durable before the next one
is attempted.

`pendingRevisionID` is not a state — it is a field that can be set while in any
`ActiveTrip.state` when a remote edit to the same plan arrives. It is cleared only
by `AdoptRemoteRevisionUseCase`, which is a deliberate user action. This is the
mechanism behind "Active-trip conflict protection" in `ACCEPTANCE_SCENARIOS.md`.

### Forbidden transitions (tested explicitly, per `07-TESTING-STRATEGY.md`)

- `abandoned` → anything (terminal).
- `arrived` → anything (terminal; a new trip must be planned).
- `driving(i)` → `charging` without passing through `approachingCharger` (skipping
  the approach state would break "expected arrival SoC" UI, which reads from
  `approachingCharger`).
- Starting navigation from a `TripPlan` whose `headRevisionID` is `nil` (nothing
  planned yet).

## Cross-references

- Planning pipeline that produces `RouteCandidate`/`ChargingStopPlan`/
  `PlanExplanation`: `05-PLANNING-PIPELINE.md`.
- Which fields sync vs. stay local, and how `TripPlanRevision` is stored:
  `04-PERSISTENCE-AND-SYNC.md`.
- Acceptance-scenario-to-slice mapping: `08-IMPLEMENTATION-SLICES.md`.
