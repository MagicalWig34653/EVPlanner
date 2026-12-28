import SwiftUI

/// The app's map-first shell: a full-bleed map slot plus a persistent
/// sidebar slot and a contextual inspector slot — `docs/ui/UI_VISION.md`'s
/// "Karte ist immer Mittelpunkt" with no tab bar, no dashboard, no formlike
/// start screen. Generic over all three slots: this type knows nothing about
/// routes, charging stations, or any other domain type (`EVDesignSystem` may
/// only import `EVCore`, never `EVDomain` — ADR-0022) — callers in
/// `EVFeaturePlanning` supply the map layer, sidebar (start/search content),
/// and inspector (route preview/edit, station detail, active navigation)
/// content.
///
/// iPhone (compact width): a single persistent, non-dismissible bottom sheet
/// (`.sheet` + `.presentationDetents` + `.interactiveDismissDisabled()` is
/// the standard SwiftUI technique for an Apple-Maps-style sheet that is
/// always present but never covers the full screen at its smallest detent)
/// shows `inspector` when `isInspectorPresented` is true, `sidebar`
/// otherwise — there is no room for two simultaneous panels on this size
/// class. iPad in a regular-width layout, and macOS unconditionally (no
/// `horizontalSizeClass` there — the only `#if os(macOS)` in this shell),
/// use a native `NavigationSplitView` (`sidebar` as the split-view sidebar,
/// `map` as its detail) with `.inspector(isPresented:)` layering `inspector`
/// over the detail's trailing edge — ADR-0028.
public struct EVMapSheetShell<SidebarContent: View, MapContent: View, InspectorContent: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Binding private var detent: EVSheetDetent
    private let allowedDetents: Set<EVSheetDetent>
    private let mapContent: MapContent
    @Binding private var isInspectorPresented: Bool
    private let sidebarContent: SidebarContent
    private let inspectorContent: InspectorContent

    public init(
        detent: Binding<EVSheetDetent>,
        isInspectorPresented: Binding<Bool>,
        allowedDetents: Set<EVSheetDetent> = Set(EVSheetDetent.allCases),
        @ViewBuilder sidebar: () -> SidebarContent,
        @ViewBuilder map: () -> MapContent,
        @ViewBuilder inspector: () -> InspectorContent
    ) {
        self._detent = detent
        self._isInspectorPresented = isInspectorPresented
        self.allowedDetents = allowedDetents
        self.mapContent = map()
        self.sidebarContent = sidebar()
        self.inspectorContent = inspector()
    }

    /// Bridges the domain-facing `EVSheetDetent` binding to the raw
    /// `PresentationDetent` selection `.presentationDetents(_:selection:)`
    /// needs. A system-driven detent change (the user dragging the sheet)
    /// that lands exactly on one of `allowedDetents`' heights updates
    /// `detent`; one that doesn't (mid-drag) is ignored rather than
    /// desyncing the model from an unrepresentable value.
    private var presentationDetentBinding: Binding<PresentationDetent> {
        Binding(
            get: { detent.presentationDetent },
            set: { newValue in
                if let matched = allowedDetents.first(where: { $0.presentationDetent == newValue }) {
                    detent = matched
                }
            }
        )
    }

    public var body: some View {
        if usesLeadingColumnLayout {
            leadingColumnLayout
        } else {
            bottomSheetLayout
        }
    }

    private var usesLeadingColumnLayout: Bool {
        #if os(macOS)
        true
        #else
        horizontalSizeClass == .regular
        #endif
    }

    private var bottomSheetLayout: some View {
        mapContent
            // `.accessibilityElement(children: .contain)` is required, not
            // optional polish: applying `.accessibilityIdentifier` directly
            // to a composite view without it collapses every descendant's
            // own accessibility identifier into this one (observed
            // empirically via a UI-test accessibility-tree dump — the
            // recenter button and every element inside the sheet all
            // inherited their container's identifier instead of their own
            // until `.contain` was added here).
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(EVAccessibilityID.Shell.map.rawValue)
            .sheet(isPresented: .constant(true)) {
                Group { if isInspectorPresented { inspectorContent } else { sidebarContent } }
                    .presentationDetents(
                        Set(allowedDetents.map(\.presentationDetent)),
                        selection: presentationDetentBinding
                    )
                    .presentationBackgroundInteraction(.enabled)
                    .interactiveDismissDisabled()
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(EVAccessibilityID.Shell.sheetContainer.rawValue)
            }
    }

    private var leadingColumnLayout: some View {
        NavigationSplitView {
            sidebarContent
                .navigationSplitViewColumnWidth(min: 280, ideal: 340, max: 420)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(EVAccessibilityID.Shell.sheetContainer.rawValue)
        } detail: {
            mapContent
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(EVAccessibilityID.Shell.map.rawValue)
                .inspector(isPresented: $isInspectorPresented) { inspectorContent }
        }
    }
}
