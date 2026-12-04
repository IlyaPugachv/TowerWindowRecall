import SwiftUI

struct GameResultView: View {
    let app: GameAppModel
    let session: GameSession
    let result: AttemptResult
    let onNavigate: (AppRoute) -> Void
    @State private var review = false
    @State private var leaveUnsaved = false
    @State private var arrived = false
    @State private var visibleStars = 0
    @State private var navigating = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var saved: Bool { session.phase == .result }
    private var canShowRivet: Bool {
        scenePhase == .active && saved && !review && !leaveUnsaved && !navigating && !app.isNavigating
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                resultScene
                ConstructionPanel {
                    VStack(spacing: 12) {
                        Text(saved ? result.title : "Result could not be saved.").font(.largeTitle.bold()).multilineTextAlignment(.center)
                        let accuracy = Text("\(result.roundedAccuracy)%")
                            .font(.system(size: 54, weight: .bold, design: .rounded)).monospacedDigit()
                        accuracy.rivetTarget(.result) {
                            accuracy.shadow(color: .white, radius: 3)
                        }
                        if result.rule == .sequence { Text("\(result.correctSteps) of \(result.pattern.sequence.count) steps matched") }
                        else { Text("Correct \(result.correctCells.count) · Missed \(result.missedCells.count) · Extra \(result.extraCells.count)").font(.subheadline) }
                        if result.pattern.guided { Text("Guided Study").font(.caption.bold()) }
                        if saved { modeSummary }
                        else { Text("Progress changes are not confirmed. You can retry saving this same answer.").font(.subheadline).multilineTextAlignment(.center) }
                    }
                }
                if saved, let districtID = result.completedDistrictID {
                    ConstructionPanel {
                        HStack {
                            Image("wr_ui_district_token").resizable().scaledToFit().frame(width: 58, height: 58)
                            VStack(alignment: .leading) {
                                Text("District Complete").font(.headline)
                                Text(app.catalog?.districts.first(where: { $0.id == districtID })?.title ?? districtID)
                            }
                        }
                    }
                }
                actions.disabled(navigating || app.isNavigating)
            }.padding(18)
        }.rivetClipsTargets()
            .background(SceneBackground(district: result.pattern.difficultyBand))
            .rivetTour(step: canShowRivet ? .result : nil, app: app, message: accuracyTip)
            .sheet(isPresented: $review) {
                NavigationStack {
                    WindowReviewView(result: result).toolbar { ToolbarItem(placement: .topBarLeading) { Button("Back") { review = false } } }
                }
            }
            .confirmationDialog("Leave without saving?", isPresented: $leaveUnsaved, titleVisibility: .visible) {
                Button("Leave", role: .destructive) { exit() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("This result and its progress changes will be lost.") }
            .task(id: saved) {
                guard saved else { return }
                let motion: Animation = reduceMotion ? .easeOut(duration: 0.12) : result.collapsed ? .easeIn(duration: 0.56) : .spring(response: 0.43, dampingFraction: 0.78)
                withAnimation(motion) { arrived = true }
                if result.starsAwarded > 0 {
                    if reduceMotion { visibleStars = result.starsAwarded }
                    else {
                        for star in 1...result.starsAwarded {
                            do { try await Task.sleep(for: .milliseconds(90)) } catch { return }
                            withAnimation(.easeOut(duration: 0.14)) { visibleStars = star }
                        }
                    }
                }
            }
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
                        .offset(y: arrived ? 0 : -35)
                }.padding(.bottom, 50)
            } else if saved && result.collapsed {
                Image("wr_facade_01").resizable().scaledToFit().frame(width: 110, height: 100)
                    .rotationEffect(.degrees(reduceMotion ? 0 : arrived ? 22 : 0)).offset(y: arrived ? 12 : -35)
            } else {
                Image(result.success ? "wr_ui_star" : "wr_crane_hook").resizable().scaledToFit().frame(height: 95).padding(.bottom, 35)
            }
        }.frame(height: 220).accessibilityHidden(true)
    }
    @ViewBuilder private var modeSummary: some View {
        switch result.mode {
        case .campaign:
            Text("Completed floors \(app.archive.floors)/30").font(.headline)
            if result.success {
                StarsView(count: visibleStars)
                Text("Best: \(result.bestStars) stars · Floors \(app.archive.floors)/30").font(.subheadline)
                Text(result.firstCompletion ? "A new floor joins your skyline." : "Your best stars are safely kept.").font(.caption)
            }
            if let stability = result.remainingStability { StabilityMeter(value: stability).padding(8).background(Palette.navy, in: Capsule()) }
        case .endless:
            HStack {
                Image("wr_ui_record_emblem").resizable().scaledToFit().frame(width: 52, height: 52)
                VStack(alignment: .leading) {
                    Text("Height \(result.height) · Streak \(result.streak)").font(.headline)
                    Text("Best height \(app.archive.endlessRecords.bestHeight)")
                    if result.newRecord { Text("New Record!").bold() }
                }
            }
            if let stability = result.remainingStability { StabilityMeter(value: stability).padding(8).background(Palette.navy, in: Capsule()) }
        case .practice: Text("Practice streak · \(result.streak)").font(.headline)
        case .daily:
            if let daily = result.daily {
                Label(daily.title, systemImage: "calendar").font(.headline)
                Text(result.success ? "Daily blueprint completed · \(daily.day)" : "Daily blueprint · \(daily.day)")
                    .font(.subheadline)
            }
        }
    }
    @ViewBuilder private var actions: some View {
        let canRetryDaily = !result.success && result.daily?.day == DailyBlueprint.dayKey(for: Date())
        VStack(spacing: 10) {
            if !saved {
                ConstructionButton("Try Saving Again") { session.retrySaving() }
                ConstructionButton("Review", secondary: true) { review = true }
                ConstructionButton("Leave", secondary: true) { leaveUnsaved = true }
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
