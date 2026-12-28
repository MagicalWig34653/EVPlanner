import SwiftUI
import EVDesignSystem
import EVDomain

public struct ActiveTripStateBadge: View {
    private let state: ActiveTrip.State

    public init(state: ActiveTrip.State) { self.state = state }

    public var body: some View {
        Label(title, systemImage: systemImage)
            .font(.headline)
            .foregroundStyle(foregroundStyle)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(foregroundStyle.opacity(0.12), in: Capsule())
            .accessibilityIdentifier(EVAccessibilityID.ActiveTrip.stateBadge.rawValue)
    }

    private var title: String {
        switch state {
        case .preparing: String(localized: "activeTrip.state.preparing", bundle: .module)
        case .driving: String(localized: "activeTrip.state.driving", bundle: .module)
        case .approachingCharger: String(localized: "activeTrip.state.approaching", bundle: .module)
        case .charging: String(localized: "activeTrip.state.charging", bundle: .module)
        case .paused: String(localized: "activeTrip.state.paused", bundle: .module)
        case .arrived: String(localized: "activeTrip.state.arrived", bundle: .module)
        case .abandoned: String(localized: "activeTrip.state.abandoned", bundle: .module)
        }
    }

    private var systemImage: String {
        switch state {
        case .preparing: "hourglass"
        case .driving: "car.fill"
        case .approachingCharger: "bolt.car.fill"
        case .charging: "bolt.fill"
        case .paused: "pause.fill"
        case .arrived: "checkmark.circle.fill"
        case .abandoned: "xmark.circle.fill"
        }
    }

    private var foregroundStyle: Color {
        switch state {
        case .arrived: .green
        case .abandoned: .secondary
        case .approachingCharger, .charging: .orange
        default: .accentColor
        }
    }
}
