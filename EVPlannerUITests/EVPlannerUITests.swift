//
//  EVPlannerUITests.swift
//  EVPlannerUITests
//

import XCTest
import EVAppComposition

final class EVPlannerUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The map-first shell's golden-path chrome (`docs/ui/UI_VISION.md`:
    /// map, search field, profile button, adaptive sheet - no tab bar, no
    /// dashboard, no formlike start screen) exists at launch, selected by
    /// real `EVAccessibilityID` identifiers (never visible text, which
    /// breaks under localization per `07-TESTING-STRATEGY.md`). Deliberately
    /// does not perform a live search/plan - both require real MapKit
    /// network access, which this project keeps out of `verify.sh`'s
    /// mandatory gate (the same Tier-C discipline Slice 4 established for
    /// live-provider tests).
    @MainActor
    func testMapFirstShellGoldenPathElementsExist() throws {
        let app = XCUIApplication()
        app.launch()
        dismissLocationPrompt()

        let map = app.descendants(matching: .any)[EVAccessibilityID.Shell.map.rawValue]
        XCTAssertTrue(map.waitForExistence(timeout: 5))

        let sheetContainer = app.descendants(matching: .any)[EVAccessibilityID.Shell.sheetContainer.rawValue]
        XCTAssertTrue(sheetContainer.waitForExistence(timeout: 5))

        let searchField = app.descendants(matching: .any)[EVAccessibilityID.Shell.searchField.rawValue]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))

        // Compact-width iPhone: a dedicated button beside the search field
        // inside the Bottom Sheet's header row (newest target
        // mockup). Regular-width platforms expose the
        // same ID as a native sidebar entry above browse content.
        let profileButton = app.descendants(matching: .any)[EVAccessibilityID.Shell.profileButton.rawValue]
        XCTAssertTrue(profileButton.waitForExistence(timeout: 5))
    }

    /// Tapping the profile button opens Profile - deterministic and
    /// network-free, since `ProfileModel.load()` reads only local
    /// persistence (`VehicleProfileRepository`/`PersonalTariffRepository`/
    /// `CountryChargingPolicyRepository`), never a live provider.
    @MainActor
    func testProfileButtonOpensProfileSheet() throws {
        let app = XCUIApplication()
        app.launch()
        dismissLocationPrompt()

        let profileButton = app.descendants(matching: .any)[EVAccessibilityID.Shell.profileButton.rawValue]
        XCTAssertTrue(profileButton.waitForExistence(timeout: 5))
        profileButton.tap()

        let profileContainer = app.descendants(matching: .any)[EVAccessibilityID.Profile.container.rawValue]
        XCTAssertTrue(profileContainer.waitForExistence(timeout: 5))
    }

    /// A car entered in the profile is still there, and still chosen, after a
    /// relaunch. Local persistence only, no provider.
    @MainActor
    func testAddedCarIsSavedAcrossRelaunch() throws {
        let app = XCUIApplication()
        app.launch()
        dismissLocationPrompt()
        let name = "UI test car \(UUID().uuidString.prefix(6))"
        openVehicleList(app)

        element(app, .vehicleAddButton).tap()
        type(name, into: element(app, .vehicleNameField))
        type("77", into: element(app, .vehicleBatteryField))
        type("18", into: element(app, .vehicleConsumptionField))
        type("170", into: element(app, .vehicleDCPowerField))
        element(app, .vehicleSaveButton).tap()

        let row = app.buttons.matching(identifier: EVAccessibilityID.Profile.vehicleRow.rawValue)
            .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.isSelected)

        app.terminate()
        app.launch()
        openVehicleList(app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.isSelected)
    }

    /// Neither a swipe nor "cancel" may drop typed input without asking.
    @MainActor
    func testCarFormKeepsInputUntilDiscardIsConfirmed() throws {
        let app = XCUIApplication()
        app.launch()
        dismissLocationPrompt()
        openVehicleList(app)
        element(app, .vehicleAddButton).tap()
        let field = element(app, .vehicleNameField)
        type("Draft", into: field)

        app.navigationBars.containing(.button, identifier: EVAccessibilityID.Profile.vehicleSaveButton.rawValue)
            .firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        XCTAssertFalse(field.waitForNonExistence(timeout: 2), "A swipe dropped the input")

        app.buttons["profile.vehicle.cancelButton"].tap()
        let discard = app.buttons["profile.vehicle.discardButton"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 3), "Cancel did not ask")
        discard.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    }

    /// The map runs under the status bar, its controls must not.
    @MainActor
    func testMapStyleButtonStaysBelowStatusBar() throws {
        let app = XCUIApplication()
        app.launch()
        dismissLocationPrompt()
        let button = app.descendants(matching: .any)
            .matching(identifier: EVAccessibilityID.Shell.mapModeButton.rawValue).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        let statusBar = XCUIApplication(bundleIdentifier: "com.apple.springboard").statusBars.firstMatch
        XCTAssertTrue(statusBar.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(button.frame.minY, statusBar.frame.maxY)
        let location = app.descendants(matching: .any)
            .matching(identifier: EVAccessibilityID.Shell.locationButton.rawValue).firstMatch
        XCTAssertTrue(location.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(location.frame.minY, statusBar.frame.maxY)
        XCTAssertFalse(location.frame.intersects(button.frame), "The two map controls overlap")
    }

    /// Destination choice to chosen alternative against the live providers,
    /// with screenshots. Opt-in (`TEST_RUNNER_EVPLANNER_LIVE=1`): it needs
    /// network, a simulated location and a station API key.
    @MainActor
    func testLiveDestinationAndAlternativeShareOneRun() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["EVPLANNER_LIVE"] == "1", "live providers")
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        dismissLocationPrompt()
        addCarIfMissing(app)

        let search = app.descendants(matching: .any)
            .matching(identifier: EVAccessibilityID.Shell.searchField.rawValue).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("Nürnberg\n")
        let result = app.buttons.matching(identifier: EVAccessibilityID.Planning.searchResultRow.rawValue).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 20))
        result.tap()

        let edit = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "bearbeiten")).firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 180), "No planned route")
        sleep(3)
        attach(app, "1-summary")
        edit.tap()

        let rows = app.descendants(matching: .any)
            .matching(identifier: EVAccessibilityID.Planning.itineraryRow.rawValue)
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        let alternative = rows.matching(NSPredicate(format: "label == %@", "Alternative Route")).firstMatch
        for _ in 0..<8 where !alternative.isHittable { app.swipeUp() }
        XCTAssertTrue(alternative.isHittable, "No alternative offered")
        attach(app, "3-before-choice")
        let before = String(describing: alternative.value ?? "")
        alternative.tap()

        let chosen = rows.matching(NSPredicate(format: "label == %@ AND value == %@", "Ausgewählte Route", before)).firstMatch
        XCTAssertTrue(chosen.waitForExistence(timeout: 180), "The alternative was not planned")
        attach(app, "4-after-choice")
        let done = app.buttons["Fertig"].firstMatch
        for _ in 0..<8 where !done.isHittable { app.swipeDown() }
        done.tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 10))
        sleep(3)
        attach(app, "5-summary-after")
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func addCarIfMissing(_ app: XCUIApplication) {
        openVehicleList(app)
        let rows = app.buttons.matching(identifier: EVAccessibilityID.Profile.vehicleRow.rawValue)
        if !rows.firstMatch.waitForExistence(timeout: 2) {
            element(app, .vehicleAddButton).tap()
            type("Testauto", into: element(app, .vehicleNameField))
            type("58", into: element(app, .vehicleBatteryField))
            type("18", into: element(app, .vehicleConsumptionField))
            type("150", into: element(app, .vehicleDCPowerField))
            element(app, .vehicleSaveButton).tap()
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        }
        app.terminate()
        app.launch()
    }

    /// A fresh install asks for the location. While that prompt is up the map
    /// shows a whole continent and element queries time out.
    @MainActor
    private func dismissLocationPrompt() {
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons
            .matching(NSPredicate(format: "label IN %@", ["Allow While Using App", "Beim Verwenden der App erlauben"]))
            .firstMatch
        if allow.waitForExistence(timeout: 5) { allow.tap() }
    }

    @MainActor
    private func openVehicleList(_ app: XCUIApplication) {
        let profileButton = app.descendants(matching: .any)[EVAccessibilityID.Shell.profileButton.rawValue]
        XCTAssertTrue(profileButton.waitForExistence(timeout: 5))
        profileButton.tap()
        let vehicles = element(app, .vehiclesSection)
        XCTAssertTrue(vehicles.waitForExistence(timeout: 5))
        vehicles.tap()
        XCTAssertTrue(element(app, .vehicleAddButton).waitForExistence(timeout: 5))
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ id: EVAccessibilityID.Profile) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id.rawValue).firstMatch
    }

    @MainActor
    private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
