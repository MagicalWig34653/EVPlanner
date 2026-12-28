import SwiftUI

public struct EVMetric: Identifiable, Sendable {
    public let id: String
    public let label: String
    public let value: String
    public let systemImage: String?

    public init(id: String = UUID().uuidString, label: String, value: String, systemImage: String? = nil) {
        self.id = id
        self.label = label
        self.value = value
        self.systemImage = systemImage
    }
}

/// A horizontal strip of compact metrics for the compact navigation sheet —
/// remaining time, ETA, remaining range, arrival SoC
/// (`docs/ui/UI_VISION.md`'s "Navigation" bottom-sheet state,
/// `docs/product/DESIGN_QUALITY.md`'s "Active trip" screen).
public struct EVMetricStrip: View {
    private let metrics: [EVMetric]

    public init(metrics: [EVMetric]) {
        self.metrics = metrics
    }

    public var body: some View {
        HStack(spacing: Spacing.l) {
            ForEach(metrics) { metric in
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    if let systemImage = metric.systemImage {
                        Image(systemName: systemImage)
                            .foregroundStyle(SemanticColor.secondaryText)
                            .accessibilityHidden(true)
                    }
                    Text(metric.value)
                        .font(Typography.headline)
                        .foregroundStyle(SemanticColor.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(metric.label)
                        .font(Typography.caption)
                        .foregroundStyle(SemanticColor.secondaryText)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(metric.label)
                .accessibilityValue(metric.value)
                if metric.id != metrics.last?.id {
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

#Preview("EVMetricStrip — Light and Dark") {
    EVMetricStrip(metrics: [
        EVMetric(label: "Time left", value: "48 min", systemImage: "clock"),
        EVMetric(label: "ETA", value: "14:32", systemImage: "flag.checkered"),
        EVMetric(label: "Range", value: "62 km", systemImage: "road.lanes"),
    ])
    .padding(Spacing.m)
    .environment(\.colorScheme, .light)
}
