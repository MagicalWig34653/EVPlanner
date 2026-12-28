# Acceptance Scenarios

## Cross-device planning
Given a trip saved on Mac, when synchronization completes, then the same revision appears on iPhone/iPad with vehicle, waypoints, charging rules, tariffs and explanations intact and can start navigation without re-entry.

## Offline local-first behavior
Given no network or iCloud availability, when a trip is edited or navigation progresses, then changes are saved locally and the primary flow remains usable.

## Active-trip conflict protection
Given navigation started from revision 3, when revision 4 is edited on another device, then the active trip is not silently replaced and the user can review or adopt the update safely.

## Resume after charging
Given an active charging stop, when the app is reopened, then destination, constraints, station, alternatives and progress remain available and one action replans from current location and SoC.

## Traffic replan
Given active navigation and a material traffic delay or closure, when reevaluation finds a better feasible plan, then it recalculates route, energy, chargers, costs and arrival SoC and explains the change.

## Country provider rules
Given different preferred/excluded providers in Germany and France, when a route crosses the border, then candidates are evaluated under the applicable country's rules and the explanation names the rule.

## Personal tariff
Given a personal provider tariff that overrides a public price, when cost optimization runs, then the personal tariff is used, visibly identified and included in total estimated cost.

## Amenity-aware charger search
Given the request for the next feasible charger with a restaurant within 500 metres, when candidates are ranked, then only feasible chargers are selected and amenity distance contributes to ranking and explanation.

## Add stop during navigation
Given active navigation, when a supermarket or toilet stop is added, then the destination and charging constraints are retained and the remaining trip is recalculated.

## Phantom charger protection
Given implausible or weak station evidence, then the station is excluded or marked uncertain and cannot be silently selected as the only stop.

## App termination
Given active navigation, when the app terminates and relaunches, then the trip restores to a safe resumable state.

## Platform-appropriate presentation
Given the same trip on iPhone, iPad and Mac, then all use identical domain facts with platform-appropriate controls and information density.

## AI safety
Given a natural-language planning request, when AI produces structured intent, then deterministic use cases validate every provider, tariff, amenity and route constraint before the trip changes.
