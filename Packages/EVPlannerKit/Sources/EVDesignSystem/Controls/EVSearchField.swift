import SwiftUI

/// Apple Maps–style search field — magnifying glass, text, clear button, and
/// an optional trailing slot (`docs/ui/UI_VISION.md`'s "Suchleiste" paired
/// with the "Profilbutton"). Submit-triggered, matching
/// `PlanningCanvasModel`'s existing submit-triggered search pattern rather
/// than searching on every keystroke.
public struct EVSearchField<Trailing: View>: View {
    @Binding private var text: String
    private let prompt: String
    private let onSubmit: () -> Void
    private let trailing: Trailing

    public init(
        text: Binding<String>,
        prompt: String,
        onSubmit: @escaping () -> Void = {},
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self._text = text
        self.prompt = prompt
        self.onSubmit = onSubmit
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(SemanticColor.secondaryText)
                .accessibilityHidden(true)

            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .submitLabel(.search)
                .onSubmit(onSubmit)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(SemanticColor.secondaryText)
                        // The icon's intrinsic size is well under the 44×44
                        // minimum touch target (review finding); a
                        // transparent frame enlarges the hit area only.
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "search.field.clear", bundle: .module))
            }

            trailing
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: 44)
        .background(SemanticColor.secondarySurface, in: Capsule())
        // Required, not optional polish: without `.contain`, a caller
        // applying its own `.accessibilityIdentifier`/`.accessibilityLabel`
        // to this whole view (as `BrowseSheetView`/`SearchResultsSheetView`
        // do, to identify the field itself) collapses the text field and
        // `trailing` slot's own identifiers into that one - observed
        // empirically via a UI-test accessibility-tree dump during the
        // map-first shell integration.
        .accessibilityElement(children: .contain)
    }
}

#Preview("EVSearchField — Light and Dark") {
    VStack(spacing: Spacing.m) {
        EVSearchField(
            text: .constant(""),
            prompt: "Search for a place or address",
            trailing: {
                Image(systemName: "person.crop.circle.fill")
            }
        )
        EVSearchField(text: .constant("Hamburg"), prompt: "Search for a place or address")
    }
    .padding(Spacing.m)
    .environment(\.colorScheme, .light)
}
