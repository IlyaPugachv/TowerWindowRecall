import XCTest

/// Recovery through public UI with the existing save intact.
@MainActor
final class LifecycleTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication(bundleIdentifier: "TowerWindowRecall.TowerWindowRecall")
        app.launch()
    }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }

    func testGuidedPracticeFromPausedHelp() throws {
        try openGuidedPractice(rule: "Recall")
        try tap("Start")
        try waitForStudySignal()
        try tap("Hide Pattern")
        XCTAssertTrue(app.buttons["Check"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Check"].isEnabled, "An empty Recall answer is still an unsubmitted round")
        try tap("Pause")
        try text("Site Paused")
        try tap("How to Play")

        // The help action lives below the instructions, so exercise actual sheet scrolling.
        let openGuided = app.buttons["Open Guided Practice"]
        try reveal(openGuided)
        XCTAssertTrue(openGuided.isHittable)
        openGuided.tap()

        try text("Leave this round?")
        try text("Your submitted results are saved. This answer will be discarded.")
        try tap("Leave")
        let start = app.buttons["Start Practice"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertTrue(start.isEnabled)
        let recall = app.buttons.matching(NSPredicate(format: "label == %@", "Recall")).firstMatch
        XCTAssertTrue(recall.exists)
        XCTAssertTrue(recall.isSelected)
        let guided = app.switches["Guided Study"]
        try reveal(guided)
        XCTAssertEqual(guided.value as? String, "1")
        XCTAssertFalse(app.buttons["Check"].exists, "The old game overlay must be removed")
        XCTAssertTrue(signalLabels().isEmpty, "Setup must show an empty preview")
        try tapElement(app.buttons["Back"])
        try app.waitForTowerYard()
    }

    func testStudyInterruption() throws {
        try app.openTowerYardAfterLaunch()
        if app.buttons["Resume Round"].exists {
            try tap("Resume Round")
            try assertReadyAfterInterruption()
            try text("Practice")
            try text("Recall")
        } else {
            try openGuidedPractice(rule: "Recall")
        }
        try tap("Start")
        try waitForStudySignal()

        // Guided Study provides a stable study phase without a race against XCUI quiescence.
        try tap("Pause")
        try text("Site Paused")
        try text("Pattern interrupted. Start again when ready.")
        try tap("Resume")
        let countdown = app.descendants(matching: .any).matching(
            NSPredicate(format: "label IN %@", ["Resuming in 2", "Resuming in 1"])
        ).firstMatch
        XCTAssertTrue(countdown.waitForExistence(timeout: 2), "Resume should give the player time to prepare.")
        try assertReadyAfterInterruption()

        try tap("Start")
        try waitForStudySignal()
        XCUIDevice.shared.press(.home)
        app.activate()
        try assertReadyAfterInterruption()
        XCTAssertFalse(app.staticTexts["Site Paused"].exists, "Interrupted study resumes at Ready, not a second pause panel")

        try tap("Start")
        try waitForStudySignal()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Resume Round"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Campaign"].exists, "Cold launch opens Home before restoring interrupted study")
        XCTAssertFalse(app.staticTexts["Site Paused"].exists)
        XCTAssertTrue(signalLabels().isEmpty)
        try tap("Resume Round")
        try assertReadyAfterInterruption()
        XCTAssertFalse(app.staticTexts["Site Paused"].exists, "Explicit continuation opens Ready directly")
        try tap("Pause")
        try tap("Home")
        try app.waitForTowerYard()
    }

    func testSequenceDraftSurvivesBackgroundAndColdLaunch() throws {
        try openGuidedPractice(rule: "Sequence")
        try tap("Start")
        var expected: [(row: Int, column: Int)] = []
        for _ in 0..<12 {
            try waitForStudySignal()
            let labels = signalLabels()
            XCTAssertEqual(labels.count, 1)
            expected.append(try coordinates(labels[0]))
            if expected.count == 1 {
                let gameplay = XCTAttachment(screenshot: app.screenshot())
                gameplay.name = "Compact Sequence study"
                gameplay.lifetime = .keepAlways
                add(gameplay)
            }
            if app.buttons["Start Recall"].exists {
                try tap("Start Recall")
                break
            }
            try tap("Next Signal")
        }
        XCTAssertGreaterThanOrEqual(expected.count, 2)
        XCTAssertTrue(app.buttons["Check"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Check"].isEnabled)
        let first = expected[0]
        try tapWindow(first)
        try text("Step 1, Row \(first.row), Column \(first.column)")
        XCTAssertFalse(app.buttons["Check"].isEnabled)

        XCUIDevice.shared.press(.home)
        app.activate()
        try text("Site Paused")
        try tap("Resume")
        XCTAssertTrue(app.buttons["Check"].waitForExistence(timeout: 10))
        try text("Step 1, Row \(first.row), Column \(first.column)")
        XCTAssertTrue(signalLabels().isEmpty)
        XCTAssertFalse(app.buttons["Check"].isEnabled)

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Resume Round"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Campaign"].exists, "Cold launch opens Home before restoring a draft")
        XCTAssertFalse(app.staticTexts["Site Paused"].exists)
        XCTAssertFalse(app.buttons["Check"].exists)
        try tap("Resume Round")
        XCTAssertTrue(app.buttons["Check"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Site Paused"].exists, "Explicit continuation opens the answer directly")
        try text("Step 1, Row \(first.row), Column \(first.column)")
        XCTAssertTrue(signalLabels().isEmpty)
        XCTAssertFalse(app.buttons["Check"].isEnabled)
        for cell in expected.dropFirst() { try tapWindow(cell) }
        XCTAssertTrue(app.buttons["Check"].isEnabled)
        try tap("Undo")
        XCTAssertFalse(app.buttons["Check"].isEnabled)
        try tapWindow(expected[expected.count - 1])
        XCTAssertTrue(app.buttons["Check"].isEnabled)
        try tap("Check")
        try text("Sequence Matched")
        try tap("Home")
        try app.waitForTowerYard()
    }

    private func openGuidedPractice(rule: String) throws {
        try app.openTowerYardAfterLaunch()
        try tap("Practice")
        try tapElement(app.buttons.matching(NSPredicate(format: "label == %@", rule)).firstMatch)
        let guided = app.switches["Guided Study"]
        try reveal(guided)
        if (guided.value as? String) != "1" { guided.tap() }
        try tap("Start Practice")
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
    }

    private func assertReadyAfterInterruption() throws {
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 15))
        try text("Pattern interrupted. Start again when ready.")
        XCTAssertFalse(app.buttons["Check"].exists)
        XCTAssertTrue(signalLabels().isEmpty)
    }

    private func signalLabels() -> [String] {
        let query = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND (label CONTAINS %@ OR label CONTAINS %@)", "Row ", ", gold circle", ", signal "))
        return Array(Set(query.allElementsBoundByIndex.map(\.label))).sorted()
    }

    private func waitForStudySignal() throws {
        let query = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND (label CONTAINS %@ OR label CONTAINS %@)", "Row ", ", gold circle", ", signal "))
        guard query.firstMatch.waitForExistence(timeout: 10) else { throw Failure.missing("Study signal") }
    }

    private func coordinates(_ label: String) throws -> (row: Int, column: Int) {
        let position = label.split(separator: ",").prefix(2).joined(separator: ",")
        let numbers = position.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        guard numbers.count == 2 else { throw Failure.missing(label) }
        return (numbers[0], numbers[1])
    }

    private func tapWindow(_ coordinate: (row: Int, column: Int)) throws {
        try tap("Row \(coordinate.row), Column \(coordinate.column)")
    }

    private func tap(_ title: String) throws {
        try tapElement(app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch)
    }

    private func tapElement(_ element: XCUIElement) throws {
        try reveal(element)
        XCTAssertTrue(element.isEnabled)
        element.tap()
    }

    private func reveal(_ element: XCUIElement) throws {
        _ = element.waitForExistence(timeout: 8)
        if element.exists && element.isHittable { return }
        for _ in 0..<5 { app.swipeUp(); if element.exists && element.isHittable { return } }
        for _ in 0..<6 { app.swipeDown(); if element.exists && element.isHittable { return } }
        print("TWR_LIFECYCLE_FAILURE_TREE_BEGIN\n" + app.debugDescription + "\nTWR_LIFECYCLE_FAILURE_TREE_END")
        throw Failure.missing(element.exists ? element.label : "Missing requested element")
    }

    private func text(_ title: String, timeout: TimeInterval = 10) throws {
        let element = app.staticTexts.matching(NSPredicate(format: "label == %@", title)).firstMatch
        guard element.waitForExistence(timeout: timeout) else { throw Failure.missing(title) }
    }

    private enum Failure: Error { case missing(String) }
}
