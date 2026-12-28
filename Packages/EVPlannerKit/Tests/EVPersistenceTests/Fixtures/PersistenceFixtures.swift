import EVApplication
import EVCore
import EVDomain
import Foundation

/// Small, self-contained fixtures for `EVPersistenceTests` — deliberately not
/// shared with `EVDomainTests/Fixtures/ReferenceVehicles.swift`, since test
/// targets cannot import one another's `@testable` content in SwiftPM, and
/// these tests only need "a valid instance of each type," not the golden
/// numeric precision `EVDomainTests` fixtures are tuned for.
enum PersistenceFixtures {
    static func chargingStation(
        upstreamStationID: String = "ge-1",
        coordinate: Coordinate = Coordinate(latitude: 48.1351, longitude: 11.5820)
    ) -> ChargingStation {
        let source = ChargingDataObservation.SourceID(raw: "goingelectric")
        return ChargingStation(
            id: ChargingSiteID(),
            coordinate: coordinate,
            operatorIdentity: OrganizationIdentity(
                id: "fixture-operator",
                displayName: "Fixture Operator",
                role: .chargePointOperator
            ),
            mobilityProviders: [],
            connectors: [ConnectorCapability(connectorType: .type2, maxPower: .kilowatts(22))],
            accessRestriction: .unknown,
            openingHours: OpeningHours(availability: .alwaysOpen),
            observations: [ChargingDataObservation(
                source: source,
                upstreamStationID: upstreamStationID,
                fetchedAt: Date(timeIntervalSince1970: 1_700_000_000),
                freshness: .fresh,
                detailURL: URL(string: "https://www.goingelectric.de/stromtankstellen/\(upstreamStationID)")
            )],
            identity: ChargingSiteIdentity(confidence: .singleSource, mergedFrom: [source])
        )
    }

    static func cachedChargingStation(
        upstreamStationID: String = "ge-1",
        coordinate: Coordinate = Coordinate(latitude: 48.1351, longitude: 11.5820),
        fetchedAt: Date = Date(timeIntervalSince1970: 1_700_000_000),
        expiresAt: Date = Date(timeIntervalSince1970: 1_700_000_000 + 24 * 60 * 60)
    ) -> CachedChargingStation {
        CachedChargingStation(
            station: chargingStation(upstreamStationID: upstreamStationID, coordinate: coordinate),
            fetchedAt: fetchedAt,
            expiresAt: expiresAt
        )
    }

    static func vehicleProfile(id: VehicleProfileID = VehicleProfileID(), name: String = "Fixture Vehicle") -> VehicleProfile {
        VehicleProfile(
            id: id,
            name: name,
            usableBatteryCapacity: .kilowattHours(60),
            connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(120))],
            acChargeLimit: .kilowatts(11),
            dcChargeLimit: .kilowatts(120),
            chargingCurve: ChargingCurve(segments: [
                .init(socRange: StateOfCharge(percentage: 0)...StateOfCharge(percentage: 100), maxPower: .kilowatts(120)),
            ]),
            energyModel: EnergyModel(
                consumptionBySpeed: [
                    SpeedConsumptionPoint(speed: .kilometersPerHour(100), consumptionRate: EnergyRate(wattHoursPerKilometer: 160)),
                ],
                temperatureModifier: TemperatureModifierCurve(points: [
                    .init(temperature: .init(celsius: 20), multiplier: 1.0),
                ]),
                auxiliaryLoad: .kilowatts(1.0),
                elevationEnergyPerMeterRise: Energy(wattHours: 2.5),
                regenerativeBrakingLimit: .kilowatts(50)
            ),
            defaultReserve: StateOfCharge(percentage: 10)
        )
    }

    static func tripPlan(
        id: TripPlanID = TripPlanID(),
        status: TripPlan.Status = .draft,
        headRevisionID: TripPlanRevisionID? = nil,
        vehicleProfileID: VehicleProfileID = VehicleProfileID()
    ) -> TripPlan {
        TripPlan(
            id: id,
            status: status,
            isFavorite: false,
            headRevisionID: headRevisionID,
            vehicleProfileID: vehicleProfileID,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_100)
        )
    }

    static func tripPlanRevision(
        id: TripPlanRevisionID = TripPlanRevisionID(),
        planID: TripPlanID,
        revisionNumber: Int = 1,
        parentRevisionID: TripPlanRevisionID? = nil,
        vehicleProfileID: VehicleProfileID = VehicleProfileID()
    ) throws -> TripPlanRevision {
        try TripPlanRevision(
            id: id,
            planID: planID,
            revisionNumber: revisionNumber,
            parentRevisionID: parentRevisionID,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            reason: .initialPlan,
            vehicleProfileID: vehicleProfileID,
            constraint: PlannerConstraint(reserve: StateOfCharge(percentage: 15))
        )
    }

    static func activeTrip(
        id: ActiveTripID = ActiveTripID(),
        tripPlanID: TripPlanID,
        revisionID: TripPlanRevisionID,
        state: ActiveTrip.State = .preparing,
        totalLegCount: Int = 2
    ) throws -> ActiveTrip {
        try ActiveTrip(
            id: id,
            tripPlanID: tripPlanID,
            revisionID: revisionID,
            state: state,
            totalLegCount: totalLegCount,
            pendingRevisionID: nil
        )
    }

    static func tripCheckpoint(
        id: TripCheckpointID = TripCheckpointID(),
        tripPlanID: TripPlanID,
        activeTripID: ActiveTripID,
        revisionID: TripPlanRevisionID,
        state: ActiveTrip.State = .preparing,
        recordedAt: Date = Date(timeIntervalSince1970: 1_700_000_200)
    ) -> TripCheckpoint {
        TripCheckpoint(
            id: id,
            tripPlanID: tripPlanID,
            activeTripID: activeTripID,
            revisionID: revisionID,
            state: state,
            recordedAt: recordedAt
        )
    }
}
