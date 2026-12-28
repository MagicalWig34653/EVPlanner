import SwiftUI
import EVApplication
import EVCore
import EVDomain
import EVDesignSystem

public struct StationDetailSheetView: View {
    private let disclosedStation: DisclosedChargingStation
    private let personalTariff: PersonalTariff?
    private let distance: Distance?
    private let price: EffectivePrice?
    private let onAddToRoute: (() -> Void)?
    private let onDismiss: () -> Void
    private let powerFormatter = PowerFormatter()
    private let distanceFormatter = DistanceFormatter()

    public init(
        station: DisclosedChargingStation,
        personalTariff: PersonalTariff? = nil,
        distance: Distance? = nil,
        price: EffectivePrice? = nil,
        // `nil` by default: no use case exists yet to insert an arbitrary
        // station into an already-planned route, so the "Add to route"
        // action is hidden rather than shown enabled and doing nothing
        // (review finding: "'Add to route' performs no insertion despite
        // its label and VoiceOver hint claiming otherwise").
        onAddToRoute: (() -> Void)? = nil,
        onDismiss: @escaping () -> Void
    ) {
        self.disclosedStation = station; self.personalTariff = personalTariff; self.distance = distance; self.price = price
        self.onAddToRoute = onAddToRoute; self.onDismiss = onDismiss
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Text(disclosedStation.station.operatorIdentity.displayName).font(Typography.title).fixedSize(horizontal: false, vertical: true)
                EVSummaryRow(label: String(localized: "station.operator", bundle: .module), value: disclosedStation.station.operatorIdentity.displayName, systemImage: "building.2")
                EVSummaryRow(label: String(localized: "station.providers", bundle: .module), value: providers, systemImage: "person.2")
                EVSummaryRow(label: String(localized: "station.power", bundle: .module), value: maximumPower, systemImage: "bolt.fill")
                EVSummaryRow(label: String(localized: "station.connectors", bundle: .module), value: connectors, systemImage: "cable.connector")
                EVSummaryRow(label: String(localized: "station.access", bundle: .module), value: access, systemImage: "person.badge.key")
                EVSummaryRow(label: String(localized: "station.distance", bundle: .module), value: distance.map { distanceFormatter.string(from: $0) } ?? String(localized: "value.unavailable", bundle: .module), systemImage: "location")
                EVSummaryRow(label: String(localized: "station.price", bundle: .module), value: formattedPrice, systemImage: "creditcard")
                EVSummaryRow(label: String(localized: "station.personalTariff", bundle: .module), value: personalTariffValue, systemImage: "wallet.pass")
                HStack { ChargingStationConfidenceBadge(confidence: disclosedStation.confidence); EVDataAgeLabel(disclosure: disclosedStation.disclosure.designSystemDisclosure) }
                ForEach(Array(disclosedStation.attributions.enumerated()), id: \.offset) { _, attribution in EVSourceAttributionView(sourceName: attribution.displayName, detailURL: attribution.detailURL) }
                if let onAddToRoute {
                    EVProminentActionButton(String(localized: "station.add", bundle: .module), systemImage: "plus.circle.fill", action: onAddToRoute)
                        .accessibilityHint(String(localized: "station.add.hint", bundle: .module))
                        .accessibilityIdentifier(EVAccessibilityID.ChargingStation.addToRouteButton.rawValue)
                }
                EVProminentActionButton(String(localized: "station.close", bundle: .module), systemImage: "chevron.down", isProminent: onAddToRoute == nil, action: onDismiss)
                    .accessibilityHint(String(localized: "station.close.hint", bundle: .module))
                    .accessibilityIdentifier(EVAccessibilityID.ChargingStation.closeButton.rawValue)
            }.padding(Spacing.m)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(EVAccessibilityID.ChargingStation.detailContainer.rawValue)
        }
    }

    private var providers: String { disclosedStation.station.mobilityProviders.map(\.displayName).joined(separator: ", ").nilIfEmpty ?? String(localized: "value.unavailable", bundle: .module) }
    private var connectors: String { disclosedStation.station.connectors.map { $0.connectorType.localizedName }.joined(separator: ", ").nilIfEmpty ?? String(localized: "value.unavailable", bundle: .module) }
    private var maximumPower: String { disclosedStation.station.connectors.map(\.maxPower).max().map { powerFormatter.string(from: $0) } ?? String(localized: "value.unavailable", bundle: .module) }
    private var access: String {
        switch disclosedStation.station.accessRestriction {
        case .publicAccess: String(localized: "chargingStation.access.public", bundle: .module)
        case .customersOnly: String(localized: "chargingStation.access.customersOnly", bundle: .module)
        case .restricted: String(localized: "chargingStation.access.restricted", bundle: .module)
        case .unknown, nil: String(localized: "value.unavailable", bundle: .module)
        }
    }
    private var formattedPrice: String {
        EffectivePricePresentation.string(for: price, unavailable: String(localized: "value.unavailable", bundle: .module))
    }
    /// Falls back to `price?.source == .personalTariff` when no `PersonalTariff`
    /// object was supplied - without this, a caller that resolved a price via
    /// a personal tariff but (like this composition root) doesn't pass the
    /// matched tariff object back could show a real priced amount right next
    /// to "Personal tariff: unavailable" (review finding: the two rows
    /// contradicted each other).
    private var personalTariffValue: String {
        if let personalTariff { return personalTariff.organization.displayName }
        if price?.source == .personalTariff { return String(localized: "station.personalTariff.applied", bundle: .module) }
        return String(localized: "value.unavailable", bundle: .module)
    }
}

private extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }

#Preview("StationDetailSheetView — Light and Dark") {
    Group {
        StationDetailSheetView(
            station: try! PlanningFixtures.disclosedStation(confidence: .verified),
            personalTariff: nil,
            distance: .kilometers(4.2),
            price: EffectivePrice(amount: Money(minorUnits: 55, currency: CurrencyCode(raw: "EUR")), range: nil, source: .personalTariff, confidence: .verified, explanation: .init(stage: .chargingDuration, statement: "Preview tariff")),
            onDismiss: {}
        )
        .environment(\.colorScheme, .light)

        StationDetailSheetView(
            station: try! PlanningFixtures.disclosedStation(confidence: .uncertain),
            personalTariff: nil,
            distance: nil,
            onDismiss: {}
        )
        .environment(\.colorScheme, .dark)
    }
}
