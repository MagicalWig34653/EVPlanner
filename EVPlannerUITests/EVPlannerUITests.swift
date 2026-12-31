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

    /// iPad and Mac keep the search usable during a trip: neither a refused
    /// second start nor planning ahead may strand the running trip. Opt-in
    /// like the other live test, and only for the sidebar layout.
    @MainActor
    func testRunningTripStaysReachableNextToPlanning() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["EVPLANNER_LIVE"] == "1", "live providers")
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "sidebar layout")
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        dismissLocationPrompt()
        XCUIDevice.shared.orientation = .landscapeLeft
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        addCarIfMissing(app)
        let end = app.buttons["Fahrt beenden"].firstMatch
        // A trip left over from an earlier run would refuse the first start.
        if end.waitForExistence(timeout: 3) { endTrip(app) }

        let go = plan(app, "Potsdam")
        go.tap()
        XCTAssertTrue(end.waitForExistence(timeout: 30), "No running trip")
        let rows = app.buttons.matching(identifier: EVAccessibilityID.Library.row.rawValue)
        let active = rows.matching(NSPredicate(format: "value CONTAINS %@", "Aktiv")).firstMatch
        XCTAssertTrue(active.waitForExistence(timeout: 10), "The started trip is not listed as active")
        sleep(3)
        reveal(rows.firstMatch)
        attachScreen("1-trip-running")

        plan(app, "Leipzig").tap()
        let back = app.buttons["Zur laufenden Fahrt"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 30), "The second start was not refused")
        sleep(2)
        attachScreen("2-second-start-refused")

        // Planning on without dismissing the notice: "Los" must still answer.
        plan(app, "Dresden").tap()
        // Not the button: the sidebar row carries the same label.
        let notice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Es läuft schon eine Fahrt")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 10), "The repeated start got no answer")
        _ = plan(app, "Leipzig")
        app.buttons.matching(identifier: EVAccessibilityID.Shell.backToTripButton.rawValue).firstMatch.tap()
        XCTAssertTrue(end.waitForExistence(timeout: 10), "An old notice hides the running trip")
        plan(app, "Dresden").tap()
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        XCTAssertTrue(end.waitForExistence(timeout: 10), "The running trip is gone")
        sleep(2)
        reveal(rows.firstMatch)
        attachScreen("3-back-on-trip")

        _ = plan(app, "Dresden")
        let row = app.buttons.matching(identifier: EVAccessibilityID.Shell.backToTripButton.rawValue).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "No way back from planning")
        sleep(2)
        attachScreen("4-planning-next-to-trip")
        row.tap()
        XCTAssertTrue(end.waitForExistence(timeout: 10))
        sleep(2)
        attachScreen("4b-back-by-row")
        endTrip(app)
        XCTAssertTrue(active.waitForNonExistence(timeout: 10), "The ended trip is still listed as active")
        let emptyMap = app.descendants(matching: .any).matching(NSPredicate(format: "value BEGINSWITH %@", "0 Routen")).firstMatch
        XCTAssertTrue(emptyMap.waitForExistence(timeout: 10), "A discarded route stays on the map")
        sleep(2)
        reveal(rows.firstMatch)
        attachScreen("5-trip-ended")

        // The next trip starts without an error, and ending it leaves
        // nothing behind after a relaunch.
        plan(app, "Potsdam").tap()
        XCTAssertTrue(end.waitForExistence(timeout: 30), "The next trip did not start")
        attachScreen("6-next-trip-running")
        endTrip(app)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 10))
        sleep(5)
        XCTAssertFalse(end.exists, "An ended trip came back")
        attachScreen("7-relaunched")
    }

    /// Searches a destination and returns the start button of its route.
    @MainActor
    private func plan(_ app: XCUIApplication, _ destination: String) -> XCUIElement {
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        if let typed = search.value as? String, !typed.isEmpty, typed != search.placeholderValue {
            search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed.count))
        }
        search.typeText("\(destination)\n")
        let result = app.buttons.matching(identifier: EVAccessibilityID.Planning.searchResultRow.rawValue).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 20))
        result.tap()
        let go = app.buttons["Los"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 180), "No planned route to \(destination)")
        return go
    }

    /// Scrolls the short sidebar list until the row's status line is readable.
    @MainActor
    private func reveal(_ row: XCUIElement) {
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -45)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(1)
    }

    /// The whole screen: `app.screenshot()` crops a rotated iPad.
    @MainActor
    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func endTrip(_ app: XCUIApplication) {
        app.buttons["Fahrt beenden"].firstMatch.tap()
        sleep(1)
        app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Fahrt beenden", "activeTrip.abandon.button"))
            .firstMatch.tap()
        let done = app.buttons["Fertig"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        done.tap()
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
