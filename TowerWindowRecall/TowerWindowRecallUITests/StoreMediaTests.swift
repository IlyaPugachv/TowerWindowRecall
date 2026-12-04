import XCTest

/// Media runs use the progress earned in the campaign pass and only public game controls.
/// The host captures the brief loading screen and records the walkthrough on the same simulator.
@MainActor
final class StoreMediaTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "TowerWindowRecall.TowerWindowRecall")
    private let terraceTargets = [1, 2, 5, 10, 14, 18]

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TWR_CAPTURE_MEDIA"] == "1",
                          "Media capture requires the dedicated late-campaign QA save and a host recorder.")
    }

    override func tearDownWithError() throws {
        guard ProcessInfo.processInfo.environment["TWR_CAPTURE_MEDIA"] == "1" else { return }
        if (testRun?.totalFailureCount ?? 0) > 0 {
            attachScreen("Diagnostic interface")
        }
        app.terminate()
    }

    func testStoreGallery() throws {
        executionTimeAllowance = 360
        app.launch()
        try app.openTowerYardAfterLaunch()
        // A saved result is presented above an already constructed Home during cold launch.
        try linger(0.65)
        if button("Review").exists && button("Map").exists {
            try tap("Map")
            try closeDistrictAward()
            if button("Back").exists { try tap("Back") }
        }

        try tap("Settings")
        try tap("Replay Introduction")
        for _ in 0..<3 { try tap("Next") }
        try wait(app.staticTexts["Choose the right signals"])
        try capture("02-Onboarding")
        try tap("Close")
        try tap("Back")
        try wait(button("History"))
        try capture("03-Tower-Yard")

        try openTerrace()
        try capture("04-Campaign")
        try enterTerrace()
        try tap("Start")
        let visibleTarget = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH 'Row ' AND label CONTAINS ', gold circle'")
        ).firstMatch
        try wait(visibleTarget, timeout: 3)
        attachScreen("05-Focus-Study")
        try wait(button("Check"), timeout: 14)
        try selectTargets(terraceTargets.prefix(4))
        try capture("06-Window-Recall")
        try selectTargets(terraceTargets.suffix(2))
        try tap("Check")
        try wait(button("Review"))
        try capture("07-Level-Complete")
        try tap("Review")
        try wait(app.staticTexts["Original"])
        try capture("08-Window-Review")
        try tap("Back")
        try tap("Map")
        try closeDistrictAward()
        try tap("Back")

        try tap("History")
        try tap("Attempts")
        try tap("Focus")
        try capture("09-History")
        try tap("Back")
        try tap("Practice")
        try tap("Sequence")
        try capture("10-Practice")
        try tap("Back")
    }

    /// The host starts capture and cold-launches the installed game before acknowledging this flag.
    func testReviewWalkthrough() throws {
        executionTimeAllowance = 240
        let flags = FileManager.default.temporaryDirectory
        let ready = flags.appendingPathComponent("twr-review-ready")
        let recording = flags.appendingPathComponent("twr-review-recording")
        try? FileManager.default.removeItem(at: recording)
        try Data().write(to: ready, options: .atomic)
        defer { try? FileManager.default.removeItem(at: ready) }
        let deadline = Date().addingTimeInterval(90)
        while !FileManager.default.fileExists(atPath: recording.path), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
        guard FileManager.default.fileExists(atPath: recording.path) else {
            throw MediaError.unavailable("Host recorder acknowledgement")
        }
        try? FileManager.default.removeItem(at: recording)
        let videoStart = Date()
        app.activate()
        try wait(button("Settings"))
        try linger(2)
        attachScreen("03-Tower-Yard")
        try openTerrace()
        try linger(2)
        try enterTerrace()
        try linger(1)
        try tap("Start")
        try wait(button("Check"), timeout: 15)
        try selectTargets(terraceTargets.prefix(2))
        try tap("Pause")
        try wait(app.staticTexts["Site Paused"])
        try linger(1.0)
        try tap("Resume")
        try wait(button("Check"), timeout: 10)
        try selectTargets(terraceTargets.suffix(4))
        try tap("Check")
        try wait(button("Review"))
        try linger(2.2)
        attachScreen("07-Level-Complete")
        try tap("Review")
        try wait(app.staticTexts["Original"])
        try linger(1.5)
        try tap("Back")
        try tap("Map")
        try closeDistrictAward()
        try tap("Back")
        try tap("History")
        try tap("Attempts")
        try tap("Focus")
        try linger(2)
        if Date().timeIntervalSince(videoStart) < 60 {
            try tap("Back")
            try tap("Practice")
            try tap("Focus")
            try linger(1.5)
            try tap("Sequence")
            if Date().timeIntervalSince(videoStart) < 54 {
                app.swipeUp()
                try linger(2)
                app.swipeDown()
            }
            try tap("Back")
            if Date().timeIntervalSince(videoStart) < 52 {
                try tap("Settings")
                try linger(1)
                try tap("Replay Introduction")
                try linger(1.2)
                try tap("Next")
                try linger(1.4)
                try tap("Close")
                try tap("Back")
            }
        }
        try linger(max(0, 71 - Date().timeIntervalSince(videoStart)))
    }

    private func openTerrace() throws {
        try tap("Campaign")
        try closeDistrictAward()
        let node = button("Level 24, Amber Terrace, Signal Focus")
        // A late-game save usually opens at district five. This district is immediately above it.
        for _ in 0..<7 {
            if node.exists && node.isHittable { break }
            app.swipeDown()
        }
        for _ in 0..<12 {
            if node.exists && node.isHittable { break }
            app.swipeUp()
        }
        try wait(node)
        XCTAssertTrue(node.isHittable)
        XCTAssertTrue((node.value as? String)?.contains("Completed") == true,
                      "Use the earned late-campaign save to replay L24; current progress must be preserved.")
    }

    private func enterTerrace() throws {
        try tap("Level 24, Amber Terrace, Signal Focus")
        try tap("Replay")
        if button("Start New Round").exists { try tap("Start New Round") }
        try wait(button("Start"))
    }

    private func closeDistrictAward() throws {
        if app.staticTexts["District Complete"].exists { try tap("Close") }
    }

    private func selectTargets(_ targets: ArraySlice<Int>) throws {
        for target in targets {
            let prefix = "Row \(target / 4 + 1), Column \(target % 4 + 1)"
            let window = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", prefix, prefix + ",")).firstMatch
            try wait(window)
            guard window.isHittable else { throw MediaError.unavailable(prefix) }
            window.tap()
        }
    }

    private func button(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func tap(_ label: String) throws {
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", label))
        try wait(matches.firstMatch)
        func visible() -> XCUIElement? { matches.allElementsBoundByIndex.first { $0.isHittable && $0.isEnabled } }
        if let target = visible() { target.tap(); return }
        for _ in 0..<4 {
            app.swipeUp()
            if let target = visible() { target.tap(); return }
        }
        throw MediaError.unavailable(label)
    }

    private func wait(_ element: XCUIElement, timeout: TimeInterval = 10) throws {
        guard element.exists || element.waitForExistence(timeout: timeout) else {
            throw MediaError.unavailable(element.description)
        }
    }

    private func linger(_ seconds: TimeInterval) throws {
        Thread.sleep(forTimeInterval: seconds)
        guard app.state == .runningForeground else { throw MediaError.unavailable("Foreground game") }
    }

    private func capture(_ name: String) throws {
        try linger(0.4)
        attachScreen(name)
    }

    private func attachScreen(_ name: String) {
        let shot = XCTAttachment(data: XCUIScreen.main.screenshot().pngRepresentation,
                                 uniformTypeIdentifier: "public.png")
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private enum MediaError: Error { case unavailable(String) }
}
