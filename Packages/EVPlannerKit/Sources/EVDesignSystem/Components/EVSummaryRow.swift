import SwiftUI

/// A single label/value line — the route-summary sheet's duration, distance,
/// stop count, arrival SoC, and cost rows (`docs/ui/UI_VISION.md`'s Bottom
/// Sheet state 2 and `docs/product/DESIGN_QUALITY.md`'s route-comparison
/// screen).
public struct EVSummaryRow: View {
    private let label: String
    private let value: String
    private let systemImage: String?

    public init(label: String, value: String, systemImage: String? = nil) {
        self.label = label
        self.value = value
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: Spacing.s) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(SemanticColor.secondaryText)
                    .frame(width: 20)
                    .accessibilityHidden(true)
            }
            Text(label)
                .font(Typography.body)
                .foregroundStyle(SemanticColor.primaryText)
            Spacer(minLength: Spacing.m)
            Text(value)
                .font(Typography.body.weight(.medium))
                .foregroundStyle(SemanticColor.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("EVSummaryRow — Light and Dark") {
    VStack(spacing: Spacing.s) {
        EVSummaryRow(label: "Arrival", value: "14:32", systemImage: "clock")
        EVSummaryRow(label: "Charging stops", value: "2", systemImage: "bolt.car")
    }
    .padding(Spacing.m)
    .environment(\.colorScheme, .light)
}
