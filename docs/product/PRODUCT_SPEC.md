# Product Specification

## Product promise
Plan EV trips across iPhone, iPad and Mac with durable route continuity, validated chargers, transparent costs, country-specific charging preferences, traffic-aware replanning and useful stops along the way.

## Core jobs
1. Plan and save a trip on any supported device.
2. Synchronize the trip through the user's private iCloud data when available.
3. Start navigation on iPhone or iPad without re-entering the route.
4. Preserve and resume the active trip after charging, relaunch or interruption.
5. Replan for traffic, invalid chargers, changed SoC, prices or requested amenities.
6. Explain why a route and each charging stop were selected.

## Route library and continuity
- Routes are first-class `TripPlan` objects with drafts, planned, active, completed, favorite and archived states.
- A started route creates a separate immutable-revision-based `ActiveTrip`.
- Local-first persistence is mandatory; cloud sync must never block editing or navigation.
- Planned trips, revisions, vehicle profiles and preferences synchronize through a repository/sync boundary.
- Large caches, raw provider data and detailed location history remain local.
- Concurrent edits must not silently overwrite an active trip.
- Export/import remains available as a provider-neutral fallback.

## Vehicle profile
- Usable battery capacity, connectors and AC/DC limits.
- Consumption model by speed, temperature and elevation when available.
- Charging curve represented as configurable segments.
- Minimum arrival SoC, destination SoC and reserve.

## Route and traffic planning
- Origin, destination and optional waypoints.
- Alternative routes and energy estimates per segment.
- Traffic-aware initial routing and periodic reevaluation during navigation.
- Re-route only when a configurable material benefit or safety condition exists.
- Replanning must also recalculate energy, charging stops, arrival SoC and costs.
- Candidate charger search along the route corridor.
- Multi-stop optimization balancing travel time, charging time, reliability, detour, cost, provider rules and amenities.
- Deterministic explanation for every selected stop and replan.

## Charging providers by country
- Each trip may define preferred, allowed and excluded providers per country.
- Rules distinguish station operator, mobility service provider and roaming network.
- Border crossings activate the applicable country rules.
- A global default is used when no country override exists.
- Every applied rule must be visible in the plan explanation.

## Charging prices and personal tariffs
- Display energy price, session fee, time/blocking fee, currency, tax inclusion, source and freshness.
- Prices may be uncertain or unavailable and must never be presented as guaranteed.
- Users can override provider prices with personal tariffs, subscriptions or fleet rates.
- Tariffs may be country-specific, time-bounded and include fixed/session components.
- Route optimization modes: fastest, cheapest, balanced and fewest stops.
- Cost calculation stores assumptions and an estimated range when inputs are incomplete.

## Stops, amenities and POIs
- Add food, supermarket, toilet, café, hotel, playground and other waypoints before or during a trip.
- Search for the next feasible charger near a requested category, brand or named place.
- Support configurable walking radius and required versus preferred amenities.
- Adding a stop during navigation preserves destination and all existing route constraints.
- POI information is validated separately from charger information and includes freshness/provenance where available.
- Optional service profiles can bundle common amenity preferences.

## Charger quality
- Multiple-source station identity and deduplication.
- Geospatial sanity checks, compatible connectors, access restrictions and opening hours.
- Provider/operator/roaming distinction, data timestamp and confidence score.
- User report and exclusion support.
- Never present live availability as guaranteed.

## Platform roles
- iPhone: planning, active navigation, quick replan and trip continuation.
- iPad: planning workspace plus optional navigation.
- Mac: native planning workstation with sidebar, map, itinerary, inspector, menus, keyboard and multiwindow support.
- CarPlay: deferred thin presentation adapter after entitlement approval.

## Future intelligence
- Apple Foundation Models may parse natural-language trip requests, call deterministic app tools and explain plans.
- AI must not invent route facts, prices, availability or energy feasibility.
- All AI output that changes a trip is converted into typed commands and validated by domain use cases.
- MCP is a future interoperability boundary for external assistants, fleet systems or controlled data tools; it is not required for the core app.

## Explicit non-goals for first release
- Proprietary global base map.
- Guaranteed charger availability or guaranteed price.
- Automatic payment across all networks.
- AI-controlled navigation without deterministic validation.
- Social feed.
