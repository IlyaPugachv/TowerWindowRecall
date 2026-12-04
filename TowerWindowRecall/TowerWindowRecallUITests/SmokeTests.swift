import XCTest
import UIKit

@MainActor
final class SmokeTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "TowerWindowRecall.TowerWindowRecall")

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    func testLaunchAndExposeInterface() throws {
        let loader = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "Loading Tower Window Recall")
        ).firstMatch
        // launch() may return after UIKit has already finished presenting the short loader.
        // Record whether XCTest observed it, then require a real, stable launch destination.
        print("TWR_LAUNCH_LOADER_OBSERVED=\(loader.exists)")
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in
            !loader.exists && (app.towerYardIsInteractive || app.hasInteractiveButton("Skip tour")
                || app.hasInteractiveButton("Next") && app.hasInteractiveButton("Skip")
                || app.buttons["Review"].exists)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed)
        XCTAssertFalse(app.staticTexts["Site Paused"].exists, "A saved draft should open on Home.")
    }

    func testResponsiveDashboardSettingsAndPractice() throws {
        try app.openTowerYardAfterLaunch()
        let campaign = app.buttons["Campaign"]
        let practice = app.buttons["Practice"]
        for button in [campaign, practice] {
            XCTAssertTrue(button.isHittable)
            XCTAssertTrue(app.frame.contains(button.frame))
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        XCTAssertEqual(campaign.frame.height, practice.frame.height, accuracy: 1)
        XCTAssertEqual(campaign.frame.width, practice.frame.width, accuracy: 1)
        XCTAssertEqual(campaign.frame.midY, practice.frame.midY, accuracy: 1)
        let dashboard = XCTAttachment(screenshot: app.screenshot())
        dashboard.name = "Compact Home"
        dashboard.lifetime = .keepAlways
        add(dashboard)
        app.buttons["Settings"].tap()
        let toggles = ["Sound Effects", "Music", "Haptics", "Rivet Hints"]
        for title in toggles {
            XCTAssertTrue(app.switches[title].waitForExistence(timeout: 5), "Missing settings control: \(title)")
            XCTAssertTrue(["0", "1", "on", "off"].contains((app.switches[title].value as? String ?? "").lowercased()))
        }
        app.buttons["Back"].tap()
        try app.waitForTowerYard()
        practice.tap()
        XCTAssertTrue(app.buttons["Start Practice"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Back"].isHittable)
        app.buttons["Back"].tap()
        try app.waitForTowerYard()
    }

    func testMenuTransitionHitches() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Hitch metrics require iOS 26 or newer.") }
        try app.openTowerYardAfterLaunch()
        let options = XCTMeasureOptions()
        options.iterationCount = 1
        measure(metrics: [XCTHitchMetric(application: app)], options: options) {
            for title in ["Settings", "History"] {
                let destination = app.buttons[title]
                XCTAssertTrue(destination.waitForExistence(timeout: 5))
                destination.tap()
                let back = app.buttons["Back"]
                XCTAssertTrue(back.waitForExistence(timeout: 5))
                back.tap()
                XCTAssertTrue(app.buttons["Campaign"].waitForExistence(timeout: 5))
            }
        }
    }

    func testHomeBackgroundMovesAfterGameplayAndForegroundReturn() throws {
        guard !UIAccessibility.isReduceMotionEnabled, !UIAccessibility.isReduceTransparencyEnabled else {
            throw XCTSkip("Home intentionally uses a static background with these system settings.")
        }
        try app.openTowerYardAfterLaunch()
        guard !app.buttons["Resume Round"].exists else {
            throw XCTSkip("Preserving the existing unfinished round on this device.")
        }
        app.buttons["Practice"].tap()
        let start = app.buttons["Start Practice"]
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        start.tap()
        let pause = app.buttons["Pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
        let guide = app.buttons["rivet.continue"]
        if guide.exists && guide.isHittable { guide.tap() }
        pause.tap()
        XCTAssertTrue(app.staticTexts["Site Paused"].waitForExistence(timeout: 5))
        let home = app.buttons["Home"]
        for _ in 0..<4 where !home.isHittable { app.swipeUp() }
        XCTAssertTrue(home.isHittable)
        home.tap()
        try app.waitForTowerYard()
        XCUIDevice.shared.press(.home)
        app.activate()
        try app.waitForTowerYard()
        Thread.sleep(forTimeInterval: 1) // Let UIKit finish the foreground transition before sampling.

        let before = try backgroundPixels()
        Thread.sleep(forTimeInterval: 1.8)
        let after = try backgroundPixels()
        let changes = zip(before, after).filter { abs(Int($0.0) - Int($0.1)) >= 3 }.count
        let fraction = Double(changes) / Double(before.count)
        print("TWR_HOME_BACKGROUND_DELTA changed=\(changes) samples=\(before.count) fraction=\(fraction)")
        XCTAssertGreaterThan(fraction, 0.01, "The harbor artwork should keep moving after returning to Home.")
    }

    private func backgroundPixels() throws -> [UInt8] {
        let image = try XCTUnwrap(app.screenshot().image.cgImage)
        // The dashboard has a 20-point inset. This 8-point strip along the left edge is exposed harbor artwork on every phone.
        let scale = CGFloat(image.width) / app.frame.width
        let region = CGRect(x: 4 * scale, y: CGFloat(image.height) * 0.32,
                            width: 8 * scale, height: CGFloat(image.height) * 0.40)
        let harbor = try XCTUnwrap(image.cropping(to: region.integral))
        let width = 12
        let height = 180
        var samples = [UInt8](repeating: 0, count: width * height)
        try samples.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.interpolationQuality = .medium
            context.draw(harbor, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return samples
    }
}

@MainActor
extension XCUIApplication {
    var towerYardIsInteractive: Bool {
        hasInteractiveButton("Settings") && hasInteractiveButton("History") && buttons["Campaign"].exists
            && !buttons["Review"].exists && !buttons["Pause"].exists
    }

    fileprivate func hasInteractiveButton(_ name: String) -> Bool {
        let button = buttons[name]
        return button.exists && button.isHittable
    }

    func waitForTowerYard() throws {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.hasInteractiveButton("Skip tour") || self.towerYardIsInteractive
        }, object: nil)
        guard XCTWaiter.wait(for: [ready], timeout: 12) == .completed else { throw YardEntryError.missingDashboard }
        if hasInteractiveButton("Skip tour") {
            buttons["Skip tour"].tap()
            let interactive = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.towerYardIsInteractive }, object: nil)
            guard XCTWaiter.wait(for: [interactive], timeout: 8) == .completed else { throw YardEntryError.missingDashboard }
        }
    }

    /// The app can start on the introduction, Home, or an already saved result. Never discard an answer or reset a profile.
    func openTowerYardAfterLaunch() throws {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.hasInteractiveButton("Skip tour") || self.towerYardIsInteractive || self.hasInteractiveButton("Skip") || self.buttons["Review"].exists
        }, object: nil)
        guard XCTWaiter.wait(for: [ready], timeout: 20) == .completed else { throw YardEntryError.missingDashboard }
        let review = buttons["Review"]
        if review.waitForExistence(timeout: 0.8) && (buttons["Map"].exists || buttons["Home"].exists) {
            let home = buttons["Home"]
            let returnsToMap = !home.exists
            let exit = returnsToMap ? buttons["Map"] : home
            for _ in 0..<6 where !exit.isHittable { swipeUp() }
            guard exit.isHittable else { throw YardEntryError.missingDashboard }
            exit.tap()
            if returnsToMap {
                if staticTexts["District Complete"].waitForExistence(timeout: 1) {
                    let close = buttons["Close"]
                    for _ in 0..<4 where !close.isHittable { swipeUp() }
                    guard close.isHittable else { throw YardEntryError.missingDashboard }
                    close.tap()
                }
                let back = buttons["Back"]
                guard back.waitForExistence(timeout: 5), back.isHittable else { throw YardEntryError.missingDashboard }
                back.tap()
            }
        } else if hasInteractiveButton("Skip") {
            buttons["Skip"].tap()
        }
        try waitForTowerYard()
    }

    private enum YardEntryError: Error { case missingDashboard }
}
