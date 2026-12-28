import SwiftUI

public struct EVSourceAttributionView: View {
    private let sourceName: String
    private let detailURL: URL?

    public init(sourceName: String, detailURL: URL?) {
        self.sourceName = sourceName
        self.detailURL = detailURL
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label {
                Text(sourceLabel)
            } icon: {
                Image(systemName: "building.2")
                    .accessibilityHidden(true)
            }
            .font(Typography.callout)
            .foregroundStyle(SemanticColor.primaryText)

            if let detailURL {
                Link(destination: detailURL) {
                    Label {
                        Text(String(localized: "sourceAttribution.detailsLink.title", bundle: .module))
                    } icon: {
                        Image(systemName: "arrow.up.right.square")
                            .accessibilityHidden(true)
                    }
                }
                .font(Typography.caption)
                .accessibilityLabel(detailsAccessibilityLabel)
                .accessibilityHint(
                    String(localized: "sourceAttribution.detailsLink.hint", bundle: .module)
                )
                .accessibilityIdentifier(
                    EVAccessibilityID.ChargingStation.sourceAttributionLink.rawValue
                )
            } else {
                Text(String(localized: "sourceAttribution.detailsLink.unavailable", bundle: .module))
                    .font(Typography.caption)
                    .foregroundStyle(SemanticColor.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier(
            EVAccessibilityID.ChargingStation.sourceAttribution.rawValue
        )
    }

    private var sourceLabel: String {
        String(
            format: String(localized: "sourceAttribution.source.format", bundle: .module),
            locale: .autoupdatingCurrent,
            sourceName
        )
    }

    private var detailsAccessibilityLabel: String {
        String(
            format: String(
                localized: "sourceAttribution.detailsLink.accessibilityLabel.format",
                bundle: .module
            ),
            locale: .autoupdatingCurrent,
            sourceName
        )
    }
}

#Preview("EVSourceAttributionView — Light and Dark") {
    VStack(spacing: Spacing.l) {
        EVSourceAttributionView(
            sourceName: "GoingElectric",
            detailURL: URL(string: "https://www.goingelectric.de/stromtankstellen/")
        )
        .environment(\.colorScheme, .light)

        EVSourceAttributionView(sourceName: "GoingElectric", detailURL: nil)
            .environment(\.colorScheme, .dark)
    }
    .padding(Spacing.m)
}
