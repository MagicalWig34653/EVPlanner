# Slice 3 — Persistence Implementation Plan

> Executed inline in the current session (not handed to a fresh subagent) — full architectural context from `docs/Architecture/`, ADR-0004/0005/0006/0007, and `docs/PROGRESS.md` is already loaded. This plan is the CLAUDE.md workflow's step-1 "Implementierungsplan," kept at task/interface granularity rather than the fresh-subagent-handoff granularity `superpowers:writing-plans` normally requires, since no handoff is happening.

**Goal:** Implement SwiftData-backed persistence for the four core aggregates named in `docs/Architecture/01-MODULES.md` (`TripPlan`+`TripPlanRevision`, `ActiveTrip`, `TripCheckpoint`) plus `VehicleProfile`, with a CloudKit-compatible two-store schema, bidirectional mappers, and repository ports + implementations — closing Slice 3 of `08-IMPLEMENTATION-SLICES.md`.

**Architecture:** One `ModelContainer` with two `ModelConfiguration`s (`SyncedStore`, `LocalStore`) per `04-PERSISTENCE-AND-SYNC.md`. `EVApplication` gains repository port protocols (CRUD only — "observation" via `AsyncSequence` is explicitly deferred to Slice 10's `ActiveTripSession`, which is the first thing that actually needs live observation; noted as a scoped deferral, not a gap). `EVPersistence` gains `@Model` record types, a single `@ModelActor` (`PersistenceStore`) implementing all four repository protocols against the shared container, and mappers. Foreign keys between records are plain `UUID` columns, not SwiftData `@Relationship`s — sidesteps the relationship-optionality/delete-rule CloudKit constraints entirely, since none of these aggregates need relational traversal (every read/write is by an aggregate's own id or a direct foreign key equality, per the query needs actually named in the architecture docs).

**Tech Stack:** SwiftData, Swift 6 strict concurrency (`@ModelActor`), Swift Testing (`import Testing`, `@Suite`/`@Test`/`#expect` — matches existing `EVDomainTests`/`EVCoreTests` style).

## Global Constraints

- No `@Attribute(.unique)` anywhere (ADR-0005).
- Every non-relationship attribute has a default value; no SwiftData `@Relationship` is used at all in this slice (sidesteps the "every relationship optional" rule structurally).
- Identity is always a device-generated `UUID` (ADR-0005) — every record's `id` is `UUID = UUID()`.
- `EVPersistence` is the only module that imports `SwiftData` (`02-DEPENDENCY-RULES.md`); `EVApplication` defines protocols only, no SwiftData import.
- `swift test -Xswiftc -warnings-as-errors` and `./scripts/verify.sh` (both destinations) must stay clean, per every prior slice.
- No invented future-slice types: `TripCheckpoint` is scoped to a state-machine snapshot only (no `NavigationProgress`/coordinate data — those need geo primitives out of scope until Slice 4), matching the precedent set in Slice 1/2's own scope notes.

---

## Task 1: `TripCheckpointID` + `TripCheckpoint` domain type

**Files:**
- Create: `Packages/EVPlannerKit/Sources/EVCore/Identifiers/TripCheckpointID.swift` — same thin `RawRepresentable<UUID>` wrapper pattern as `VehicleProfileID.swift`/`ChargingStopID.swift`.
- Create: `Packages/EVPlannerKit/Sources/EVDomain/TripCheckpoint.swift`
- Test: `Packages/EVPlannerKit/Tests/EVDomainTests/TripCheckpointTests.swift`

**Shape** (`03-DOMAIN-MODEL.md` names `TripCheckpoint` under Trip Aggregates but gives no field list — this is the first slice to define it, scoped per `04-PERSISTENCE-AND-SYNC.md`'s "reduced, coarse-grained... written at every state transition" description, using only types that already exist):

```swift
public struct TripCheckpoint: Sendable, Codable, Identifiable, Equatable {
    public let id: TripCheckpointID
    public let tripPlanID: TripPlanID
    public let activeTripID: ActiveTripID
    public let revisionID: TripPlanRevisionID
    public let state: ActiveTrip.State
    public let recordedAt: Date

    public init(
        id: TripCheckpointID = TripCheckpointID(),
        tripPlanID: TripPlanID,
        activeTripID: ActiveTripID,
        revisionID: TripPlanRevisionID,
        state: ActiveTrip.State,
        recordedAt: Date
    ) {
        self.id = id
        self.tripPlanID = tripPlanID
        self.activeTripID = activeTripID
        self.revisionID = revisionID
        self.state = state
        self.recordedAt = recordedAt
    }
}
```

No independent validation invariant: a `TripCheckpoint` is always constructed from an already-valid `ActiveTrip`'s state by application code, and `ActiveTrip` itself owns the bounds-checking (Slice 2). Test: `Codable` round-trip equality (encode/decode preserves every field, including a `.charging(stopID:legIndex:)` case to exercise the associated-value enum path) and default-`id`-is-unique-across-two-inits, mirroring `VehicleProfileIDTests.swift`'s style.

- [ ] Write `TripCheckpointTests.swift` (round-trip + id-uniqueness), confirm it fails to compile (type doesn't exist yet).
- [ ] Add `TripCheckpointID.swift`, `TripCheckpoint.swift`.
- [ ] `swift test --package-path Packages/EVPlannerKit -Xswiftc -warnings-as-errors` — confirm new tests pass, all prior tests still pass.
- [ ] Commit is deferred to the end of the slice (single commit per `CLAUDE.md` step 8 / step 10 of the user's workflow — see "Commit" section below), not per-task, since this is one coherent slice, not several independently shippable increments.

## Task 2: Repository ports in `EVApplication`

**Files:**
- Create: `Packages/EVPlannerKit/Sources/EVApplication/Ports/RepositoryError.swift`
- Create: `Packages/EVPlannerKit/Sources/EVApplication/Ports/VehicleProfileRepository.swift`
- Create: `Packages/EVPlannerKit/Sources/EVApplication/Ports/TripPlanRepository.swift`
- Create: `Packages/EVPlannerKit/Sources/EVApplication/Ports/ActiveTripRepository.swift`
- Create: `Packages/EVPlannerKit/Sources/EVApplication/Ports/TripCheckpointRepository.swift`
- Modify: `Packages/EVPlannerKit/Sources/EVApplication/EVApplication.swift` — delete the Slice-0 placeholder enum body comment (module now has real content; keep the file only if something still needs to live at the module root — otherwise delete it, matching how Slice 1/2 deleted `EVCore.swift`/`EVDomain.swift` placeholders once real content existed).

**Interfaces (produced — later tasks and `EVPersistence` conform to these exactly):**

```swift
public enum RepositoryError: Error, Sendable, Equatable {
    case notFound
    case invalidRecord(String)
}

public protocol VehicleProfileRepository: Sendable {
    func save(_ profile: VehicleProfile) async throws
    func fetch(id: VehicleProfileID) async throws -> VehicleProfile?
    func fetchAll() async throws -> [VehicleProfile]
    func delete(id: VehicleProfileID) async throws
}

public protocol TripPlanRepository: Sendable {
    func savePlan(_ plan: TripPlan) async throws
    func fetchPlan(id: TripPlanID) async throws -> TripPlan?
    func fetchAllPlans() async throws -> [TripPlan]
    func deletePlan(id: TripPlanID) async throws
    func appendRevision(_ revision: TripPlanRevision) async throws
    func fetchRevision(id: TripPlanRevisionID) async throws -> TripPlanRevision?
    func fetchRevisions(forPlan planID: TripPlanID) async throws -> [TripPlanRevision]
}

public protocol ActiveTripRepository: Sendable {
    func save(_ trip: ActiveTrip) async throws
    func fetch(id: ActiveTripID) async throws -> ActiveTrip?
    func fetchActiveTrip(forPlan planID: TripPlanID) async throws -> ActiveTrip?
    func delete(id: ActiveTripID) async throws
}

public protocol TripCheckpointRepository: Sendable {
    func save(_ checkpoint: TripCheckpoint) async throws
    func fetchLatest(forPlan planID: TripPlanID) async throws -> TripCheckpoint?
    func fetchAll(forPlan planID: TripPlanID) async throws -> [TripCheckpoint]
}
```

`appendRevision` (not `saveRevision`/`updateRevision`) names the append-only invariant (ADR-0006) at the port level, not just in the implementation's behavior — a future caller reading the protocol sees the constraint.

- [ ] Add the four protocol files + `RepositoryError`. No tests here (protocols carry no logic); `EVPersistence`'s conformance is what gets tested in Task 4.
- [ ] `swift build --package-path Packages/EVPlannerKit` succeeds (nothing conforms yet — just confirms the protocols themselves compile and `check-imports.sh` still passes, i.e. no forbidden import crept in).

## Task 3: SwiftData record types + payload versioning in `EVPersistence`

**Files:**
- Create: `Packages/EVPlannerKit/Sources/EVPersistence/PersistenceError.swift`
- Create: `Packages/EVPlannerKit/Sources/EVPersistence/Records/VehicleProfileRecord.swift`
- Create: `Packages/EVPlannerKit/Sources/EVPersistence/Records/TripPlanRecord.swift`
- Create: `Packages/EVPlannerKit/Sources/EVPersistence/Records/TripPlanRevisionRecord.swift`
- Create: `Packages/EVPlannerKit/Sources/EVPersistence/Records/ActiveTripRecord.swift`
- Create: `Packages/EVPlannerKit/Sources/EVPersistence/Records/TripCheckpointRecord.swift`
- Create: `Packages/EVPlannerKit/Sources/EVPersistence/Payloads/TripPlanRevisionPayload.swift`
- Create: `Packages/EVPlannerKit/Sources/EVPersistence/PersistenceContainerFactory.swift`
- Modify: `Packages/EVPlannerKit/Sources/EVPersistence/EVPersistence.swift` — remove Slice-0 placeholder comment/body once real content exists (same pattern as Task 2).

**Design decision — which records get a `payload: Data` blob vs. plain attributes:**

| Record | Shape |
|---|---|
| `TripPlanRecord` | Fully flat — `TripPlan.Status` has no associated values, so it maps to a `String` raw value column directly. No payload needed. |
| `TripPlanRevisionRecord` | Exactly ADR-0007's own code sample: `id`, `planID`, `revisionNumber`, `parentRevisionID`, `createdAt`, `reasonRaw`, `schemaVersion` as columns; `vehicleProfileID`+`constraint` (the only content beyond those columns that exists *today* — route/stops/cost/explanation are still Slice 4+) go into a versioned `TripPlanRevisionPayloadV1: Sendable, Codable` in `payload: Data` (`.externalStorage`). |
| `VehicleProfileRecord`, `ActiveTripRecord`, `TripCheckpointRecord` | `ActiveTrip.State`/`PausableState` and `VehicleProfile`'s nested unit/curve types are enums-with-associated-values or nested structs SwiftData's `@Model` macro cannot represent as native attributes. Each stores its queryable/foreign-key columns as plain attributes (`id`, and whichever foreign keys the query needs — e.g. `tripPlanID` on `ActiveTripRecord`/`TripCheckpointRecord` for "find the active trip/checkpoints for this plan") plus `payload: Data` (`.externalStorage`) holding the **domain type itself**, directly encoded (they're already `Sendable`/`Codable` — no separate payload-version type needed, unlike the revision, because nothing in the architecture docs describes these three as expected to grow new content across future slices the way the revision's route/cost/explanation content will). A `schemaVersion: Int = 1` column is still present for forward-compatibility, decoded via a one-case switch that throws `PersistenceError.unknownSchemaVersion` for anything else — cheap insurance, not speculative machinery. |

```swift
// TripPlanRevisionPayload.swift
struct TripPlanRevisionPayloadV1: Sendable, Codable {
    let vehicleProfileID: VehicleProfileID
    let constraint: PlannerConstraint
}

enum TripPlanRevisionPayload {
    static func decode(schemaVersion: Int, data: Data) throws -> TripPlanRevisionPayloadV1 {
        switch schemaVersion {
        case 1: return try JSONDecoder().decode(TripPlanRevisionPayloadV1.self, from: data)
        default: throw PersistenceError.unknownSchemaVersion(schemaVersion)
        }
    }
}
```

```swift
// TripPlanRecord.swift
@Model
final class TripPlanRecord {
    @Attribute(originalName: "id") var id: UUID = UUID()
    var statusRaw: String = TripPlan.Status.draft.rawValueString
    var isFavorite: Bool = false
    var headRevisionID: UUID?
    var vehicleProfileID: UUID = UUID()
    var createdAt: Date = Date.distantPast
    var updatedAt: Date = Date.distantPast

    init(id: UUID, statusRaw: String, isFavorite: Bool, headRevisionID: UUID?, vehicleProfileID: UUID, createdAt: Date, updatedAt: Date) { ... }
}
```

(`TripPlan.Status` needs a `rawValue: String` — it's currently `Hashable, CaseIterable` but not `RawRepresentable`. Task 3 also adds `: String` raw values to `TripPlan.Status` in `EVDomain/TripPlan.swift` — a additive, non-breaking change since nothing depended on it not having one. Verify this doesn't collide with the existing custom `Codable` — `Status` currently uses synthesized `Codable`, which for a plain enum with no associated values encodes by case name already; adding `RawRepresentable<String>` is independent of that and only adds the mapper's conversion path.)

Mappers live as extensions in the same file as each record (`toDomain() throws -> T`, `static func makeRecord(from domain: T) throws -> Record`, `func update(from domain: T) throws`):

- [ ] Write `EVPersistenceTests` roundtrip tests first for each of the five records against an in-memory `ModelContainer` (Task 4 below covers exact test files) — confirms they fail to compile.
- [ ] Implement all five record types + `TripPlanRevisionPayload` + `PersistenceError` + the `TripPlan.Status` raw-value addition.
- [ ] Implement `PersistenceContainerFactory.makeContainer(inMemory: Bool) throws -> ModelContainer` per `04-PERSISTENCE-AND-SYNC.md`'s two-configuration sample (`SyncedStore`: `VehicleProfileRecord`, `TripPlanRecord`, `TripPlanRevisionRecord`, `TripCheckpointRecord`; `LocalStore`: `ActiveTripRecord`). `inMemory: true` sets both configurations' `isStoredInMemoryOnly = true` — used by every test in this slice; `cloudKitDatabase` stays `.none` for both until a paid Developer Program membership exists (`PLATFORM_STRATEGY.md`) — passing `.automatic` today with no entitlement would fail at runtime, not just be premature.
- [ ] `swift build --package-path Packages/EVPlannerKit` succeeds.

## Task 4: Mappers, `PersistenceStore` actor, repository conformances, and tests

**Files:**
- Create: `Packages/EVPlannerKit/Sources/EVPersistence/PersistenceStore.swift` — `@ModelActor final class PersistenceStore`, conforming to all four `EVApplication` repository protocols in the same file (one persistence boundary; see plan header rationale).
- Test: `Packages/EVPlannerKit/Tests/EVPersistenceTests/VehicleProfileRoundtripTests.swift`
- Test: `Packages/EVPlannerKit/Tests/EVPersistenceTests/TripPlanRoundtripTests.swift`
- Test: `Packages/EVPlannerKit/Tests/EVPersistenceTests/TripPlanRevisionRoundtripTests.swift` (includes a schemaVersion-1-decodes-correctly fixture test per ADR-0007's own stated test requirement, and an `unknownSchemaVersion` failure test)
- Test: `Packages/EVPlannerKit/Tests/EVPersistenceTests/ActiveTripRoundtripTests.swift`
- Test: `Packages/EVPlannerKit/Tests/EVPersistenceTests/TripCheckpointRoundtripTests.swift`
- Test: `Packages/EVPlannerKit/Tests/EVPersistenceTests/RestoreAfterRestartTests.swift` — file-backed (not in-memory) `ModelContainer` at a temp URL, save, throw the container away, open a **fresh** container at the same URL, assert full field equality — the mechanical proof `07-TESTING-STRATEGY.md` requires ("simulate process termination ... fresh `ModelContainer` pointed at the same store").
- Test: `Packages/EVPlannerKit/Tests/EVPersistenceTests/CloudKitSchemaLintTests.swift` — asserts, via `Schema` reflection on the container built by `PersistenceContainerFactory`: no entity has a uniqueness constraint; every `ActiveTripRecord`/`TripCheckpointRecord` (LocalStore/SyncedStore) is declared in the configuration `04-PERSISTENCE-AND-SYNC.md`'s table says it must be in.
- Modify: `Packages/EVPlannerKit/Package.swift` — add `EVPersistenceTests` test target (`dependencies: ["EVCore", "EVDomain", "EVApplication", "EVPersistence"]`).

**Interfaces consumed:** the five record types + mappers (Task 3), the four protocols (Task 2), `TripCheckpoint`/`TripCheckpointID` (Task 1).

`PersistenceStore` sketch (one method shown per protocol; the rest follow the same `ModelContext` fetch/insert/save pattern):

```swift
@ModelActor
public final class PersistenceStore: VehicleProfileRepository, TripPlanRepository, ActiveTripRepository, TripCheckpointRepository {
    public func save(_ profile: VehicleProfile) async throws {
        let id = profile.id.rawValue
        if let existing = try modelContext.fetch(FetchDescriptor<VehicleProfileRecord>(predicate: #Predicate { $0.id == id })).first {
            try existing.update(from: profile)
        } else {
            modelContext.insert(try VehicleProfileRecord.makeRecord(from: profile))
        }
        try modelContext.save()
    }
    // fetch/fetchAll/delete for VehicleProfileRepository; savePlan/fetchPlan/fetchAllPlans/deletePlan/
    // appendRevision/fetchRevision/fetchRevisions for TripPlanRepository (appendRevision *always* inserts,
    // never updates-if-exists — enforces ADR-0006 at the implementation, not just the port-name, level);
    // save/fetch/fetchActiveTrip/delete for ActiveTripRepository; save/fetchLatest/fetchAll for
    // TripCheckpointRepository (fetchLatest sorts by recordedAt descending, takes first).
}
```

- [ ] Write all seven test files against `throws` failures (types/methods don't exist yet).
- [ ] Implement `PersistenceStore` fully (all four protocols, every method).
- [ ] `swift test --package-path Packages/EVPlannerKit -Xswiftc -warnings-as-errors` — all new + all prior tests pass.
- [ ] `./scripts/verify.sh` (both destinations) — full clean run, matching every prior slice's exit bar.

## Task 5: Documentation updates

**Files:**
- Modify: `docs/Architecture/08-IMPLEMENTATION-SLICES.md` — Slice 3 row: mark done, note the CRUD-only (no observation) scope deferral to Slice 10.
- Modify: `docs/PROGRESS.md` — new "Slice 3" section following the exact style of the existing Slice 1/2 sections (what changed, the `TripCheckpoint` scope decision and why, the payload-vs-flat-attribute design table above, any Codex findings and fixes), TL;DR bullet updated, "Explicit next steps" updated to point at Slice 4.
- Check: `docs/adr/0004`, `0005`, `0006`, `0007` — these are already `Accepted`; update only if implementation surfaced a real deviation from what they describe (expected: no change needed, since this plan follows them as written — confirm during/after implementation, don't change an ADR speculatively).

No new ADR is anticipated — this slice implements already-decided architecture rather than making a new decision. If something in Tasks 1–4 forces an undocumented decision (e.g., a mapper edge case with no existing guidance), it gets a short new ADR at that point, not retrofitted here.

## Task 6: Codex review, fixes, commit

Per `CLAUDE.md` workflow steps 5–8 / the user's session workflow steps 6–9:
- [ ] Run `codex:rescue` (read-only, first pass) against the full diff.
- [ ] Fix every Critical/High finding; re-run `swift test`/`./scripts/verify.sh` after each fix.
- [ ] Run a second `codex:rescue` pass confirming the fixes (matching Slice 2's three-round precedent if the first pass finds anything non-trivial).
- [ ] Single commit for the whole slice (record types, mappers, repositories, ports, `TripCheckpoint`, docs) — this is one coherent, atomically-useful unit of work, not several partial ones; the user's own workflow step 9 says "commit" once per slice, not once per task.

---

## Self-review notes (spec coverage check)

- `04-PERSISTENCE-AND-SYNC.md`'s two-store table: `VehicleProfileRecord` ✅, `TripPlanRecord` ✅, `TripPlanRevisionRecord` ✅ (Synced); `ActiveTripRecord` ✅ (Local, per "Why ActiveTrip stays local"). Not built this slice, correctly out of scope: `CountryChargingPolicyRecord`, `PersonalTariffRecord`, `FavoriteRecord` (their domain types don't exist yet — `CountryChargingPolicy`/`PersonalTariff` are Slice 9; `FavoriteRecord` isn't named as a separate domain concept anywhere `isFavorite` is just a `TripPlan` field per ADR-0018, so no separate record is needed at all — flag this as a doc precision to make in Task 5, not a gap); `ChargingStationCacheRecord`/`RawProviderPayloadRecord`/`RouteGeometryCacheRecord`/`LocationHistoryRecord`/`DiagnosticsRecord` (all Slice 6+, need types that don't exist yet).
- `TripCheckpointRecord` added even though `01-MODULES.md`'s aggregate list implies it, but `03-DOMAIN-MODEL.md`'s field shape didn't exist before this plan — now defined, minimally, in Task 1.
- CloudKit-compatibility lint ✅ (Task 4). Roundtrip + restore-after-restart ✅ (Task 4). No adapter contract tests needed this slice (no adapter — `EVPersistence` is the module under test directly, per `07-TESTING-STRATEGY.md`'s own table row for it: "Integration ... Roundtrip, restoration, CloudKit-rule lint").
