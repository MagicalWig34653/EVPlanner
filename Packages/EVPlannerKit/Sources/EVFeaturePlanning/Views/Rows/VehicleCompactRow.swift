import SwiftUI
import EVCore
import EVDomain
import EVDesignSystem

public struct VehicleCompactRow: View {
    private let vehicle: VehicleProfile
    private let stateOfCharge: StateOfCharge
    private let estimatedRange: Distance?
    private let onTap: () -> Void
    private let socFormatter = StateOfChargeFormatter()
    private let distanceFormatter = DistanceFormatter()

    public init(vehicle: VehicleProfile, stateOfCharge: StateOfCharge, estimatedRange: Distance?, onTap: @escaping () -> Void) {
        self.vehicle = vehicle
        self.stateOfCharge = stateOfCharge
        self.estimatedRange = estimatedRange
        self.onTap = onTap
    }

    public var body: some View {
        Button(action: onTap) {
            HStack(spacing: Spacing.m) {
                Image(systemName: "car.fill").foregroundStyle(SemanticColor.accent).accessibilityHidden(true)
                Text(vehicle.name).font(Typography.headline)
                Spacer(minLength: Spacing.s)
                ViewThatFits {
                    Text(detail).foregroundStyle(SemanticColor.secondaryText)
                    Text(socFormatter.string(from: stateOfCharge)).foregroundStyle(SemanticColor.secondaryText)
                }
                Image(systemName: "chevron.forward").font(.caption.bold()).foregroundStyle(SemanticColor.secondaryText).accessibilityHidden(true)
            }
            .frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(vehicle.name)
        .accessibilityValue(detail)
        .accessibilityHint(String(localized: "vehicle.compact.hint", bundle: .module))
        .accessibilityIdentifier(EVAccessibilityID.Planning.vehiclePicker.rawValue)
    }

    private var detail: String {
        let range = estimatedRange.map { distanceFormatter.string(from: $0) } ?? String(localized: "value.unavailable", bundle: .module)
        return "\(socFormatter.string(from: stateOfCharge)) · \(range)"
    }
}

#Preview("VehicleCompactRow — Light and Dark") {
    VStack(spacing: Spacing.m) {
        VehicleCompactRow(
            vehicle: PlanningFixtures.vehicle,
            stateOfCharge: StateOfCharge(percentage: 62),
            estimatedRange: .kilometers(210),
            onTap: {}
        )
        .environment(\.colorScheme, .light)

        VehicleCompactRow(
            vehicle: PlanningFixtures.vehicle,
            stateOfCharge: StateOfCharge(percentage: 62),
            estimatedRange: nil,
            onTap: {}
        )
        .environment(\.colorScheme, .dark)
    }
    .padding(Spacing.m)
}

#Preview("VehicleCompactRow — Accessibility XL") {
    VehicleCompactRow(
        vehicle: PlanningFixtures.vehicle,
        stateOfCharge: StateOfCharge(percentage: 62),
        estimatedRange: .kilometers(210),
        onTap: {}
    )
    .padding(Spacing.m)
    .dynamicTypeSize(.accessibility3)
}
