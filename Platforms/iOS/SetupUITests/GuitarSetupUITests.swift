import XCTest

final class GuitarSetupUITests: XCTestCase {
    @MainActor
    func testSetupRestoresActionReading() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenToolkitGuide", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

        func capture(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }

        func openSetup() {
            app.launch()
            let practice = app.buttons["Practice"].firstMatch
            XCTAssertTrue(practice.waitForExistence(timeout: 15))
            if !practice.isHittable { app.buttons["Tuner"].firstMatch.swipeLeft() }
            practice.tap()
            let setup = app.descendants(matching: .any)["setup.open"].firstMatch
            XCTAssertTrue(setup.waitForExistence(timeout: 10))
            setup.tap()
            XCTAssertTrue(app.buttons["setup.action"].waitForExistence(timeout: 10))
        }

        openSetup()
        capture("01-setup")
        app.buttons["setup.action"].tap()
        let bass = app.textFields["setup.bass"]
        XCTAssertTrue(bass.waitForExistence(timeout: 5))
        // Vary readings on repeated local runs to rule out a stale value.
        let prior = bass.value as? String ?? ""
        let reading = prior == "2.4" ? "2.2" : "2.4"
        bass.tap()
        if prior == "2.4" || prior == "2.2" {
            bass.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: prior.count))
        }
        bass.typeText(reading)
        XCTAssertEqual(bass.value as? String, reading)
        capture("02-reading")
        app.terminate()
        openSetup()
        XCTAssertTrue(bass.waitForExistence(timeout: 5), "String height should reopen automatically")
        XCTAssertEqual(bass.value as? String, reading)
        capture("03-restored")

        // Exercise the actual recommendation surface with Winston’s 2 mm example.
        app.buttons["setup.relief"].tap()
        let gap = app.textFields["setup.gap"]
        XCTAssertTrue(gap.waitForExistence(timeout: 5))
        if !gap.isHittable { app.swipeUp() }
        let oldGap = gap.value as? String ?? ""
        gap.tap()
        if !oldGap.isEmpty && oldGap != "—" {
            gap.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: oldGap.count))
        }
        gap.typeText("2")
        XCTAssertEqual(gap.value as? String, "2")
        let warning = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Unusually large gap")).firstMatch
        if !warning.exists { app.swipeUp() }
        XCTAssertTrue(warning.waitForExistence(timeout: 5), "A 2 mm gap must show remeasurement and truss-rod guidance")
        capture("04-large-relief-warning")
    }
}
