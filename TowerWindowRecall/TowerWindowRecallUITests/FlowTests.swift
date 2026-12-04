import XCTest

/// A stateful player journey. It never resets storage or injects game state.
/// Run alone with -only-testing:TowerWindowRecallUITests/FlowTests/testCompletePlayerJourney.
@MainActor
final class FlowTests: XCTestCase {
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

    func testOnboarding() throws {
        executionTimeAllowance = 300
        try XCTContext.runActivity(named: "Five informational onboarding pages") { _ in
            if app.buttons["Next"].waitForExistence(timeout: 12) {
                try completeOnboarding(replay: false)
            } else {
                // Reruns preserve the existing save and use the explicit replay route.
                try tap("Settings")
                try tap("Replay Introduction")
                try completeOnboarding(replay: true)
                try screenBack()
            }
            try requireHome()
            capture("01 Tower Yard")
        }

    }

    func testCompletePlayerJourney() throws {
        executionTimeAllowance = 2400
        // The separate onboarding case owns replay coverage. A rerun starts at the yard.
        if app.buttons["Skip"].exists { try tap("Skip") }
        try requireHome()
        capture("01 Tower Yard")

        try XCTContext.runActivity(named: "Campaign first round: partial answer, background, cold relaunch, pending result") { _ in
            try openLevel(campaign[0])
            try startAndWaitForAnswer()
            try assertBoard(columns: 3, rows: 4)
            try selectCell(0, columns: 3)
            capture("02 Recall answer")
            XCUIDevice.shared.press(.home)
            app.activate()
            try requireText("Site Paused")
            try tap("Resume")
            XCTAssertTrue(window(0, columns: 3).label.hasSuffix(", selected"))
            app.terminate()
            app.launch()
            XCTAssertTrue(app.buttons["Resume Round"].waitForExistence(timeout: 15))
            XCTAssertTrue(app.buttons["Campaign"].exists, "Cold launch opens Home before restoring a draft")
            XCTAssertFalse(app.staticTexts["Site Paused"].exists)
            XCTAssertFalse(app.buttons["Check"].exists)
            try tap("Resume Round")
            XCTAssertTrue(app.buttons["Check"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.staticTexts["Site Paused"].exists, "Explicit continuation opens the answer directly")
            XCTAssertTrue(window(0, columns: 3).label.hasSuffix(", selected"))
            try selectCell(11, columns: 3)
            try tap("Check")
            try requireText("Exact Match")
            let completedText = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Completed floors ")).firstMatch.label
            app.terminate()
            app.launch()
            try requireText("Exact Match", timeout: 15)
            try requireText(completedText)
            try reviewCurrentResult(sequence: false)
        }

        try XCTContext.runActivity(named: "Campaign stability persists, third miss collapses, explicit rebuild restores three") { _ in
            try tap("Replay")
            for remaining in [2, 1, 0] {
                try startAndWaitForAnswer()
                try tap("Check") // An empty Recall answer is a valid failed submission.
                if remaining > 0 {
                    try requireText("Try Again")
                    try requireLabel("Stability \(remaining) of 3")
                    if remaining == 1 {
                        try tap("Map")
                        try tapLevelNode(campaign[0])
                        try tap("Resume")
                        try requireLabel("Stability 1 of 3")
                    } else { try tap("Try Again") }
                } else {
                    try requireText("Build Collapsed")
                    app.terminate()
                    app.launch()
                    try requireText("Build Collapsed", timeout: 15)
                    try tap("Rebuild")
                    try requireLabel("Stability 3 of 3")
                }
            }
        }

        for level in campaign {
            try XCTContext.runActivity(named: "Campaign \(level.id): \(level.title)") { _ in
                try startAndWaitForAnswer()
                try assertBoard(columns: level.columns, rows: level.rows)
                if level.rule == "sequence" {
                    XCTAssertFalse(app.buttons["Check"].isEnabled)
                    if level.id == "L03" {
                        try selectCell(level.cells[0], columns: level.columns)
                        XCTAssertFalse(app.buttons["Check"].isEnabled)
                        try tap("Undo")
                        try selectCell(level.cells[0], columns: level.columns)
                        try tap("Clear")
                    }
                } else if level.id == "L02" {
                    try selectCell(level.cells[0], columns: level.columns)
                    try selectCell(level.cells[0], columns: level.columns)
                    XCTAssertTrue(window(level.cells[0], columns: level.columns).label.hasSuffix(", not selected"))
                }
                for cell in level.cells { try selectCell(cell, columns: level.columns) }
                if level.id == "L03" {
                    // An extra tap cannot append beyond this level's two-step limit.
                    try selectCell(0, columns: level.columns)
                    try requireText("Sequence full. Undo to change.")
                    capture("03 Sequence answer")
                }
                try tap("Check")
                try requireText(level.rule == "sequence" ? "Sequence Matched" : "Exact Match")
                try requireLabel("3 of 3 stars")
                if ["L03", "L05"].contains(level.id) { try reviewCurrentResult(sequence: level.rule == "sequence") }
                if level.id == "L30" { try tap("View Skyline") }
                else { try tap("Next Level") }
            }
        }

        try XCTContext.runActivity(named: "Final skyline and permanent totals") { _ in
            try requireText("Tower Complete")
            try requireText("Floors 30/30")
            try requireText("Stars 90/90")
            capture("04 Complete skyline")
            try tap("Home")
            try requireHome()
        }

        try exercisePractice()
        try exerciseEndless()
        try exerciseHistory()
        try exerciseSettings()
    }

    func testCampaignToStoreMilestone() throws {
        try playCampaign(through: 28)
    }

    func testCampaignFinalFloorsAndSettings() throws {
        try playCampaign(through: 30)
        try exerciseSettings()
    }

    func testDailyBlueprintAndPersistence() throws {
        try app.openTowerYardAfterLaunch()
        let daily = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Daily Blueprint' AND (label CONTAINS 'Play' OR label CONTAINS 'Resume')")).firstMatch
        let completed = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Daily Blueprint' AND label CONTAINS 'Completed'")).firstMatch
        if !completed.exists {
            try tapElement(daily)
            try tap("Start")
            try waitForAnswer()
            let sequence = app.buttons["Undo"].exists
            // Deliberately miss once to verify that Review exposes the daily solution and retry keeps it.
            if sequence {
                for _ in 0..<12 where !app.buttons["Check"].isEnabled { try selectCell(0, columns: 4) }
            }
            try tap("Check")
            try tap("Review")
            var answer: [Int] = []
            if sequence {
                let steps = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Expected:'")).allElementsBoundByIndex
                for step in steps {
                    let parts = step.label.components(separatedBy: "Expected: ")
                    guard parts.count == 2 else { throw JourneyError.invalidCoordinate(step.label) }
                    answer.append(try cellIndex(from: parts[1], columns: 4))
                }
            } else {
                try waitForGoldSignal()
                answer = try visibleSignalLabels().map { try cellIndex(from: $0, columns: 4) }
            }
            XCTAssertFalse(answer.isEmpty)
            try tap("Back")
            try tap("Try Again")
            try startAndWaitForAnswer()
            for cell in answer { try selectCell(cell, columns: 4) }
            try tap("Check")
            try requireText(sequence ? "Sequence Matched" : "Exact Match")
            try tap("Home")
        }
        XCTAssertTrue(completed.waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        XCTAssertTrue(completed.waitForExistence(timeout: 15))
    }

    /// Continue from the visible save counter so a failed run can resume without clearing progress.
    private func playCampaign(through finalFloor: Int) throws {
        executionTimeAllowance = 1800
        if app.buttons["Next"].waitForExistence(timeout: 5) { try completeOnboarding(replay: false) }
        if app.buttons["Map"].exists && !app.buttons["Settings"].exists {
            try tap("Map")
            try screenBack()
        }
        try requireHome()
        if app.buttons["Skip tour"].waitForExistence(timeout: 1) { try tap("Skip tour") }
        let counter = app.descendants(matching: .any)["yard.counter.floors"]
        guard counter.waitForExistence(timeout: 5), let digits = counter.label.split(whereSeparator: { !$0.isNumber }).first,
              let completed = Int(digits) else {
            print(app.debugDescription)
            throw JourneyError.missingElement("Campaign floor counter")
        }
        guard completed < finalFloor else { return }
        try tap(app.buttons["Resume Round"].exists ? "Resume Round" : "Continue Building")
        for (index, level) in campaign.enumerated() where index >= completed && index < finalFloor {
            try XCTContext.runActivity(named: "Solve and persist " + level.id) { _ in
                if app.buttons["Start"].waitForExistence(timeout: 2) { try tap("Start") }
                try waitForAnswer()
                if app.buttons["Clear"].isEnabled { try tap("Clear") }
                let targets = level.cells.map { window($0, columns: level.columns) }
                for target in targets { try tapElement(target) }
                try tap("Check")
                try requireLabel("3 of 3 stars")
                let count = index + 1
                try requireText("Completed floors \(count)/30")
                if count < finalFloor { try tap("Next Level") }
                else if count == 30 { try tap("View Skyline"); try tap("Home") }
                else { try tap("Map"); try screenBack() }
            }
        }
        app.terminate()
        app.launch()
        try requireHome()
        try requireLabel("Floors \(finalFloor)/30")
        try requireLabel("Stars \(finalFloor * 3)/90")
    }

    func testNextLevelReplaysCompletedFloor() throws {
        try app.openTowerYardAfterLaunch()
        try requireLabel("Floors 30/30")
        try XCTSkipIf(app.buttons["Resume Round"].exists, "Preserve the unfinished round on this profile.")
        let first = campaign[0]
        let second = campaign[1]
        try tap("Campaign")
        if app.staticTexts["District Complete"].exists { try tap("Close") }
        try tapLevelNode(second)
        try XCTSkipUnless(app.buttons["Replay"].exists, "The second floor must already have a completed build.")
        try tap("Close")
        try tapLevelNode(first)
        try tap("Replay")
        try startAndWaitForAnswer()
        for cell in first.cells { try selectCell(cell, columns: first.columns) }
        try tap("Check")
        try requireText("Exact Match")
        try tap("Next Level")
        try requireText("L02 · Recall")
        try requireText("Ready to build?")
        // Finish the second replay so another run begins with the same completed build state.
        try startAndWaitForAnswer()
        for cell in second.cells { try selectCell(cell, columns: second.columns) }
        try tap("Check")
        try requireText("Completed floors 30/30")
        try tap("Map")
        try screenBack()
        app.terminate()
        app.launch()
        try app.openTowerYardAfterLaunch()
        try requireLabel("Floors 30/30")
        XCTAssertFalse(app.buttons["Resume Round"].exists)
    }

    /// Targeted continuation after campaign coverage already passed.
    func testPracticeAndEndless() throws {
        executionTimeAllowance = 900
        try returnToYard()
        try exercisePractice()
        try exerciseEndless()
    }

    func testEndlessRunControls() throws {
        try app.openTowerYardAfterLaunch()
        try exerciseEndless()
    }

    func testEndlessHomeControlsAfterPause() throws {
        try app.openTowerYardAfterLaunch()
        try tap("Resume Run")
        try tap("Pause")
        try tap("Home")
        let start = app.buttons["Start New Run"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(start.isEnabled && start.isHittable)
        let frame = start.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        try requireText("Start a new run?")
        try tap("Cancel")
    }

    /// Requires the guided Practice attempts and completed campaign produced above.
    func testHistoryAndSettings() throws {
        executionTimeAllowance = 600
        try returnToYard()
        try exerciseHistory()
        try exerciseSettings()
    }

    func testHistoryFiltersAndRecords() throws {
        try app.openTowerYardAfterLaunch()
        try exerciseHistory()
    }

    private func exercisePractice() throws {
        for rule in ["Recall", "Sequence", "Focus"] {
            try XCTContext.runActivity(named: "Guided Practice: \(rule), empty preview, full-size facade, exact answer, review") { _ in
                try tap("Practice")
                try chooseOption(rule)
                try chooseOption("4 × 6")
                if rule == "Focus" { try chooseOption("4s") }
                try setSwitch("Guided Study", enabled: true)
                XCTAssertEqual(visibleSignalLabels().count, 0, "Setup must not expose a generated pattern")
                try tap("Start Practice")
                try tap("Start")
                var cells: [Int] = []
                if rule == "Sequence" {
                    for _ in 0..<12 {
                        try waitForGoldSignal()
                        let labels = visibleSignalLabels()
                        XCTAssertEqual(labels.count, 1)
                        cells.append(try cellIndex(from: labels[0], columns: 4))
                        if app.buttons["Start Recall"].exists { try tap("Start Recall"); break }
                        try tap("Next Signal")
                    }
                } else {
                    try waitForGoldSignal()
                    cells = try visibleSignalLabels().map { try cellIndex(from: $0, columns: 4) }.sorted()
                    XCTAssertFalse(cells.isEmpty)
                    if rule == "Focus" {
                        XCTAssertFalse(visibleDistractorLabels().isEmpty)
                        capture("05 Guided Focus study")
                    }
                    try tap("Hide Pattern")
                }
                try waitForAnswer()
                try assertBoard(columns: 4, rows: 6)
                for cell in cells { try selectCell(cell, columns: 4) }
                try tap("Check")
                try requireText(rule == "Sequence" ? "Sequence Matched" : "Exact Match")
                try requireText("Guided Study")
                try reviewCurrentResult(sequence: rule == "Sequence")
                try tap("Change Setup")
                XCTAssertTrue(app.buttons[rule].isSelected)
                XCTAssertEqual(app.switches["Guided Study"].value as? String, "1")
                try screenBack()
            }
        }

    }

    private func exerciseEndless() throws {
        try XCTContext.runActivity(named: "Endless rotation, collapse, saved run, explicit stop and new run") { _ in
            if app.buttons["Resume Run"].exists {
                try tapStartNewRun()
                try tap("End Current Run and Start New")
            } else { try tap("Endless Tower") }
            // A pre-existing completed run is opened without overwriting its summary.
            if app.staticTexts["Build Collapsed"].exists { try tap("New Run") }
            for attempt in 0..<3 {
                try startAndWaitForAnswer()
                if app.buttons["Undo"].exists {
                    // Adjacent repeated indices cannot be a valid generated sequence.
                    for _ in 0..<12 where !app.buttons["Check"].isEnabled { try selectCell(0, columns: 3) }
                }
                try tap("Check")
                if attempt < 2 { try requireText("Try Again"); try tap("Continue") }
                else { try requireText("Build Collapsed") }
            }
            try tap("New Run")
            try tap("Pause")
            try tap("Home")
            try tap("Resume Run")
            try requireText("Ready to build?")
            try tap("Pause")
            try tap("Home")
            try tapStartNewRun()
            try tap("End Current Run and Start New")
            try tap("Pause")
            try tap("Home")
        }

    }

    private func tapStartNewRun() throws {
        let resume = app.buttons["Resume Run"]
        let start = app.buttons["Start New Run"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5) && start.exists)
        XCTAssertEqual(resume.frame.width, start.frame.width, accuracy: 1)
        XCTAssertEqual(resume.frame.height, start.frame.height, accuracy: 1)
        XCTAssertEqual(resume.frame.midY, start.frame.midY, accuracy: 1)
        try tapElement(start)
    }

    private func exerciseHistory() throws {
        try XCTContext.runActivity(named: "History filters, immutable saved result, runs and lifetime records") { _ in
            try tap("History")
            try chooseOption("Attempts")
            try chooseOption("Focus")
            if !(app.buttons["Filters"].value as? String ?? "").hasPrefix("Expanded") {
                try tap("Filters")
            }
            try selectHistoryFilter(field: "Source", desired: "Practice")
            try selectHistoryFilter(field: "Facade", desired: "4 × 6")
            try selectHistoryFilter(field: "Study", desired: "Guided")
            try selectHistoryFilter(field: "Timing", desired: "4 seconds")
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@ AND label CONTAINS %@", "Exact Match", "Practice", "Focus")).firstMatch
            let list = app.scrollViews.firstMatch
            if row.exists && row.frame.midY >= list.frame.maxY { list.swipeUp(velocity: .slow) }
            try tapElement(row)
            try requireText("Saved Attempt")
            try reviewCurrentResult(sequence: false)
            try tap("Back")
            try chooseOption("Runs")
            try requireText("Lifetime records")
            try requireText("Stopped")
            try screenBack()
        }

    }

    func testSettingsPersistIndependentlyAndCancelReset() throws {
        try app.openTowerYardAfterLaunch()
        try exerciseSettings()
    }

    private func exerciseSettings() throws {
        try XCTContext.runActivity(named: "Independent preferences, relaunch and cancel reset") { _ in
            let floors = app.descendants(matching: .any)["yard.counter.floors"].firstMatch
            let stars = app.descendants(matching: .any)["yard.counter.stars"].firstMatch
            XCTAssertTrue(floors.waitForExistence(timeout: 8) && stars.exists)
            let previousFloors = floors.label
            let previousStars = stars.label
            try tap("Settings")
            let titles = ["Sound Effects", "Music", "Haptics", "Rivet Hints"]
            let original = try titles.map { try switchIsOn($0) }
            var expected = original
            for index in titles.indices {
                expected[index].toggle()
                try setSwitch(titles[index], enabled: expected[index])
                XCTAssertEqual(try titles.map { try switchIsOn($0) }, expected, "Changing \(titles[index]) altered another preference.")
            }
            app.terminate()
            app.launch()
            try app.openTowerYardAfterLaunch()
            try tap("Settings")
            XCTAssertEqual(try titles.map { try switchIsOn($0) }, expected)
            try tap("Reset All Data")
            try requireText("Reset All Data?")
            XCTAssertTrue(app.buttons["Delete All Local Data"].exists)
            try tap("Cancel")
            let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                                   object: app.buttons["Delete All Local Data"])
            XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 5), .completed)
            XCTAssertEqual(try titles.map { try switchIsOn($0) }, expected)

            for index in titles.indices { try setSwitch(titles[index], enabled: original[index]) }
            XCTAssertEqual(try titles.map { try switchIsOn($0) }, original)
            try tap("Privacy Policy")
            try requireText("Your game")
            try tap("Done")
            try tap("About")
            try requireText("Stored on your device")
            try tap("Done")
            try tap("How to Play")
            try requireText("Remember the windows")
            try tap("Done")
            try screenBack()
            try app.waitForTowerYard()
            XCTAssertEqual(floors.label, previousFloors)
            XCTAssertEqual(stars.label, previousStars)
        }
    }

    private func requireHome() throws {
        guard app.buttons["Settings"].waitForExistence(timeout: 15),
              app.buttons["Campaign"].exists else { throw JourneyError.missingElement("Tower Yard") }
    }

    private func returnToYard() throws {
        if app.buttons["Settings"].waitForExistence(timeout: 3) { return }
        if app.buttons["Pause"].exists { try tap("Pause") }
        if app.buttons["Home"].exists {
            try tap("Home")
        } else if app.buttons["Back to Map"].exists {
            try tap("Back to Map")
        } else if app.buttons["Map"].exists {
            try tap("Map")
        }
        if app.buttons["Leave"].exists { try tap("Leave") }
        if !app.buttons["Settings"].exists { try screenBack() }
        try requireHome()
    }

    private func completeOnboarding(replay: Bool) throws {
        for title in [
            "Tower Window Recall",
            "Remember the windows",
            "Follow the light",
            "Choose the right signals"
        ] {
            try requireText(title)
            try tap("Next")
        }
        try requireText("Keep your tower standing")
        try tap(replay ? "Done" : "Start Building")
        if replay { try requireText("Settings") }
    }

    private func openLevel(_ level: LevelFixture) throws {
        try tap("Campaign")
        try tapLevelNode(level)
        let actions = ["Play", "Resume", "Replay", "Rebuild"]
        for action in actions where app.buttons[action].exists { try tap(action); return }
        XCTFail("No action in level details: \(level.id)")
        throw JourneyError.missingElement(level.id)
    }

    private func tapLevelNode(_ level: LevelFixture) throws {
        let titles = ["recall": "Window Recall", "sequence": "Light Sequence", "focus": "Signal Focus"]
        let number = Int(level.id.dropFirst()) ?? 1
        let label = "Level \(number), \(level.title), \(titles[level.rule]!)"
        let node = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
        if !node.exists {
            print("TWR_MAP_TREE_BEGIN\n" + app.debugDescription + "\nTWR_MAP_TREE_END")
        }
        if !node.exists || !node.isHittable {
            for _ in 0..<4 { app.swipeDown(); if node.exists && node.isHittable { break } }
        }
        try tapElement(node)
        try requireText(level.title)
    }

    private func startAndWaitForAnswer() throws { try tap("Start"); try waitForAnswer() }

    private func waitForAnswer() throws {
        guard app.buttons["Check"].waitForExistence(timeout: 15) else {
            XCTFail("Answer phase did not appear")
            throw JourneyError.missingElement("Check")
        }
    }

    private func window(_ index: Int, columns: Int) -> XCUIElement {
        let label = "Row \(index / columns + 1), Column \(index % columns + 1)"
        return app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", label, label + ", ")).firstMatch
    }

    private func selectCell(_ index: Int, columns: Int) throws { try tapElement(window(index, columns: columns)) }

    private func assertBoard(columns: Int, rows: Int) throws {
        XCTAssertEqual(visibleSignalLabels().count, 0, "Gold signals leaked into the answer accessibility tree")
        XCTAssertEqual(visibleDistractorLabels().count, 0, "Distractors leaked into the answer accessibility tree")
        let screen = app.frame.insetBy(dx: -1, dy: -1)
        for index in 0..<(columns * rows) {
            let cell = window(index, columns: columns)
            XCTAssertTrue(cell.exists, "Missing cell \(index)")
            XCTAssertGreaterThanOrEqual(cell.frame.width, 44)
            XCTAssertGreaterThanOrEqual(cell.frame.height, 44)
            XCTAssertTrue(screen.contains(cell.frame), "Cell \(index) outside the app frame: \(cell.frame)")
        }
    }

    private func visibleSignalLabels() -> [String] { signalLabels(containing: ", gold circle") + signalLabels(containing: ", signal ") }
    private func visibleDistractorLabels() -> [String] { signalLabels(containing: ", blue diamond") }
    private func signalLabels(containing suffix: String) -> [String] {
        let predicate = NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Row ", suffix)
        return Array(Set(app.descendants(matching: .any).matching(predicate).allElementsBoundByIndex.map(\.label))).sorted()
    }

    private func waitForGoldSignal() throws {
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND (label CONTAINS %@ OR label CONTAINS %@)", "Row ", ", gold circle", ", signal ")).firstMatch
        guard element.waitForExistence(timeout: 10) else { throw JourneyError.missingElement("visible gold circle") }
    }

    private func cellIndex(from label: String, columns: Int) throws -> Int {
        let coordinate = label.split(separator: ",").prefix(2).joined(separator: ",")
        let numbers = coordinate.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        guard numbers.count == 2, numbers[0] > 0, numbers[1] > 0 else { throw JourneyError.invalidCoordinate(label) }
        return (numbers[0] - 1) * columns + numbers[1] - 1
    }

    private func reviewCurrentResult(sequence: Bool) throws {
        try tap("Review")
        try requireText("Window Review")
        if sequence { try requireText("Tap a step to locate both windows.") }
        else { try requireText("Original") }
        try tap("Back")
    }

    private func selectHistoryFilter(field: String, desired: String) throws {
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", field + ", ")).firstMatch
        try reveal(picker)
        if picker.label == field + ", " + desired { return }
        if picker.value as? String != "Expanded" { picker.tap() }
        XCTAssertEqual(picker.value as? String, "Expanded")
        try tap(desired)
        let selected = app.buttons[field + ", " + desired]
        XCTAssertTrue(selected.waitForExistence(timeout: 8))
        XCTAssertEqual(selected.value as? String, "Collapsed")
    }

    private func chooseOption(_ title: String) throws {
        try tapElement(app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch)
    }

    private func screenBack() throws {
        try tap("Back")
    }

    private func switchIsOn(_ title: String) throws -> Bool {
        let toggle = app.switches[title]
        try reveal(toggle)
        guard let value = toggle.value as? String else { throw JourneyError.missingElement(title) }
        switch value.lowercased() {
        case "1", "on": return true
        case "0", "off": return false
        default: throw JourneyError.missingElement("Boolean value for " + title)
        }
    }

    private func setSwitch(_ title: String, enabled: Bool) throws {
        if try switchIsOn(title) != enabled { try tapElement(app.switches[title]) }
    }

    private func tap(_ title: String) throws {
        let query = app.buttons.matching(NSPredicate(format: "label == %@", title))
        if let visible = query.allElementsBoundByIndex.first(where: { $0.isHittable && $0.isEnabled }) {
            visible.tap(); return
        }
        try tapElement(query.firstMatch)
    }

    private func tapElement(_ element: XCUIElement) throws {
        try reveal(element)
        guard element.isEnabled else {
            let enabled = NSPredicate(format: "enabled == true")
            guard XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: enabled, object: element)], timeout: 10) == .completed else {
                throw JourneyError.missingElement("Enabled \(element.label)")
            }
            element.tap(); return
        }
        element.tap()
    }

    private func reveal(_ element: XCUIElement) throws {
        _ = element.waitForExistence(timeout: 8)
        if element.exists && element.isHittable { return }
        for _ in 0..<5 { app.swipeUp(); if element.exists && element.isHittable { return } }
        for _ in 0..<6 { app.swipeDown(); if element.exists && element.isHittable { return } }
        print("TWR_FAILURE_TREE_BEGIN\n" + app.debugDescription + "\nTWR_FAILURE_TREE_END")
        capture("Failure interface")
        XCTFail("Element is not hittable: \(element)")
        throw JourneyError.missingElement(element.exists ? element.label : "Missing requested element")
    }

    private func requireText(_ title: String, timeout: TimeInterval = 10) throws {
        let exact = app.staticTexts.matching(NSPredicate(format: "label == %@", title)).firstMatch
        if exact.waitForExistence(timeout: timeout) { return }
        let navigationTitle = app.navigationBars[title]
        if navigationTitle.exists { return }
        try reveal(exact)
    }

    private func requireLabel(_ label: String) throws {
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
        if element.waitForExistence(timeout: 10) { return }
        try reveal(element)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private enum JourneyError: Error { case missingElement(String), invalidCoordinate(String) }
    private struct LevelFixture {
        let id: String
        let title: String
        let rule: String
        let columns: Int
        let rows: Int
        let cells: [Int]
    }

    // Generated from the bundled content.json, contentVersion 1.0.0. No second resource copy.
    private var campaign: [LevelFixture] { [
        LevelFixture(id: "L01", title: "First Lights", rule: "recall", columns: 3, rows: 4, cells: [0, 11]),
        LevelFixture(id: "L02", title: "Canal Corner", rule: "recall", columns: 3, rows: 4, cells: [0, 3, 4]),
        LevelFixture(id: "L03", title: "Up the Wall", rule: "sequence", columns: 3, rows: 4, cells: [1, 10]),
        LevelFixture(id: "L04", title: "Bridge Turn", rule: "sequence", columns: 3, rows: 4, cells: [0, 5, 9]),
        LevelFixture(id: "L05", title: "Warm Moorings", rule: "focus", columns: 3, rows: 4, cells: [0, 11]),
        LevelFixture(id: "L06", title: "Lantern Gap", rule: "focus", columns: 3, rows: 4, cells: [3, 4, 10]),
        LevelFixture(id: "L07", title: "Brick Steps", rule: "recall", columns: 3, rows: 4, cells: [0, 3, 4, 7]),
        LevelFixture(id: "L08", title: "Open Courtyard", rule: "recall", columns: 3, rows: 4, cells: [0, 2, 3, 5, 10]),
        LevelFixture(id: "L09", title: "Corner Relay", rule: "sequence", columns: 3, rows: 4, cells: [2, 9, 4]),
        LevelFixture(id: "L10", title: "Broken Stair", rule: "sequence", columns: 3, rows: 4, cells: [0, 4, 8, 10]),
        LevelFixture(id: "L11", title: "Copper Signals", rule: "focus", columns: 3, rows: 4, cells: [1, 4, 11]),
        LevelFixture(id: "L12", title: "Quiet Square", rule: "focus", columns: 3, rows: 4, cells: [0, 1, 3, 4]),
        LevelFixture(id: "L13", title: "Split Foundations", rule: "recall", columns: 4, rows: 5, cells: [0, 1, 4, 15, 19]),
        LevelFixture(id: "L14", title: "Missing Rung", rule: "recall", columns: 4, rows: 5, cells: [1, 5, 9, 11, 15, 19]),
        LevelFixture(id: "L15", title: "Return to Base", rule: "sequence", columns: 4, rows: 5, cells: [0, 5, 0, 18]),
        LevelFixture(id: "L16", title: "Crosswind Route", rule: "sequence", columns: 4, rows: 5, cells: [3, 12, 6, 12, 17]),
        LevelFixture(id: "L17", title: "Warm Passage", rule: "focus", columns: 4, rows: 5, cells: [0, 4, 5, 18]),
        LevelFixture(id: "L18", title: "Signal Islands", rule: "focus", columns: 4, rows: 5, cells: [1, 2, 6, 16, 17]),
        LevelFixture(id: "L19", title: "Offset Arches", rule: "recall", columns: 4, rows: 5, cells: [0, 1, 4, 6, 10, 14, 19]),
        LevelFixture(id: "L20", title: "Harbor Windows", rule: "recall", columns: 4, rows: 5, cells: [0, 3, 4, 7, 10, 14, 17, 18]),
        LevelFixture(id: "L21", title: "Glass Return", rule: "sequence", columns: 4, rows: 5, cells: [16, 5, 10, 5, 3]),
        LevelFixture(id: "L22", title: "Skyline Switch", rule: "sequence", columns: 4, rows: 5, cells: [0, 15, 6, 19, 6, 12]),
        LevelFixture(id: "L23", title: "Clear Channels", rule: "focus", columns: 4, rows: 5, cells: [0, 4, 8, 15, 19]),
        LevelFixture(id: "L24", title: "Amber Terrace", rule: "focus", columns: 4, rows: 5, cells: [1, 2, 5, 10, 14, 18]),
        LevelFixture(id: "L25", title: "Crown Framework", rule: "recall", columns: 4, rows: 6, cells: [0, 1, 4, 7, 11, 14, 18, 21, 22]),
        LevelFixture(id: "L26", title: "City Constellation", rule: "recall", columns: 4, rows: 6, cells: [0, 3, 4, 7, 9, 10, 14, 18, 20, 23]),
        LevelFixture(id: "L27", title: "High Return", rule: "sequence", columns: 4, rows: 6, cells: [0, 21, 6, 17, 6, 23]),
        LevelFixture(id: "L28", title: "Final Circuit", rule: "sequence", columns: 4, rows: 6, cells: [3, 16, 9, 22, 9, 0, 16]),
        LevelFixture(id: "L29", title: "Golden Bearings", rule: "focus", columns: 4, rows: 6, cells: [0, 4, 9, 10, 19, 23]),
        LevelFixture(id: "L30", title: "Crown Beacons", rule: "focus", columns: 4, rows: 6, cells: [1, 2, 6, 12, 16, 21, 23]),
    ] }
}
