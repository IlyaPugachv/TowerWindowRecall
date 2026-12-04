import SwiftUI

struct GameResultView: View {
    let app: GameAppModel
    let session: GameSession
    let result: AttemptResult
    let onNavigate: (AppRoute) -> Void
    @State private var review = false
    @State private var arrived = false
    @State private var visibleStars = 0
    @State private var navigating = false
    @Environment(\.presentYardAlert) private var presentYardAlert
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var saved: Bool { session.phase == .result }
    private var canShowRivet: Bool {
        scenePhase == .active && saved && !review && !navigating && !app.isNavigating
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ConstructionPanel {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(saved ? result.title : "Result could not be saved.")
                            .font(.yardDisplay(.largeTitle))
                            .accessibilityAddTraits(.isHeader)
                        let scoreLayout = typeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                            : AnyLayout(HStackLayout(spacing: 8))
                        scoreLayout {
                            score
                            compactScene
                        }
                        if saved {
                            VStack(alignment: .leading, spacing: 8) { modeSummary }
                        } else {
                            Text("Progress changes are not confirmed. You can retry saving this same answer.")
                                .font(.yardBody(.subheadline))
                        }
                    }
                }
                if saved, let districtID = result.completedDistrictID {
                    ConstructionPanel {
                        HStack {
                            Image("wr_ui_district_token").resizable().scaledToFit().frame(width: 46, height: 46).accessibilityHidden(true)
                            VStack(alignment: .leading) {
                                Text("District Complete").font(.yardBody(.headline))
                                Text(app.catalog?.districts.first(where: { $0.id == districtID })?.title ?? districtID)
                            }
                        }
                    }
                }
                actions.disabled(navigating || app.isNavigating)
            }
            .font(.yardBody(.body)).foregroundStyle(Palette.cream)
            .padding(22).frame(maxWidth: 480).frame(maxWidth: .infinity)
        }.rivetClipsTargets()
            .background(SceneBackground(district: result.pattern.difficultyBand))
            .rivetTour(step: canShowRivet ? .result : nil, app: app, message: accuracyTip)
            .sheet(isPresented: $review) {
                NavigationStack {
                    WindowReviewView(result: result).toolbar { ToolbarItem(placement: .topBarLeading) { Button("Back") { review = false } } }
                }
            }
            .task(id: saved && scenePhase == .active) {
                guard saved, scenePhase == .active else { return }
                if reduceMotion {
                    arrived = true
                    visibleStars = result.starsAwarded
                    return
                }
                withAnimation(result.collapsed ? .easeIn(duration: 0.5) : .spring(response: 0.45, dampingFraction: 0.85)) {
                    arrived = true
                }
                while visibleStars < result.starsAwarded {
                    do { try await Task.sleep(for: .milliseconds(90)) } catch { return }
                    withAnimation(.easeOut(duration: 0.16)) { visibleStars += 1 }
                }
            }
    }
    private var score: some View {
        VStack(alignment: .leading, spacing: 6) {
            let accuracy = Text("\(result.roundedAccuracy)%")
                .font(.yardDisplay(.largeTitle)).monospacedDigit().foregroundStyle(Palette.cream).lineLimit(1).minimumScaleFactor(0.75)
                .padding(.horizontal, 12).padding(.vertical, 2)
                .background(Palette.navy, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.gold, lineWidth: 2) }
            accuracy.rivetTarget(.result) { accuracy }
            if result.rule == .sequence {
                Text("\(result.correctSteps) of \(result.pattern.sequence.count) steps matched")
            } else {
                Text("Correct \(result.correctCells.count) · Missed \(result.missedCells.count) · Extra \(result.extraCells.count)")
            }
            if result.pattern.guided { Text("Guided Study").font(.yardBody(.caption).bold()) }
        }
        .font(.yardBody(.subheadline))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var compactScene: some View {
        resultScene.scaleEffect(0.53)
            .frame(width: 128, height: 118)
            .accessibilityHidden(true)
    }

    private var resultScene: some View {
        ZStack(alignment: .bottom) {
            TowerIllustration(floors: result.mode == .campaign ? max(0, app.archive.floors - (result.firstCompletion ? 1 : 0)) : result.mode == .endless ? max(0, result.height - (result.success ? 1 : 0)) : 0,
                              district: result.pattern.difficultyBand, showCrane: false)
                .frame(width: 240, height: 160)
            if saved && (result.firstCompletion || result.mode == .endless && result.success) {
                VStack(spacing: 0) {
                    Image("wr_crane_jib").resizable().scaledToFit().frame(height: 58)
                    Image("wr_crane_hook").resizable().scaledToFit().frame(height: 40)
                    RoundedRectangle(cornerRadius: 6).fill(Palette.blue).frame(width: 130, height: 30)
                        .overlay(HStack { ForEach(0..<3) { _ in RoundedRectangle(cornerRadius: 3).fill(Palette.cream).frame(width: 18, height: 16) } })
                        .offset(y: arrived || reduceMotion ? 0 : -35)
                }.padding(.bottom, 50)
            } else if saved && result.collapsed {
                Image("wr_facade_01").resizable().scaledToFit().frame(width: 110, height: 100)
                    .rotationEffect(.degrees(reduceMotion ? 0 : arrived ? 22 : 0)).offset(y: arrived || reduceMotion ? 12 : -35)
            } else {
                Image(result.success ? "wr_ui_star" : "wr_crane_hook").resizable().scaledToFit().frame(height: 95).padding(.bottom, 35)
            }
        }.frame(height: 220).accessibilityHidden(true)
    }
    @ViewBuilder private var modeSummary: some View {
        switch result.mode {
        case .campaign:
            Text("Completed floors \(app.archive.floors)/30").font(.yardBody(.headline))
            if result.success {
                StarsView(count: visibleStars)
                Text("Best: \(result.bestStars) stars · Floors \(app.archive.floors)/30").font(.yardBody(.subheadline))
                Text(result.firstCompletion ? "A new floor joins your skyline." : "Your best stars are safely kept.").font(.yardBody(.caption))
            }
            if let stability = result.remainingStability { StabilityMeter(value: stability).padding(8).background(Palette.navy, in: Capsule()) }
        case .endless:
            HStack {
                Image("wr_ui_record_emblem").resizable().scaledToFit().frame(width: 52, height: 52)
                VStack(alignment: .leading) {
                    Text("Height \(result.height) · Streak \(result.streak)").font(.yardBody(.headline))
                    Text("Best height \(app.archive.endlessRecords.bestHeight)")
                    if result.newRecord { Text("New Record!").bold() }
                }
            }
            if let stability = result.remainingStability { StabilityMeter(value: stability).padding(8).background(Palette.navy, in: Capsule()) }
        case .practice: Text("Practice streak · \(result.streak)").font(.yardBody(.headline))
        case .daily:
            if let daily = result.daily {
                Label(daily.title, systemImage: "calendar").font(.yardBody(.headline))
                Text(result.success ? "Daily blueprint completed · \(daily.day)" : "Daily blueprint · \(daily.day)")
                    .font(.yardBody(.subheadline))
            }
        }
    }
    @ViewBuilder private var actions: some View {
        let canRetryDaily = !result.success && result.daily?.day == DailyBlueprint.dayKey(for: Date())
        VStack(spacing: 10) {
            if !saved {
                ConstructionButton("Try Saving Again") { session.retrySaving() }
                ConstructionButton("Review", secondary: true) { review = true }
                ConstructionButton("Leave", secondary: true) {
                    presentYardAlert(YardAlert(title: "Leave without saving?",
                                               message: "This result and its progress changes will be lost.",
                                               symbol: "exclamationmark.triangle.fill", confirmTitle: "Leave",
                                               cancelTitle: "Cancel", isDestructive: true, confirm: exit))
                }
            } else {
                switch result.mode {
                case .campaign:
                    if result.success {
                        ConstructionButton(result.levelID == "L30" ? "View Skyline" : "Next Level", systemImage: "arrow.up") {
                            guard !navigating else { return }
                            app.finishRivetStep(.result)
                            navigating = true
                            Task {
                                defer { navigating = false }
                                if result.levelID == "L30" { await app.leaveSession(); onNavigate(.finale) }
                                else if let id = result.levelID, let number = Int(id.dropFirst()) {
                                    if let districtID = result.completedDistrictID { await app.markDistrictPresented(districtID) }
                                    await app.acknowledgeResult()
                                    await app.startCampaign(String(format: "L%02d", number + 1))
                                }
                            }
                        }
                        ConstructionButton("Replay", secondary: true) { continueRound() }
                    } else {
                        ConstructionButton(result.collapsed ? "Rebuild" : "Try Again") { continueRound() }
                    }
                case .endless:
                    ConstructionButton(result.collapsed ? "New Run" : "Continue") { continueRound() }
                case .practice:
                    ConstructionButton("New Pattern") { continueRound() }
                    ConstructionButton("Change Setup", secondary: true) {
                        app.finishRivetStep(.result)
                        Task { await app.leaveSession(resetPracticeStreak: false); onNavigate(.practice) }
                    }
                case .daily:
                    if canRetryDaily {
                        ConstructionButton("Try Again") { continueRound() }
                    } else {
                        ConstructionButton("Home") { exit() }
                    }
                }
                ConstructionButton("Review", systemImage: "square.grid.3x3", secondary: true) {
                    app.finishRivetStep(.result)
                    review = true
                }
                if result.mode != .daily || canRetryDaily {
                    ConstructionButton(result.mode == .campaign ? "Map" : "Home", secondary: true) { exit() }
                }
            }
        }
    }

    private var accuracyTip: String {
        result.rule == .sequence
            ? "Accuracy counts the steps you matched in order. Open Review to compare each step."
            : "Accuracy measures how closely your marks matched the pattern. Open Review to compare the windows."
    }

    private func continueRound() {
        app.finishRivetStep(.result)
        Task { await session.continueRound() }
    }

    private func exit() {
        if saved { app.finishRivetStep(.result) }
        Task { await app.leaveSession(); onNavigate(result.mode == .campaign ? .map : .home) }
    }
}
