import SwiftUI

public struct EVStatTile: View {
    private let label: String
    private let value: String
    private let systemImage: String?

    public init(label: String, value: String, systemImage: String? = nil) {
        self.label = label
        self.value = value
        self.systemImage = systemImage
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }

            Text(value)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.m)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: Radius.m))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

#Preview("EVStatTile — Light and Dark") {
    HStack {
        EVStatTile(
            label: String(localized: "Distance remaining", bundle: .module),
            value: DistanceFormatter().string(from: .kilometers(184)),
            systemImage: "road.lanes"
        )
            .environment(\.colorScheme, .light)
        EVStatTile(
            label: String(localized: "Energy required", bundle: .module),
            value: EnergyFormatter().string(from: .kilowattHours(42)),
            systemImage: "bolt.fill"
        )
            .environment(\.colorScheme, .dark)
    }
    .padding()
}
