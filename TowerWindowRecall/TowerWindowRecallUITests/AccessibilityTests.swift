import XCTest

@MainActor
final class AccessibilityTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "TowerWindowRecall.TowerWindowRecall")
    private var capturedFailure = false

    override func setUpWithError() throws {
        continueAfterFailure = false
        capturedFailure = false
        // UIKit's per-process preference; this does not change the simulator's settings.
        app.launchArguments = [
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()
    }

    override func tearDownWithError() throws {
        if (testRun?.totalFailureCount ?? 0) > 0 { captureFailure() }
        app.terminate()
    }

    func testTallGuidedSequenceWithLargestAccessibilityText() throws {
        try returnToYard()
        let practice = app.buttons["Practice"]
        try revealForLayout(practice)
        assertTouchableFrame(practice, name: "Practice navigation")
        capture("Accessibility XXXL — distinct Campaign and Practice controls")
        print("TWR_PRACTICE_TARGET: \(practice.frame), hittable=\(practice.isHittable)")
        try tapElement(practice)
        let setup = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in
            app.staticTexts["Practice"].exists && app.buttons["Start Practice"].exists
        }, object: nil)
        guard XCTWaiter.wait(for: [setup], timeout: 10) == .completed else {
            captureFailure()
            XCTFail("Practice navigation did not open the Practice setup screen.")
            throw LayoutError.missing("Practice setup after tapping Practice")
        }
        try tapElement(app.segmentedControls.buttons["Sequence"], scrolling: true)
        try tapElement(app.segmentedControls.buttons["4 × 6"], scrolling: true)
        try selectTwelveSteps()
        let guided = app.switches["Guided Study"]
        try reveal(guided)
        if !["1", "on"].contains((guided.value as? String ?? "").lowercased()) {
            try tapElement(guided, scrolling: true)
        }
        XCTAssertTrue(["1", "on"].contains((guided.value as? String ?? "").lowercased()))
        try tap("Start Practice", scrolling: true)
        try tap("Start")

        // Advancing through the real controls also verifies that exactly 12
        // signals were configured. VoiceOver speech is outside this test's scope.
        for step in 0..<12 {
            let gold = signalElements(containing: ", gold circle")
            guard gold.firstMatch.waitForExistence(timeout: 10) else {
                throw LayoutError.missing("Guided signal \(step + 1)")
            }
            XCTAssertEqual(Set(gold.allElementsBoundByIndex.map(\.label)).count, 1)
            try tap(step == 11 ? "Start Recall" : "Next Signal")
        }

        let check = app.buttons["Check"]
        XCTAssertTrue(check.waitForExistence(timeout: 10))
        XCTAssertFalse(check.isEnabled, "Sequence requires every step before Check.")
        XCTAssertEqual(signalElements(containing: ", gold circle").count, 0)
        XCTAssertEqual(signalElements(containing: ", blue diamond").count, 0)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Row ")).count, 24)

        // Rows are numbered from the bottom. Inspect from the top down to
        // follow the accessible vertical layout without requiring all 24
        // windows to fit on screen simultaneously at the largest text size.
        try revealForLayout(window(20))
        capture("Accessibility XXXL — upper facade")
        for row in stride(from: 5, through: 0, by: -1) {
            for column in 0..<4 {
                let index = row * 4 + column
                try revealForLayout(window(index))
                assertTouchableFrame(window(index), name: "Window \(index + 1)")
            }
        }

        // Use the entire answer tape without submitting a fabricated result.
        for index in 0..<11 { try tapElement(window(index), scrolling: true) }
        XCTAssertFalse(check.isEnabled)
        try tapElement(window(11), scrolling: true)
        XCTAssertTrue(check.isEnabled)
        for title in ["Check", "Undo", "Clear"] {
            let control = app.buttons[title]
            XCTAssertTrue(control.isEnabled)
            try revealForLayout(control)
            assertTouchableFrame(control, name: title)
        }
        XCTAssertTrue(app.staticTexts["12/12 steps"].exists)
        capture("Accessibility XXXL — lower facade and 12-step answer controls")

        try tap("Undo")
        XCTAssertFalse(check.isEnabled)
        XCTAssertTrue(app.staticTexts["11/12 steps"].exists)
        try tapElement(window(11), scrolling: true)
        XCTAssertTrue(check.isEnabled)
        try tap("Clear")
        XCTAssertFalse(check.isEnabled)
        XCTAssertFalse(app.buttons["Undo"].isEnabled)
        XCTAssertFalse(app.buttons["Clear"].isEnabled)
        XCTAssertTrue(app.staticTexts["0/12 steps"].exists)
        try tap("Pause", scrolling: true)
        try tap("Home", scrolling: true)
        try confirmLeaveIfNeeded()
        let yard = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in yardIsInteractive }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [yard], timeout: 10), .completed)
        try revealForLayout(app.buttons["Campaign"])
        try tap("Campaign")
        XCTAssertTrue(app.staticTexts["Campaign"].waitForExistence(timeout: 10))
        let level = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Level 1,")).firstMatch
        try revealForLayout(level)
        assertTouchableFrame(level, name: "Campaign level at accessibility size")
        capture("Accessibility XXXL — campaign map")
        try tapElement(app.navigationBars.buttons.firstMatch)
    }

    private func selectTwelveSteps() throws {
        let stepper = app.steppers.firstMatch
        guard stepper.waitForExistence(timeout: 10) else { throw LayoutError.missing("Sequence stepper") }
        // A SwiftUI Stepper container can be non-hittable even when its visible
        // Increment/Decrement children are interactive. Scroll to the child.
        let namedIncrement = stepper.buttons["Increment"]
        let increment: XCUIElement
        if namedIncrement.exists {
            increment = namedIncrement
        } else {
            guard stepper.buttons.count == 2 else { throw LayoutError.missing("Sequence stepper increment") }
            increment = stepper.buttons.element(boundBy: 1)
        }
        for _ in 0..<10 {
            if !increment.isEnabled { break }
            try tapElement(increment, scrolling: true)
        }
        XCTAssertFalse(increment.isEnabled, "The Sequence stepper must stop at 12 steps.")
        let maximumLabel = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Steps: 12")).firstMatch
        XCTAssertTrue(maximumLabel.exists, "Expected the maximum 12-step sequence.")
    }

    private func returnToYard() throws {
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in
            yardIsInteractive || ["Skip", "Pause", "Home", "Map", "Back to Map"].contains(where: buttonIsInteractive)
                || ["Site Paused", "Exact Match", "Sequence Matched", "Build Collapsed", "Try Again"].contains { app.staticTexts[$0].isHittable }
        }, object: nil)
        guard XCTWaiter.wait(for: [loaded], timeout: 20) == .completed else {
            throw LayoutError.missing("Loaded application")
        }
        for _ in 0..<8 {
            if yardIsInteractive { return }
            if buttonIsInteractive("Pause") {
                try tap("Pause")
            } else if buttonIsInteractive("Skip") {
                try tap("Skip", scrolling: true)
            } else if app.buttons["Home"].exists {
                try tap("Home", scrolling: true)
                try confirmLeaveIfNeeded()
            } else if app.buttons["Back to Map"].exists {
                try tap("Back to Map", scrolling: true)
                try confirmLeaveIfNeeded()
            } else if app.buttons["Map"].exists {
                try tap("Map", scrolling: true)
            } else if app.navigationBars.buttons.firstMatch.isHittable {
                try tapElement(app.navigationBars.buttons.firstMatch)
            } else {
                throw LayoutError.missing("Route back to Tower Yard")
            }
        }
        throw LayoutError.missing("Tower Yard")
    }

    private var yardIsInteractive: Bool {
        let title = app.staticTexts["TOWER YARD"]
        return title.exists && !buttonIsInteractive("Pause")
            && (title.isHittable || buttonIsInteractive("Settings") || buttonIsInteractive("Practice"))
    }

    private func buttonIsInteractive(_ title: String) -> Bool {
        let button = app.buttons[title]
        return button.exists && button.isHittable
    }

    private func confirmLeaveIfNeeded() throws {
        // Keep all saved results and progression. Only abandon an unsubmitted
        // answer through the same confirmation a player sees; never reset data.
        let leave = app.buttons["Leave"]
        if leave.waitForExistence(timeout: 1) { try tapElement(leave) }
    }

    private func window(_ index: Int) -> XCUIElement {
        app.buttons["Row \(index / 4 + 1), Column \(index % 4 + 1)"]
    }

    private func signalElements(containing signal: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@ AND label CONTAINS %@", "Row ", signal
        ))
    }

    private func assertTouchableFrame(_ element: XCUIElement, name: String) {
        XCTAssertTrue(element.exists, "Missing \(name)")
        XCTAssertGreaterThanOrEqual(element.frame.width, 44, "\(name) is too narrow.")
        XCTAssertGreaterThanOrEqual(element.frame.height, 44, "\(name) is too short.")
        XCTAssertTrue(app.frame.insetBy(dx: -1, dy: -1).contains(element.frame), "\(name) is offscreen: \(element.frame)")
        XCTAssertTrue(element.isHittable, "\(name) is not reachable after scrolling into view.")
    }

    private func revealForLayout(_ element: XCUIElement) throws {
        guard element.waitForExistence(timeout: 10) else { throw LayoutError.missing(element.label) }
        for _ in 0..<10 {
            let screen = app.frame.insetBy(dx: -1, dy: -1)
            if element.isHittable && screen.contains(element.frame) { return }
            scrollToward(element)
        }
        captureFailure()
        throw LayoutError.missing("Fully visible \(element.label)")
    }

    private func tap(_ title: String, scrolling: Bool = false) throws {
        try tapElement(app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch, scrolling: scrolling)
    }

    private func tapElement(_ element: XCUIElement, scrolling: Bool = false) throws {
        if scrolling { try reveal(element) }
        else if !element.waitForExistence(timeout: 10) { throw LayoutError.missing(element.label) }
        let available = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true AND hittable == true"), object: element)
        guard XCTWaiter.wait(for: [available], timeout: 10) == .completed else {
            throw LayoutError.missing("Touchable \(element.label)")
        }
        element.tap()
    }

    private func reveal(_ element: XCUIElement) throws {
        guard element.waitForExistence(timeout: 10) else { throw LayoutError.missing(element.label) }
        for _ in 0..<16 {
            if element.isHittable { return }
            scrollToward(element)
        }
        captureFailure()
        throw LayoutError.missing("Visible \(element.label)")
    }

    private func scrollToward(_ element: XCUIElement) {
        // A full-app swipe can cross a short setup viewport without ever
        // stopping on its segmented picker. Drag inside the target's visible
        // scroll container and choose direction from the current target frame.
        let container = app.scrollViews.containing(element.elementType, identifier: element.label)
            .allElementsBoundByIndex.filter { $0.isHittable }
            .min { $0.frame.height < $1.frame.height }
        let surface: XCUIElement = container ?? app
        let viewport = surface.frame.intersection(app.frame)
        let dragUp = element.frame.midY > viewport.midY
        let start = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: dragUp ? 0.65 : 0.35))
        let end = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: dragUp ? 0.35 : 0.65))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    private func captureFailure() {
        guard !capturedFailure else { return }
        capturedFailure = true
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "Accessibility layout failure — accessibility tree"
        tree.lifetime = .keepAlways
        add(tree)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Accessibility layout failure — screen"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func capture(_ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private enum LayoutError: Error { case missing(String) }
}
