import SwiftUI
import EVApplication
import EVDomain
import EVDesignSystem

/// The dead `ChargingStationRow` view (superseded by the map-first shell's
/// `StationDetailSheetView`/`ChargingStationMarker`) was removed from this
/// file during the UI refactor; the shared helpers below it
/// (`ChargingStationConfidenceBadge`, the disclosure/`ConnectorType`
/// extensions) are still load-bearing for `StationDetailSheetView` and
/// stayed in place rather than being deleted with it.

struct ChargingStationConfidenceBadge: View {
    let confidence: DataConfidence

    var body: some View {
        switch confidence {
        case .verified:
            EVConfidenceBadge(
                String(localized: "chargingStation.confidence.verified", bundle: .module),
                tone: .positive,
                systemImage: "checkmark.seal.fill"
            )
        case .singleSource:
            EVConfidenceBadge(
                String(localized: "chargingStation.confidence.singleSource", bundle: .module),
                tone: .informational,
                systemImage: "1.circle.fill"
            )
        case .uncertain:
            EVConfidenceBadge(
                String(localized: "chargingStation.confidence.uncertain", bundle: .module),
                tone: .caution,
                systemImage: "questionmark.diamond.fill",
                accessibilityHint: String(localized: "chargingStation.confidence.uncertainHint", bundle: .module)
            )
        }
    }
}

extension ChargingDataAgePolicy.Disclosure {
    var designSystemDisclosure: EVDataAgeDisclosure {
        switch self {
        case .recent: .recent
        case let .discloseFetchTime(date): .fetchedAt(date)
        }
    }
}

extension ConnectorType {
    var localizedName: String {
        switch self {
        case .ccs: String(localized: "chargingStation.connector.ccs", bundle: .module)
        case .type2: String(localized: "chargingStation.connector.type2", bundle: .module)
        case .chademo: String(localized: "chargingStation.connector.chademo", bundle: .module)
        case .nacs: String(localized: "chargingStation.connector.nacs", bundle: .module)
        }
    }
}
