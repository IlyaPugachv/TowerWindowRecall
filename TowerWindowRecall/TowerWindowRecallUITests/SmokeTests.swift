import XCTest

final class SmokeTests: XCTestCase {
    @MainActor
    func testLaunchAndExposeInterface() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "TowerWindowRecall.TowerWindowRecall")
        app.launch()
        defer { app.terminate() }

        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                app.buttons["Next"].exists || app.staticTexts["TOWER YARD"].exists
                    || app.staticTexts["Tower Yard"].exists
            },
            object: nil
        )
        let result = XCTWaiter.wait(for: [ready], timeout: 20)
        print("TWR_UI_TREE_BEGIN\n\(app.debugDescription)\nTWR_UI_TREE_END")
        XCTAssertEqual(result, .completed, "Onboarding or Tower Yard should be accessible after loading.")
    }
}
