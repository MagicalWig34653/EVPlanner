import SwiftUI

public enum EVDataAgeDisclosure: Sendable, Equatable {
    case recent
    case fetchedAt(Date)
}

public struct EVDataAgeLabel: View {
    private let disclosure: EVDataAgeDisclosure
    private let locale: Locale

    public init(
        disclosure: EVDataAgeDisclosure,
        locale: Locale = .autoupdatingCurrent
    ) {
        self.disclosure = disclosure
        self.locale = locale
    }

    public var body: some View {
        switch disclosure {
        case .recent:
            EmptyView()
        case let .fetchedAt(date):
            Label {
                Text(dataAgeText(for: date))
            } icon: {
                Image(systemName: "clock.arrow.circlepath")
                    .accessibilityHidden(true)
            }
            .font(Typography.caption)
            .foregroundStyle(SemanticColor.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                String(localized: "dataAge.accessibilityLabel", bundle: .module)
            )
            .accessibilityValue(dataAgeText(for: date))
            .accessibilityHint(
                String(localized: "dataAge.accessibilityHint", bundle: .module)
            )
            .accessibilityIdentifier(EVAccessibilityID.ChargingStation.dataAgeLabel.rawValue)
        }
    }

    private func dataAgeText(for date: Date) -> String {
        let relativeAge = date.formatted(
            .relative(presentation: .named, unitsStyle: .wide)
                .locale(locale)
        )

        return String(
            format: String(localized: "dataAge.fetchedAt.format", bundle: .module),
            locale: locale,
            relativeAge
        )
    }
}

#Preview("EVDataAgeLabel — Light and Dark") {
    VStack(alignment: .leading, spacing: Spacing.l) {
        EVDataAgeLabel(disclosure: .recent)
            .environment(\.colorScheme, .light)

        EVDataAgeLabel(
            disclosure: .fetchedAt(Date().addingTimeInterval(-3 * 60 * 60))
        )
        .environment(\.colorScheme, .dark)
    }
    .padding(Spacing.m)
}
