import SwiftUI

/// Domain-agnostic map appearance menu. The feature layer translates the
/// two base-style choices into its own map-display domain type.
public struct EVMapControlMenu: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Binding private var usesHybridStyle: Bool
    @Binding private var showsTraffic: Bool
    private let standardTitle: String
    private let hybridTitle: String
    private let trafficTitle: String
    private let accessibilityLabel: String
    private let accessibilityHint: String
    private let accessibilityIdentifier: String

    public init(
        usesHybridStyle: Binding<Bool>, showsTraffic: Binding<Bool>,
        standardTitle: String, hybridTitle: String, trafficTitle: String,
        accessibilityLabel: String, accessibilityHint: String, accessibilityIdentifier: String
    ) {
        _usesHybridStyle = usesHybridStyle
        _showsTraffic = showsTraffic
        self.standardTitle = standardTitle
        self.hybridTitle = hybridTitle
        self.trafficTitle = trafficTitle
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityHint = accessibilityHint
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    public var body: some View {
        Group {
            if reduceTransparency { menu.background(.regularMaterial, in: Circle()) }
            else { menu.glassEffect(.regular, in: Circle()) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private var menu: some View {
        Menu {
            Button { usesHybridStyle = false } label: {
                Label(standardTitle, systemImage: usesHybridStyle ? "map" : "checkmark.circle.fill")
            }
            Button { usesHybridStyle = true } label: {
                Label(hybridTitle, systemImage: usesHybridStyle ? "checkmark.circle.fill" : "globe.americas")
            }
            Toggle(trafficTitle, isOn: $showsTraffic)
        } label: {
            Image(systemName: "map.fill").font(.title3.weight(.semibold)).frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
    }
}
