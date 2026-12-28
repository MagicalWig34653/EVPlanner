import SwiftUI
import EVDesignSystem
import EVDomain

public struct ActiveTripActionBar: View {
    private let state: ActiveTrip.State
    private let canReplan: Bool
    private let pause: () -> Void
    private let resume: () -> Void
    private let abandon: () -> Void
    private let replan: () -> Void
    @State private var showsAbandonConfirmation = false

    public init(
        state: ActiveTrip.State,
        canReplan: Bool,
        pause: @escaping () -> Void,
        resume: @escaping () -> Void,
        abandon: @escaping () -> Void,
        replan: @escaping () -> Void
    ) {
        self.state = state
        self.canReplan = canReplan
        self.pause = pause
        self.resume = resume
        self.abandon = abandon
        self.replan = replan
    }

    public var body: some View {
        VStack(spacing: Spacing.s) {
            if case .paused = state {
                Button(String(localized: "activeTrip.action.resume", bundle: .module), action: resume)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier(EVAccessibilityID.ActiveTrip.resumeButton.rawValue)
            } else if isPausable {
                Button(String(localized: "activeTrip.action.pause", bundle: .module), action: pause)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier(EVAccessibilityID.ActiveTrip.pauseButton.rawValue)
            }

            if !isTerminal {
                Button(String(localized: "activeTrip.action.replan", bundle: .module), action: replan)
                    .buttonStyle(.bordered)
                    .disabled(!canReplan)
                    .accessibilityHint(canReplan
                        ? String(localized: "activeTrip.action.replan.hint", bundle: .module)
                        : String(localized: "activeTrip.action.replan.unavailableHint", bundle: .module))
                    .accessibilityIdentifier(EVAccessibilityID.ActiveTrip.replanButton.rawValue)

                Button(String(localized: "activeTrip.action.abandon", bundle: .module), role: .destructive) {
                    showsAbandonConfirmation = true
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(EVAccessibilityID.ActiveTrip.abandonButton.rawValue)
            }
        }
        .frame(maxWidth: .infinity)
        .confirmationDialog(
            String(localized: "activeTrip.abandon.confirm.title", bundle: .module),
            isPresented: $showsAbandonConfirmation,
            titleVisibility: .visible
        ) {
            Button(String(localized: "activeTrip.abandon.confirm.action", bundle: .module), role: .destructive, action: abandon)
            Button(String(localized: "activeTrip.abandon.confirm.cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text(String(localized: "activeTrip.abandon.confirm.message", bundle: .module))
        }
    }

    private var isPausable: Bool {
        switch state {
        case .driving, .approachingCharger, .charging: true
        default: false
        }
    }

    private var isTerminal: Bool { state == .arrived || state == .abandoned }
}
