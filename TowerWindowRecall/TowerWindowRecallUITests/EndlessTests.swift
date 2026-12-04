import XCTest

/// Observes the same public, timed signals as a player. No archive access or seeded state.
@MainActor
final class EndlessTests: XCTestCase {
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

    func testSixFloorsAdvanceDifficultyAndKeepRecord() throws {
        executionTimeAllowance = 300
        try returnToYard()
        try startFreshRun()

        // content.json: six successful floors per band; Recall → Sequence → Focus.
        let rules: [Rule] = [.recall, .sequence, .focus, .recall, .sequence, .focus]
        var bestHeight = 0
        for (index, rule) in rules.enumerated() {
            try XCTContext.runActivity(named: "Endless floor \(index + 1): exact \(rule.rawValue)") { _ in
                try text(rule.rawValue)
                let observed = try study(rule: rule, expectedSignals: 3)
                if index == 0 { try assertFacade(columns: 3, rows: 4) }
                try answer(observed, rule: rule)
                try text("Height \(index + 1) · Streak \(index + 1)")
                bestHeight = try recordOnResult()
                XCTAssertGreaterThanOrEqual(bestHeight, index + 1)
            }
            try tap("Continue")
        }

        try XCTContext.runActivity(named: "The seventh round uses band two: five targets on a 3 × 4 facade") { _ in
            try text("Recall")
            let observed = try study(rule: .recall, expectedSignals: 5)
            try assertFacade(columns: 3, rows: 4)
            try text("Selected 0 · Targets 5")
            try answer(observed, rule: .recall)
            try text("Height 7 · Streak 7")
            bestHeight = try recordOnResult()
            XCTAssertGreaterThanOrEqual(bestHeight, 7)
        }

        try XCTContext.runActivity(named: "Pause, leave and resume preserve seven floors and full stability") { _ in
            try tap("Continue")
            // Reach an unsubmitted round so the explicit Leave confirmation is exercised.
            try tap("Start")
            XCTAssertTrue(app.buttons["Check"].waitForExistence(timeout: 10))
            try tap("Pause")
            try tap("Home")
            try text("Leave this round?")
            try tap("Leave")
            try text("TOWER YARD")
            try text("Height 7 · Stability 3/3")
            try tap("Resume Run")
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
            try text("Sequence")
            try tap("Pause")
            try tap("Home")
            try text("TOWER YARD")
            try text("Height 7 · Stability 3/3")
        }

        try XCTContext.runActivity(named: "Explicit replacement records Stopped and keeps the lifetime record") { _ in
            try tap("Start New Run")
            try text("Start a new run?")
            try tap("End Current Run and Start New")
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
            try text("Recall")
            try tap("Pause")
            try tap("Home")
            try text("Height 0 · Stability 3/3")
            try tap("History")
            try tap("Runs")
            try text("Lifetime records")
            let record = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@", "Best height")
            ).allElementsBoundByIndex.map(\.label).compactMap { label -> Int? in
                self.numbers(in: label).first
            }.max()
            guard let record else {
                throw HarnessFailure.missing("Combined lifetime Best height accessibility value")
            }
            XCTAssertEqual(record, bestHeight, "Starting a new run must retain the lifetime height record")
            try reveal(app.staticTexts["7 floors"].firstMatch)
            try text("7 floors")
            try text("Best streak 7 · 7 checks")
            try text("Stopped")
            try tapElement(app.navigationBars.buttons.firstMatch)
            try text("TOWER YARD")
        }
    }

    private func returnToYard() throws {
        let deadline = ProcessInfo.processInfo.systemUptime + 20
        while ProcessInfo.processInfo.systemUptime < deadline {
            if app.staticTexts["TOWER YARD"].exists || ["Pause", "Home", "Map", "Back to Map", "Skip"].contains(where: buttonIsInteractive) {
                break
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        for _ in 0..<8 {
            // The navigation tree can still contain the yard behind a game overlay.
            // Resolve the visible game first; existence alone never establishes Home.
            if buttonIsInteractive("Pause") {
                try tap("Pause")
            } else if yardIsInteractive {
                return
            } else if app.buttons["Home"].exists {
                try tap("Home")
                try confirmLeaveIfNeeded()
            } else if app.buttons["Back to Map"].exists {
                try tap("Back to Map")
                try confirmLeaveIfNeeded()
            } else if app.buttons["Map"].exists {
                try tap("Map")
            } else if buttonIsInteractive("Skip") {
                try tap("Skip")
            } else if app.navigationBars.buttons.firstMatch.exists && app.navigationBars.buttons.firstMatch.isHittable {
                try tapElement(app.navigationBars.buttons.firstMatch)
            } else {
                print("TWR_ENDLESS_ENTRY_TREE_BEGIN\n" + app.debugDescription + "\nTWR_ENDLESS_ENTRY_TREE_END")
                throw HarnessFailure.missing("Interactive route to Tower Yard")
            }
        }
        throw HarnessFailure.missing("Interactive Tower Yard")
    }

    private var yardIsInteractive: Bool {
        let title = app.staticTexts["TOWER YARD"]
        return title.exists && title.isHittable && buttonIsInteractive("Practice") && !buttonIsInteractive("Pause")
    }

    private func buttonIsInteractive(_ title: String) -> Bool {
        let button = app.buttons[title]
        return button.exists && button.isHittable
    }

    private func confirmLeaveIfNeeded() throws {
        let leave = app.buttons["Leave"]
        if leave.waitForExistence(timeout: 1) {
            try text("Leave this round?")
            try tapElement(leave)
        }
    }

    private func startFreshRun() throws {
        // This is the game's explicit replacement flow; it preserves the previous run in History.
        if app.buttons["Resume Run"].exists {
            try tap("Start New Run")
            try text("Start a new run?")
            try tap("End Current Run and Start New")
        } else {
            try tap("Endless Tower")
        }
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10), "Campaign Level 6 must already be complete")
    }

    private func study(rule: Rule, expectedSignals: Int) throws -> [Cell] {
        try tap("Start")
        let deadline = ProcessInfo.processInfo.systemUptime + 9
        let check = app.buttons["Check"]
        let signals = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Row ", ", gold circle")
        )
        var selected = Set<Cell>()
        var sequence: [Cell] = []
        var lastSignal: Cell?
        var snapshots = 0
        var answerReady = false

        // Never use waitForExistence here: its polling interval can miss a 600 ms pulse.
        // Gold alone is sampled; Focus distractors are public but never added to the answer.
        while ProcessInfo.processInfo.systemUptime < deadline {
            let snapshot = try app.snapshot()
            let allLabels = snapshotLabels(snapshot)
            let labels = Array(Set(allLabels.filter { $0.hasPrefix("Row ") && $0.contains(", gold circle") }))
            let visible = try labels.map(cell(from:))
            snapshots += 1
            if rule == .sequence {
                if visible.count == 1, let signal = visible.first, signal != lastSignal {
                    sequence.append(signal)
                    lastSignal = signal
                }
            } else {
                selected.formUnion(visible)
            }
            if allLabels.contains("Check") { answerReady = true; break }
            Thread.sleep(forTimeInterval: 0.02)
        }

        let observed = rule == .sequence ? sequence : selected.sorted()
        guard answerReady, observed.count == expectedSignals else {
            print("TWR_ENDLESS_CAPTURE rule=\(rule.rawValue) snapshots=\(snapshots) expected=\(expectedSignals) observed=\(observed) answerReady=\(answerReady)")
            // An incomplete observation cannot establish an answer/evaluation defect.
            throw HarnessFailure.captureIncomplete(rule: rule.rawValue, expected: expectedSignals, observed: observed.count)
        }
        XCTAssertTrue(signals.allElementsBoundByIndex.isEmpty, "Recall must hide the original gold signals")
        XCTAssertEqual(app.buttons["Undo"].exists, rule == .sequence)
        if rule == .sequence { XCTAssertFalse(check.isEnabled) }
        return observed
    }

    /// One immutable accessibility snapshot avoids resolving a live query after a timed signal disappears.
    private func snapshotLabels(_ snapshot: XCUIElementSnapshot) -> [String] {
        [snapshot.label] + snapshot.children.flatMap(snapshotLabels)
    }

    private func answer(_ observed: [Cell], rule: Rule) throws {
        for coordinate in observed {
            let prefix = "Row \(coordinate.row), Column \(coordinate.column)"
            let window = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", prefix, prefix + ", ")).firstMatch
            guard window.exists else { throw HarnessFailure.missing(prefix) }
            window.tap()
        }
        XCTAssertTrue(app.buttons["Check"].isEnabled)
        try tap("Check")
        try text(rule == .sequence ? "Sequence Matched" : "Exact Match")
    }

    private func assertFacade(columns: Int, rows: Int) throws {
        let windows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Row ")).allElementsBoundByIndex
        XCTAssertEqual(windows.count, columns * rows)
        let observed = try Set(windows.map { try cell(from: $0.label) })
        let expected = Set((1...rows).flatMap { row in (1...columns).map { Cell(row: row, column: $0) } })
        XCTAssertEqual(observed, expected)
    }

    private func recordOnResult() throws -> Int {
        let value = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Best height ")).firstMatch
        guard value.waitForExistence(timeout: 8), let record = numbers(in: value.label).first else {
            throw HarnessFailure.missing("Best height result value")
        }
        return record
    }

    private func cell(from label: String) throws -> Cell {
        let values = numbers(in: label)
        guard values.count == 2 else { throw HarnessFailure.missing("Window coordinates: " + label) }
        return Cell(row: values[0], column: values[1])
    }

    private func numbers(in label: String) -> [Int] {
        label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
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
        _ = element.waitForExistence(timeout: 5)
        if element.exists && element.isHittable { return }
        for _ in 0..<4 {
            app.swipeUp()
            if element.exists && element.isHittable { return }
        }
        for _ in 0..<5 {
            app.swipeDown()
            if element.exists && element.isHittable { return }
        }
        print("TWR_ENDLESS_FAILURE_TREE_BEGIN\n" + app.debugDescription + "\nTWR_ENDLESS_FAILURE_TREE_END")
        throw HarnessFailure.missing(element.exists ? element.label : "Requested UI element")
    }

    private func text(_ title: String, timeout: TimeInterval = 10) throws {
        let value = app.staticTexts.matching(NSPredicate(format: "label == %@", title)).firstMatch
        guard value.waitForExistence(timeout: timeout) else {
            print("TWR_ENDLESS_FAILURE_TREE_BEGIN\n" + app.debugDescription + "\nTWR_ENDLESS_FAILURE_TREE_END")
            throw HarnessFailure.missing(title)
        }
    }

    private enum Rule: String { case recall = "Recall", sequence = "Sequence", focus = "Focus" }

    private struct Cell: Hashable, Comparable {
        let row: Int
        let column: Int
        static func < (lhs: Cell, rhs: Cell) -> Bool {
            lhs.row == rhs.row ? lhs.column < rhs.column : lhs.row < rhs.row
        }
    }

    private enum HarnessFailure: Error, CustomStringConvertible {
        case missing(String)
        case captureIncomplete(rule: String, expected: Int, observed: Int)

        var description: String {
            switch self {
            case .missing(let label): return "UI harness could not locate: \(label)"
            case let .captureIncomplete(rule, expected, observed):
                return "UI capture incomplete for \(rule): observed \(observed) of \(expected) signals. This does not establish a product answer/evaluation failure."
            }
        }
    }
}
