import SwiftUI
import EVApplication
import EVCore
import EVDomain
import EVDesignSystem

public struct RouteEditSheetView: View {
    private let request: RouteRequest
    private let result: PlanTripUseCase.ProfileResult
    private let profileResults: [PlanTripUseCase.ProfileResult]
    private let selectedProfileID: String?
    private let alternatives: [RouteEnergyPreviewRow]
    private let selectedAlternativeID: RouteCandidateID?
    private let pendingAlternativeID: RouteCandidateID?
    private let alternativeFailureMessage: String?
    private let vehicle: VehicleProfile?
    private let startingStateOfCharge: StateOfCharge
    private let estimatedRange: Distance?
    private let providerRuleSummary: String?
    private let tariffRuleSummary: String?
    private let onSelectAlternative: (RouteEnergyPreviewRow) -> Void
    private let onSelectProfile: (String) -> Void
    private let onOpenVehicle: () -> Void
    private let onDone: () -> Void

    public init(
        request: RouteRequest,
        result: PlanTripUseCase.ProfileResult,
        profileResults: [PlanTripUseCase.ProfileResult] = [],
        selectedProfileID: String? = nil,
        alternatives: [RouteEnergyPreviewRow],
        selectedAlternativeID: RouteCandidateID?,
        pendingAlternativeID: RouteCandidateID? = nil,
        alternativeFailureMessage: String? = nil,
        vehicle: VehicleProfile?,
        startingStateOfCharge: StateOfCharge,
        estimatedRange: Distance?,
        providerRuleSummary: String?,
        tariffRuleSummary: String?,
        onSelectAlternative: @escaping (RouteEnergyPreviewRow) -> Void,
        onSelectProfile: @escaping (String) -> Void = { _ in },
        onOpenVehicle: @escaping () -> Void,
        onDone: @escaping () -> Void = {}
    ) {
        self.request = request; self.result = result; self.profileResults = profileResults; self.selectedProfileID = selectedProfileID
        self.alternatives = alternatives; self.selectedAlternativeID = selectedAlternativeID
        self.pendingAlternativeID = pendingAlternativeID; self.alternativeFailureMessage = alternativeFailureMessage
        self.vehicle = vehicle; self.startingStateOfCharge = startingStateOfCharge; self.estimatedRange = estimatedRange
        self.providerRuleSummary = providerRuleSummary; self.tariffRuleSummary = tariffRuleSummary
        self.onSelectAlternative = onSelectAlternative; self.onSelectProfile = onSelectProfile
        self.onOpenVehicle = onOpenVehicle; self.onDone = onDone
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                HStack {
                    sectionTitle("edit.title", image: "slider.horizontal.3")
                    Spacer()
                    Button(String(localized: "edit.done", bundle: .module), action: onDone)
                        .buttonStyle(.glassProminent)
                        .accessibilityHint(String(localized: "edit.done.hint", bundle: .module))
                }

                if profileResults.count > 1 {
                    sectionTitle("edit.optimization", image: "slider.horizontal.below.rectangle")
                    Picker(String(localized: "edit.optimization", bundle: .module), selection: Binding(
                        get: { selectedProfileID ?? profileResults.first?.profile.id ?? "" },
                        set: { onSelectProfile($0) }
                    )) {
                        ForEach(profileResults, id: \.profile.id) { candidate in
                            Text(candidate.profile.localizedDisplayName).tag(candidate.profile.id)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                sectionTitle("edit.waypoints", image: "point.topleft.down.to.point.bottomright.curvepath")
                EVSummaryRow(label: String(localized: "summary.start", bundle: .module), value: request.origin.name ?? String(localized: "value.unavailable", bundle: .module))
                ForEach(Array(request.waypoints.enumerated()), id: \.offset) { index, waypoint in
                    EVSummaryRow(label: String(format: String(localized: "edit.waypoint.format", bundle: .module), locale: .autoupdatingCurrent, index + 1), value: waypoint.name ?? String(localized: "value.unavailable", bundle: .module))
                }
                EVSummaryRow(label: String(localized: "summary.destination", bundle: .module), value: request.destination.name ?? String(localized: "value.unavailable", bundle: .module))

                sectionTitle("edit.chargingStops", image: "bolt.car.fill")
                if result.optimizerResult.plan.isEmpty { Text(String(localized: "edit.noChargingStops", bundle: .module)).foregroundStyle(.secondary) }
                else { ForEach(result.optimizerResult.plan) { ChargingStopPlanRow(stop: $0) } }

                if !alternatives.isEmpty {
                    sectionTitle("edit.alternatives", image: "arrow.triangle.branch")
                    Text(String(localized: "edit.alternatives.note", bundle: .module))
                        .font(Typography.caption)
                        .foregroundStyle(SemanticColor.secondaryText)
                    if let alternativeFailureMessage {
                        Label {
                            Text(String(localized: "edit.alternatives.failed", bundle: .module) + " " + alternativeFailureMessage)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill")
                        }
                        .font(Typography.caption)
                        .foregroundStyle(SemanticColor.reachabilityRisk)
                    }
                    ForEach(alternatives) { row in
                        ItinerarySegmentRow(row: row, isSelected: row.id == selectedAlternativeID, isPlanning: row.id == pendingAlternativeID) { onSelectAlternative(row) }
                    }
                }

                sectionTitle("edit.rules", image: "checklist")
                EVSummaryRow(label: String(localized: "edit.providerRules", bundle: .module), value: providerRuleSummary ?? String(localized: "value.unavailable", bundle: .module))
                EVSummaryRow(label: String(localized: "edit.tariffRules", bundle: .module), value: tariffRuleSummary ?? String(localized: "value.unavailable", bundle: .module))

                if let vehicle { sectionTitle("edit.vehicle", image: "car.fill"); VehicleCompactRow(vehicle: vehicle, stateOfCharge: startingStateOfCharge, estimatedRange: estimatedRange, onTap: onOpenVehicle) }
            }.padding(Spacing.m)
        }
        .accessibilityElement(children: .contain)
    }
    private func sectionTitle(_ key: String.LocalizationValue, image: String) -> some View { EVSectionHeader(String(localized: key, bundle: .module), systemImage: image) }
}

/// Restored from the deleted `ProfilePicker.swift` (its view was dropped as
/// dead code, but a German user must never see this domain type's raw
/// English `name` directly - Codex review, Slice 8).
private extension OptimizationProfile {
    var localizedDisplayName: String {
        switch id {
        case OptimizationProfile.fastest.id: String(localized: "routeComparison.profile.fastest", bundle: .module)
        case OptimizationProfile.cheapest.id: String(localized: "routeComparison.profile.cheapest", bundle: .module)
        case OptimizationProfile.balanced.id: String(localized: "routeComparison.profile.balanced", bundle: .module)
        case OptimizationProfile.fewestStops.id: String(localized: "routeComparison.profile.fewestStops", bundle: .module)
        default: name
        }
    }
}

#Preview("RouteEditSheetView — Light and Dark") {
    Group {
        RouteEditSheetView(
            request: PlanningFixtures.routeRequest,
            result: PlanningFixtures.profileResult,
            alternatives: PlanningFixtures.previewRows,
            selectedAlternativeID: PlanningFixtures.routeCandidate.id,
            vehicle: PlanningFixtures.vehicle,
            startingStateOfCharge: StateOfCharge(percentage: 80),
            estimatedRange: .kilometers(210),
            providerRuleSummary: "Voltpark preferred",
            tariffRuleSummary: "Personal tariff applied",
            onSelectAlternative: { _ in },
            onOpenVehicle: {}
        )
        .environment(\.colorScheme, .light)

        RouteEditSheetView(
            request: PlanningFixtures.routeRequest,
            result: PlanningFixtures.profileResult,
            alternatives: [],
            selectedAlternativeID: nil,
            vehicle: nil,
            startingStateOfCharge: StateOfCharge(percentage: 80),
            estimatedRange: nil,
            providerRuleSummary: nil,
            tariffRuleSummary: nil,
            onSelectAlternative: { _ in },
            onOpenVehicle: {}
        )
        .environment(\.colorScheme, .dark)
    }
}
