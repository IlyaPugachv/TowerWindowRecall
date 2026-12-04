import XCTest

@MainActor
final class VoiceOverTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "TowerWindowRecall.TowerWindowRecall")
    private var ownsVoiceOver = false
    private var capturedFailure = false

    override func setUpWithError() throws {
        continueAfterFailure = false
        capturedFailure = false
        app.launch()
    }

    override func tearDownWithError() throws {
        if (testRun?.totalFailureCount ?? 0) > 0 { captureFailure() }
        disableOwnedVoiceOver()
        app.terminate()
    }

    func testTowerYardAccessibilityAudit() throws {
        try requireVoiceOverInitiallyOff()
        try returnToYard()
        try XCTContext.runActivity(named: "Tower Yard: hit regions, descriptions and traits") { _ in
            try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription, .trait]) { issue in
                print("TWR_AUDIT: \(issue.compactDescription) — \(issue.detailedDescription)\n\(issue.element?.debugDescription ?? "No element")")
                return false
            }
        }
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Completed tower after visual fixes"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try tap("Campaign", scrolling: true)
        let level = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Level ")).firstMatch
        XCTAssertTrue(level.waitForExistence(timeout: 10), "Campaign levels must expose the button trait.")
        try tapElement(app.navigationBars.buttons.firstMatch)
    }

    func testGuidedSequenceWaitsForVoiceOverAnnouncements() throws {
        guard #available(iOS 27.0, *) else {
            throw XCTSkip("Programmatic VoiceOver control requires iOS 27 or later.")
        }
        try requireVoiceOverInitiallyOff()
        try returnToYard()
        try tap("Practice", scrolling: true)
        try tapElement(app.segmentedControls.buttons["Sequence"], scrolling: true)
        try tapElement(app.segmentedControls.buttons["3 × 4"], scrolling: true)
        try selectThreeSteps()
        let guided = app.switches["Guided Study"]
        try reveal(guided)
        if !["1", "on"].contains((guided.value as? String ?? "").lowercased()) {
            try tapElement(guided, scrolling: true)
        }
        XCTAssertTrue(["1", "on"].contains((guided.value as? String ?? "").lowercased()))
        try tap("Start Practice", scrolling: true)
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))

        let voiceOver = XCUIDevice.shared.voiceOverService
        // Set ownership before enable: even a partially successful throwing
        // enable call must restore the device. tearDown retries after failures.
        ownsVoiceOver = true
        defer { disableOwnedVoiceOver() }
        do {
            try voiceOver.enable()
        } catch {
            disableOwnedVoiceOver()
            throw error
        }
        XCTAssertTrue(voiceOver.isEnabled, "This test must use actual VoiceOver.")
        try activateWithVoiceOver(app.buttons["Start"])

        for step in 1...3 {
            XCTAssertTrue(voiceOver.isEnabled)
            let control = app.buttons[step == 3 ? "Start Recall" : "Next Signal"]
            guard control.waitForExistence(timeout: 10) else {
                captureFailure()
                throw VoiceOverError.missing("Guided step \(step)")
            }
            // In the real session this gate is released only by the matching
            // announcementDidFinish notification (or VoiceOver being disabled).
            // Observing both states prevents a permanently-enabled button from
            // falsely passing as announcement completion.
            try waitFor(control, enabled: false, timeout: 3, description: "Step \(step) announcing")
            try waitForAnnouncementCompletion(control, step: step)
            XCTAssertTrue(voiceOver.isEnabled)
            let gold = signalElements(containing: ", gold circle")
            XCTAssertEqual(Set(gold.allElementsBoundByIndex.map(\.label)).count, 1)

            try activateWithVoiceOver(control)
        }

        XCTAssertTrue(app.buttons["Check"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Check"].isEnabled)
        XCTAssertEqual(signalElements(containing: ", gold circle").count, 0)
        XCTAssertEqual(signalElements(containing: ", blue diamond").count, 0)
        for row in 1...4 {
            for column in 1...3 {
                XCTAssertTrue(app.buttons["Row \(row), Column \(column)"].exists)
            }
        }
        try XCTContext.runActivity(named: "Recall board: hit regions, descriptions and traits") { _ in
            try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription, .trait]) { issue in
                print("TWR_AUDIT: \(issue.compactDescription) — \(issue.detailedDescription)\n\(issue.element?.debugDescription ?? "No element")")
                return false
            }
        }
        disableOwnedVoiceOver()
        XCTAssertFalse(voiceOver.isEnabled)
        try tap("Pause")
        try tap("Home", scrolling: true)
        try confirmLeaveIfNeeded()
        XCTAssertTrue(waitUntil(timeout: 10) { self.yardIsInteractive })
    }

    private func requireVoiceOverInitiallyOff() throws {
        if #available(iOS 27.0, *), XCUIDevice.shared.voiceOverService.isEnabled {
            throw XCTSkip("VoiceOver was already enabled before this test; preserve the user's setting.")
        }
    }

    private func disableOwnedVoiceOver() {
        guard ownsVoiceOver else { return }
        guard #available(iOS 27.0, *) else { return }
        let voiceOver = XCUIDevice.shared.voiceOverService
        do {
            if voiceOver.isEnabled { try voiceOver.disable() }
            if voiceOver.isEnabled {
                XCTFail("VoiceOver remained enabled after cleanup; device requires restoration.")
            } else {
                ownsVoiceOver = false
            }
        } catch {
            // Retain ownership so tearDown makes another restoration attempt.
            XCTFail("Could not disable test-owned VoiceOver: \(error)")
        }
    }

    private func activateWithVoiceOver(_ element: XCUIElement) throws {
        guard element.exists && element.isEnabled && element.isHittable else {
            captureFailure()
            throw VoiceOverError.missing("Enabled \(element.label)")
        }
        // The iOS 27 simulator's recorded run confirms that a single tap focuses
        // the control. Activate it once with the following VoiceOver double-tap.
        // Do not guess from a transient state and send extra activation gestures.
        element.tap()
        element.doubleTap()
    }

    private func waitFor(_ element: XCUIElement, enabled: Bool, timeout: TimeInterval, description: String) throws {
        guard waitUntil(timeout: timeout, { element.exists && element.isEnabled == enabled }) else {
            captureFailure()
            XCTFail("Did not observe \(description).")
            throw VoiceOverError.missing(description)
        }
    }

    private func waitForAnnouncementCompletion(_ control: XCUIElement, step: Int) throws {
        var retries = 0
        while true {
            let repeatSignal = app.buttons["Repeat Signal"]
            guard waitUntil(timeout: 20, { control.isEnabled || (repeatSignal.exists && repeatSignal.isEnabled) }) else {
                captureFailure()
                XCTFail("Step \(step) neither finished announcing nor offered Repeat Signal.")
                throw VoiceOverError.missing("Step \(step) announcement completion")
            }
            if control.isEnabled { return }
            XCTAssertFalse(control.isEnabled, "An interrupted announcement must keep progression locked.")
            XCTAssertTrue(app.staticTexts["Announcement interrupted. Repeat the signal to continue."].exists)
            guard retries < 2 else {
                captureFailure()
                XCTFail("Step \(step) did not finish its announcement after two repeats.")
                throw VoiceOverError.missing("Successful repeated announcement")
            }
            retries += 1
            try activateWithVoiceOver(repeatSignal)
            // Repeat remains in the accessibility tree while speaking so its
            // focus is not invalidated. Presence alone is not a failed replay.
            try waitFor(repeatSignal, enabled: false, timeout: 3, description: "Step \(step) repeat announcing")
        }
    }

    private func waitUntil(timeout: TimeInterval, _ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func selectThreeSteps() throws {
        let stepper = app.steppers.firstMatch
        guard stepper.waitForExistence(timeout: 10) else { throw VoiceOverError.missing("Sequence stepper") }
        // Only the child buttons need to be hittable; the Stepper container
        // itself may not be an interaction target at accessibility text sizes.
        let decrement = stepper.buttons["Decrement"].exists ? stepper.buttons["Decrement"] : stepper.buttons.element(boundBy: 0)
        let increment = stepper.buttons["Increment"].exists ? stepper.buttons["Increment"] : stepper.buttons.element(boundBy: 1)
        for _ in 0..<10 {
            if !decrement.isEnabled { break }
            try tapElement(decrement, scrolling: true)
        }
        XCTAssertFalse(decrement.isEnabled)
        try tapElement(increment, scrolling: true)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Steps: 3")).firstMatch.exists)
    }

    private func returnToYard() throws {
        guard waitUntil(timeout: 20, {
            self.yardIsInteractive || ["Skip", "Pause", "Home", "Map", "Back to Map"].contains(where: self.buttonIsInteractive)
                || ["Site Paused", "Exact Match", "Sequence Matched", "Build Collapsed", "Try Again"].contains { self.app.staticTexts[$0].isHittable }
        }) else { throw VoiceOverError.missing("Loaded application") }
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
            } else { throw VoiceOverError.missing("Route to Tower Yard") }
        }
        throw VoiceOverError.missing("Tower Yard")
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
        let leave = app.buttons["Leave"]
        if leave.waitForExistence(timeout: 1) { try tapElement(leave) }
    }

    private func signalElements(containing signal: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@ AND label CONTAINS %@", "Row ", signal
        ))
    }

    private func tap(_ title: String, scrolling: Bool = false) throws {
        try tapElement(app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch, scrolling: scrolling)
    }

    private func tapElement(_ element: XCUIElement, scrolling: Bool = false) throws {
        if scrolling { try reveal(element) }
        else if !element.waitForExistence(timeout: 10) { throw VoiceOverError.missing(element.label) }
        guard waitUntil(timeout: 10, { element.isEnabled && element.isHittable }) else {
            throw VoiceOverError.missing("Touchable \(element.label)")
        }
        element.tap()
    }

    private func reveal(_ element: XCUIElement) throws {
        _ = element.waitForExistence(timeout: 10)
        if element.isHittable { return }
        for _ in 0..<8 { app.swipeUp(); if element.isHittable { return } }
        for _ in 0..<10 { app.swipeDown(); if element.isHittable { return } }
        throw VoiceOverError.missing("Visible \(element.label)")
    }

    private func captureFailure() {
        guard !capturedFailure else { return }
        capturedFailure = true
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "VoiceOver failure — accessibility tree"
        tree.lifetime = .keepAlways
        add(tree)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "VoiceOver failure — screen"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private enum VoiceOverError: Error { case missing(String) }
}
