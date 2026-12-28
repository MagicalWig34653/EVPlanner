import SwiftUI
import EVCore
import EVDomain
import EVDesignSystem

public struct ProfileSheetView<SavedRoutesDestination: View>: View {
    @Bindable private var model: ProfileModel
    private let savedRoutesDestination: SavedRoutesDestination
    @Environment(\.dismiss) private var dismiss
    @State private var showsVehicles = false
    @State private var didOpenVehicles = false
    private let opensVehicles: Bool
    @State private var vehicleForm: VehicleFormRequest?

    /// - Parameter opensVehicles: Starts on the vehicle list, for callers
    ///   that send the user here to set up a car.
    public init(model: ProfileModel, opensVehicles: Bool = false, @ViewBuilder savedRoutes: () -> SavedRoutesDestination) {
        self.model = model
        self.opensVehicles = opensVehicles
        self.savedRoutesDestination = savedRoutes()
    }

    public var body: some View {
        NavigationStack {
            content.navigationTitle(String(localized: "profile.title", bundle: .module))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(EVAccessibilityID.Profile.container.rawValue)
                .task {
                    if model.state == .idle { await model.load() }
                    // `navigationDestination(isPresented:)` ignores an initial `true`.
                    // Only once: this task runs again on the way back.
                    if opensVehicles, !didOpenVehicles {
                        didOpenVehicles = true
                        showsVehicles = true
                    }
                }
                .refreshable { await model.load() }
                .navigationDestination(isPresented: $showsVehicles) { vehiclesScreen }
                // A macOS sheet has no swipe-to-dismiss.
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "profile.done", bundle: .module)) { dismiss() }
                            .accessibilityIdentifier(EVAccessibilityID.Profile.doneButton.rawValue)
                    }
                }
                // A `savePreferences()` failure previously updated
                // `preferencesSaveError` with no view ever reading it — the
                // Save button looked like it worked even when the write
                // failed. Matches this codebase's established rule that a
                // persistence failure must surface, never be silently
                // swallowed (see `AppRootView`'s `app.error.persistFailed`).
                .alert(
                    String(localized: "profile.save.error.title", bundle: .module),
                    isPresented: Binding(get: { model.preferencesSaveError != nil }, set: { if !$0 { model.clearSaveError() } }),
                    presenting: model.preferencesSaveError
                ) { _ in
                    Button(String(localized: "profile.save.error.dismiss", bundle: .module), role: .cancel) {}
                } message: { message in
                    Text(message)
                }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 520)
        #endif
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .idle, .loading: EVLoadingStateView()
        case let .failed(message): EVErrorStateView(message: message, retryAction: { Task { await model.load() } })
        case .loaded:
            List {
                Button { showsVehicles = true } label: {
                    EVDisclosureRow(String(localized: "profile.vehicles.title", bundle: .module), subtitle: model.vehicles.first { $0.id == model.selectedVehicleID }?.name, systemImage: "car.fill")
                }
                .buttonStyle(.plain)
                .accessibilityHint(String(localized: "profile.open.hint", bundle: .module))
                .accessibilityIdentifier(EVAccessibilityID.Profile.vehiclesSection.rawValue)
                destinationRow(String(localized: "profile.charging.title", bundle: .module), icon: "bolt.fill", id: EVAccessibilityID.Profile.chargingSettingsSection.rawValue) { chargingScreen }
                destinationRow(String(localized: "profile.navigation", bundle: .module), icon: "location.fill", id: EVAccessibilityID.Profile.navigationSection.rawValue) { navigationScreen }
                NavigationLink(destination: savedRoutesDestination) { EVDisclosureRow(String(localized: "profile.savedRoutes", bundle: .module), systemImage: "bookmark.fill", showsChevron: false) }
                    .accessibilityIdentifier(EVAccessibilityID.Profile.savedRoutesSection.rawValue)
                destinationRow(String(localized: "profile.places", bundle: .module), icon: "star.fill", id: EVAccessibilityID.Profile.placesSection.rawValue) { savedPlacesScreen }
                destinationRow(String(localized: "profile.appSettings", bundle: .module), icon: "gearshape.fill", id: EVAccessibilityID.Profile.appSettingsScreen.rawValue) { appSettingsScreen }
            }
        }
    }

    private func destinationRow<Destination: View>(_ title: String, icon: String, id: String, @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination()) { EVDisclosureRow(title, systemImage: icon, showsChevron: false) }
            .accessibilityLabel(title).accessibilityHint(String(localized: "profile.open.hint", bundle: .module)).accessibilityIdentifier(id)
    }

    private var vehiclesScreen: some View {
        List {
            Section {
                if model.vehicles.isEmpty { Text(String(localized: "profile.vehicles.empty", bundle: .module)).foregroundStyle(.secondary) }
                ForEach(model.vehicles) { vehicle in vehicleRow(vehicle) }
                Button {
                    vehicleForm = VehicleFormRequest(vehicle: nil)
                } label: {
                    Label(String(localized: "profile.vehicles.add", bundle: .module), systemImage: "plus")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier(EVAccessibilityID.Profile.vehicleAddButton.rawValue)
            } footer: {
                if !model.vehicles.isEmpty { Text(String(localized: "profile.vehicles.help", bundle: .module)) }
            }
        }
        .navigationTitle(String(localized: "profile.vehicles.title", bundle: .module))
        .sheet(item: $vehicleForm) { request in VehicleFormView(model: model, vehicle: request.vehicle) }
    }

    private func vehicleRow(_ vehicle: VehicleProfile) -> some View {
        let isSelected = model.selectedVehicleID == vehicle.id
        return HStack(spacing: Spacing.s) {
            Button {
                Task { await model.selectVehicle(id: vehicle.id) }
            } label: {
                HStack(spacing: Spacing.s) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(vehicle.name)
                        Text(verbatim: "\(EnergyFormatter().string(from: vehicle.usableBatteryCapacity)) · \(PowerFormatter().string(from: vehicle.dcChargeLimit))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier(EVAccessibilityID.Profile.vehicleRow.rawValue)
            Button(String(localized: "profile.vehicle.edit", bundle: .module)) { vehicleForm = VehicleFormRequest(vehicle: vehicle) }
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
                .accessibilityIdentifier(EVAccessibilityID.Profile.vehicleEditButton.rawValue)
        }
    }

    private var chargingScreen: some View {
        List {
            Section(String(localized: "profile.tariffs", bundle: .module)) {
                if model.tariffs.isEmpty { Text(String(localized: "profile.tariffs.empty", bundle: .module)).foregroundStyle(.secondary) }
                ForEach(model.tariffs) { tariff in LabeledContent(tariff.organization.displayName, value: tariff.countryScope?.raw ?? String(localized: "profile.global", bundle: .module)) }
            }
            Section(String(localized: "profile.countryPolicies", bundle: .module)) {
                if model.countryPolicies.isEmpty { Text(String(localized: "profile.policies.empty", bundle: .module)).foregroundStyle(.secondary) }
                ForEach(model.countryPolicies) { policy in LabeledContent(policy.country.raw, value: policy.preferred.count.formatted()) }
            }
        }.navigationTitle(String(localized: "profile.charging.title", bundle: .module))
    }

    private var navigationScreen: some View {
        Form {
            Picker(String(localized: "profile.navigation.optimization", bundle: .module), selection: optimizationBinding) {
                ForEach([OptimizationProfile.fastest, .cheapest, .balanced, .fewestStops]) { profile in Text(localizedProfileName(profile.id)).tag(Optional(profile.id)) }
            }
            .accessibilityIdentifier(EVAccessibilityID.Profile.optimizationPicker.rawValue)
            LabeledContent(String(localized: "profile.navigation.minimumSoC", bundle: .module), value: model.preferences.navigation.minimumStateOfCharge.percentage.formatted(.number.precision(.fractionLength(0))) + "%")
            Slider(value: minimumSoCBinding, in: 0...50, step: 1).accessibilityLabel(String(localized: "profile.navigation.minimumSoC", bundle: .module)).accessibilityIdentifier(EVAccessibilityID.Profile.minimumSoCSlider.rawValue)
            Picker(String(localized: "profile.navigation.minimumPower", bundle: .module), selection: minimumPowerBinding) {
                Text(String(localized: "profile.navigation.power.any", bundle: .module)).tag(Optional<Double>.none)
                ForEach([50.0, 100, 150, 250], id: \.self) { value in Text("\(value.formatted()) kW").tag(Optional(value)) }
            }
            .accessibilityIdentifier(EVAccessibilityID.Profile.minimumPowerPicker.rawValue)
            Toggle(String(localized: "profile.navigation.avoidTolls", bundle: .module), isOn: $model.preferences.navigation.avoidsTolls)
                .accessibilityIdentifier(EVAccessibilityID.Profile.avoidsTollsToggle.rawValue)
            Toggle(String(localized: "profile.navigation.avoidHighways", bundle: .module), isOn: $model.preferences.navigation.avoidsHighways)
                .accessibilityIdentifier(EVAccessibilityID.Profile.avoidsHighwaysToggle.rawValue)
        }
        .navigationTitle(String(localized: "profile.navigation", bundle: .module))
        .accessibilityElement(children: .contain).accessibilityIdentifier(EVAccessibilityID.Profile.navigationScreen.rawValue)
        .toolbar { Button(String(localized: "profile.save", bundle: .module)) { Task { await model.savePreferences() } }.accessibilityLabel(String(localized: "profile.save", bundle: .module)).accessibilityIdentifier(EVAccessibilityID.Profile.navigationSaveButton.rawValue) }
    }

    private var savedPlacesScreen: some View {
        List { EVUnavailableSection(title: String(localized: "profile.places", bundle: .module), message: String(localized: "profile.places.empty", bundle: .module), systemImage: "star") }
            .navigationTitle(String(localized: "profile.places", bundle: .module)).accessibilityElement(children: .contain).accessibilityIdentifier(EVAccessibilityID.Profile.savedPlacesScreen.rawValue)
    }

    private var appSettingsScreen: some View {
        Form {
            Section(String(localized: "profile.map.title", bundle: .module)) {
                Picker(String(localized: "profile.map.style", bundle: .module), selection: $model.preferences.map.displayMode) {
                    Text(String(localized: "profile.map.standard", bundle: .module)).tag(MapDisplayMode.standard)
                    Text(String(localized: "profile.map.hybrid", bundle: .module)).tag(MapDisplayMode.hybrid)
                }
                .accessibilityIdentifier(EVAccessibilityID.Profile.mapStylePicker.rawValue)
                Toggle(String(localized: "profile.map.traffic", bundle: .module), isOn: $model.preferences.map.showsTraffic)
                    .accessibilityIdentifier(EVAccessibilityID.Profile.trafficToggle.rawValue)
            }
            Section(String(localized: "profile.about.title", bundle: .module)) {
                LabeledContent(String(localized: "profile.version", bundle: .module), value: appVersion)
                Text(String(localized: "profile.systemSettings.note", bundle: .module)).foregroundStyle(.secondary)
                Text(String(localized: "profile.attribution", bundle: .module)).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(String(localized: "profile.appSettings", bundle: .module))
        .accessibilityElement(children: .contain).accessibilityIdentifier(EVAccessibilityID.Profile.appSettingsScreen.rawValue)
        .toolbar { Button(String(localized: "profile.save", bundle: .module)) { Task { await model.savePreferences() } }.accessibilityLabel(String(localized: "profile.save", bundle: .module)).accessibilityIdentifier(EVAccessibilityID.Profile.appSettingsSaveButton.rawValue) }
    }

    private var optimizationBinding: Binding<String?> { Binding(get: { model.preferences.navigation.defaultOptimizationProfileID }, set: { model.preferences.navigation.defaultOptimizationProfileID = $0 }) }
    private var minimumSoCBinding: Binding<Double> { Binding(get: { model.preferences.navigation.minimumStateOfCharge.percentage }, set: { model.preferences.navigation.minimumStateOfCharge = StateOfCharge(percentage: $0) }) }
    private var minimumPowerBinding: Binding<Double?> { Binding(get: { model.preferences.navigation.minimumStationPower?.kilowatts }, set: { model.preferences.navigation.minimumStationPower = $0.map(Power.kilowatts) }) }
    private func localizedProfileName(_ id: String) -> String { String(localized: String.LocalizationValue("profile.optimization.\(id)"), bundle: .module) }
    private var appVersion: String { "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"))" }
}

private struct VehicleFormRequest: Identifiable {
    let id = UUID()
    let vehicle: VehicleProfile?
}

#Preview { ProfileSheetView(model: ProfileFixtures.profileModel()) { Text(verbatim: "Saved Routes") } }
