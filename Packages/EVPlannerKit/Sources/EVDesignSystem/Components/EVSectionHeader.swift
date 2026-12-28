import SwiftUI

public struct EVSectionHeader: View {
    private let title: String
    private let subtitle: String?
    private let systemImage: String?

    public init(_ title: String, subtitle: String? = nil, systemImage: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
            }

            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

#Preview("EVSectionHeader — Light and Dark") {
    VStack(spacing: 24) {
        EVSectionHeader(
            String(localized: "Your route", bundle: .module),
            subtitle: String(localized: "Fastest of three alternatives", bundle: .module),
            systemImage: "point.topleft.down.to.point.bottomright.curvepath"
        )
            .environment(\.colorScheme, .light)
        EVSectionHeader(
            String(localized: "Charging stops", bundle: .module),
            subtitle: String(localized: "Two stops planned", bundle: .module),
            systemImage: "bolt.car.fill"
        )
            .environment(\.colorScheme, .dark)
    }
    .padding()
}
