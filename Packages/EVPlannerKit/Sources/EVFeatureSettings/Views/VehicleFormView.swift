import SwiftUI
import EVCore
import EVDomain
import EVDesignSystem

/// Creates or changes one car. Presented as a sheet from the vehicle list.
struct VehicleFormView: View {
    @Environment(\.dismiss) private var dismiss
    private let model: ProfileModel
    private let vehicleID: VehicleProfileID?

    @State private var name: String
    @State private var battery: String
    @State private var consumption: String
    @State private var dcPower: String
    @State private var acPower: String
    @State private var connectors: Set<ConnectorType>
    @State private var isSaving = false
    @State private var isConfirmingDiscard = false
    /// What the form opened with, to tell whether closing it would lose input.
    @State private var originalFields: [String] = []
    @State private var originalConnectors: Set<ConnectorType> = []

    private var fields: [String] { [name, battery, consumption, dcPower, acPower] }
    private var isEdited: Bool { fields != originalFields || connectors != originalConnectors }

    init(model: ProfileModel, vehicle: VehicleProfile?) {
        self.model = model
        self.vehicleID = vehicle?.id
        let specification = vehicle?.specification
        _name = State(initialValue: specification?.name ?? "")
        _battery = State(initialValue: Self.text(specification?.usableBatteryCapacity.kilowattHours))
        _consumption = State(initialValue: Self.text(specification.map { $0.consumption.wattHoursPerKilometer / 10 }))
        _dcPower = State(initialValue: Self.text(Self.dcLimit(prefilledFrom: specification)))
        _acPower = State(initialValue: Self.text(Self.acLimit(prefilledFrom: specification)))
        _connectors = State(initialValue: specification?.connectors ?? [.ccs, .type2])
    }

    private static func text(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) } ?? ""
    }

    /// Comma and point both mean the decimal separator. A locale-aware parse
    /// would read "3.7" as 37 in German.
    static func number(_ text: String) -> Double {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    // A specification repeats one limit for the plug kind the car lacks, so
    // that value must not show up when the plug is switched on later.
    static func dcLimit(prefilledFrom specification: VehicleSpecification?) -> Double? {
        specification.flatMap { $0.hasDCConnector ? $0.dcChargeLimit.kilowatts : nil }
    }

    static func acLimit(prefilledFrom specification: VehicleSpecification?) -> Double {
        specification.flatMap { $0.hasACConnector ? $0.acChargeLimit.kilowatts : nil } ?? 11
    }

    private var specification: VehicleSpecification {
        VehicleSpecification(
            name: name,
            usableBatteryCapacity: .kilowattHours(Self.number(battery)),
            consumption: EnergyRate(wattHoursPerKilometer: Self.number(consumption) * 10),
            dcChargeLimit: .kilowatts(Self.number(dcPower)),
            acChargeLimit: .kilowatts(Self.number(acPower)),
            connectors: connectors
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text("vehicle.form.name"), text: $name, prompt: Text(text("vehicle.form.name.prompt")))
                        .accessibilityIdentifier(EVAccessibilityID.Profile.vehicleNameField.rawValue)
                } header: { Text(text("vehicle.form.name")) }
                Section {
                    numberRow("vehicle.form.battery", unit: "kWh", value: $battery, id: .vehicleBatteryField)
                    numberRow("vehicle.form.consumption", unit: "kWh/100 km", value: $consumption, id: .vehicleConsumptionField)
                } header: { Text(text("vehicle.form.energy")) } footer: { Text(text("vehicle.form.energy.help")) }
                Section {
                    plugToggle(.ccs, label: "CCS")
                    plugToggle(.type2, label: text("vehicle.form.plug.type2"))
                    plugToggle(.chademo, label: "CHAdeMO")
                } header: { Text(text("vehicle.form.plugs")) }
                if specification.hasDCConnector || specification.hasACConnector {
                    Section {
                        if specification.hasDCConnector { numberRow("vehicle.form.dcPower", unit: "kW", value: $dcPower, id: .vehicleDCPowerField) }
                        if specification.hasACConnector { numberRow("vehicle.form.acPower", unit: "kW", value: $acPower, id: .vehicleACPowerField) }
                    } header: { Text(text("vehicle.form.power")) } footer: { Text(text("vehicle.form.power.help")) }
                }
                if !specification.isValid {
                    Section { Text(text("vehicle.form.incomplete")).foregroundStyle(.secondary) }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(text(vehicleID == nil ? "vehicle.form.title.new" : "vehicle.form.title.edit"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(text("vehicle.form.cancel")) {
                        if isEdited { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .accessibilityIdentifier(EVAccessibilityID.Profile.vehicleCancelButton.rawValue)
                    .confirmationDialog(text("vehicle.form.discard.title"), isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                        Button(text("vehicle.form.discard"), role: .destructive) { dismiss() }
                            .accessibilityIdentifier(EVAccessibilityID.Profile.vehicleDiscardButton.rawValue)
                        Button(text("vehicle.form.keepEditing"), role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(text("profile.save")) {
                        isSaving = true
                        Task {
                            if await model.saveVehicle(specification, id: vehicleID) { dismiss() }
                            isSaving = false
                        }
                    }
                    .disabled(!specification.isValid || isSaving)
                    .accessibilityIdentifier(EVAccessibilityID.Profile.vehicleSaveButton.rawValue)
                }
            }
            .alert(text("profile.save.error.title"), isPresented: Binding(get: { model.preferencesSaveError != nil }, set: { if !$0 { model.clearSaveError() } })) {
                Button(text("profile.save.error.dismiss"), role: .cancel) {}
            } message: { Text(text("vehicle.form.saveFailed")) }
        }
        .interactiveDismissDisabled(isEdited)
        .onAppear {
            originalFields = fields
            originalConnectors = connectors
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 560)
        #endif
    }

    private func numberRow(_ key: String.LocalizationValue, unit: String, value: Binding<String>, id: EVAccessibilityID.Profile) -> some View {
        HStack(spacing: Spacing.xs) {
            Text(text(key)).accessibilityHidden(true)
            // The field takes all remaining width so it is easy to hit.
            TextField(text(key), text: value, prompt: Text(verbatim: "0"))
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, minHeight: 44)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .accessibilityLabel(Text(verbatim: "\(text(key)), \(unit)"))
                .accessibilityIdentifier(id.rawValue)
            Text(verbatim: unit).foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }

    private func plugToggle(_ type: ConnectorType, label: String) -> some View {
        Toggle(label, isOn: Binding(
            get: { connectors.contains(type) },
            set: { if $0 { connectors.insert(type) } else { connectors.remove(type) } }
        ))
    }

    private func text(_ key: String.LocalizationValue) -> String { String(localized: key, bundle: .module) }
}

#Preview { VehicleFormView(model: ProfileFixtures.profileModel(), vehicle: nil) }
