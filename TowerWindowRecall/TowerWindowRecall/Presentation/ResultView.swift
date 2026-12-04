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
            VStack(spacing: 16) {
                resultHero
                ConstructionPanel {
                    VStack(alignment: .leading, spacing: 12) {
                        if saved {
                            modeSummary
                        } else {
                            Label("Progress not saved", systemImage: "exclamationmark.triangle.fill")
                                .font(.yardBody(.headline)).foregroundStyle(Palette.gold)
                            Text("Progress changes are not confirmed. You can retry saving this same answer.")
                                .font(.yardBody(.subheadline))
                        }
                        answerSummary
                    }
                }
                if saved, let districtID = result.completedDistrictID {
                    ConstructionPanel {
                        HStack(spacing: 12) {
                            Image("wr_ui_district_token").resizable().scaledToFit()
                                .frame(width: 50, height: 50).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("District Complete").font(.yardDisplay(.title2)).foregroundStyle(Palette.gold)
                                Text(app.catalog?.districts.first(where: { $0.id == districtID })?.title ?? districtID)
                                    .font(.yardBody(.subheadline))
                            }
                        }
                    }
                }
                actions.disabled(navigating || app.isNavigating)
            }
            .font(.yardBody(.body)).foregroundStyle(Palette.cream)
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: 480).frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .rivetClipsTargets()
        .background(SceneBackground(district: result.pattern.difficultyBand, paused: review || !canShowRivet))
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
    private var resultHero: some View {
        VStack(spacing: 12) {
            VStack(spacing: 3) {
                Text(result.mode.title.uppercased())
                    .font(.yardBody(.caption).weight(.semibold)).tracking(1.8)
                    .foregroundStyle(Palette.sky)
                Text(saved ? result.title : "Result could not be saved.")
                    .font(.yardDisplay(.largeTitle))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            if !typeSize.isAccessibilitySize { resultScene }
            score
            if saved, result.mode == .campaign, result.success {
                HStack(spacing: 12) {
                    ForEach(0..<3) { index in
                        Image("wr_ui_star").resizable().scaledToFit()
                            .frame(width: 42, height: 42)
                            .saturation(index < visibleStars ? 1 : 0)
                            .opacity(index < visibleStars ? 1 : 0.2)
                            .scaleEffect(index < visibleStars || reduceMotion ? 1 : 0.8)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(result.starsAwarded) of 3 stars")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .arcadePanel(radius: 22)
    }

    private var score: some View {
        let accuracy = VStack(spacing: 0) {
            Text("\(result.roundedAccuracy)%")
                .font(.custom("BarlowCondensed-Bold", size: 60, relativeTo: .largeTitle))
                .monospacedDigit()
                .foregroundStyle(saved && result.success ? Palette.gold : Palette.cream)
                .lineLimit(1).minimumScaleFactor(0.65)
            Text("ACCURACY")
                .font(.yardBody(.caption).weight(.semibold)).tracking(2)
                .foregroundStyle(Palette.cream.opacity(0.8))
        }
        return accuracy.rivetTarget(.result) { accuracy }
    }

    private var answerSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            if result.rule == .sequence {
                Label("\(result.correctSteps) of \(result.pattern.sequence.count) steps matched", systemImage: "list.number")
            } else {
                Text("Correct \(result.correctCells.count) · Missed \(result.missedCells.count) · Extra \(result.extraCells.count)")
            }
            if result.pattern.guided { Text("Guided Study").font(.yardBody(.caption).bold()) }
        }
        .font(.yardBody(.subheadline))
        .fixedSize(horizontal: false, vertical: true)
    }

    private var addsFloor: Bool {
        saved && (result.firstCompletion || result.mode == .endless && result.success)
    }

    private var displayedFloors: Int {
        guard saved else { return 0 }
        switch result.mode {
        case .campaign: return min(2, app.archive.floors)
        case .endless: return min(2, result.height)
        case .practice, .daily: return result.success ? 1 : 0
        }
    }

    private var resultScene: some View {
        ZStack(alignment: .bottom) {
            Image("wr_foundation_platform").resizable().scaledToFit()
                .frame(width: 234, height: 72)
            ForEach(0..<displayedFloors, id: \.self) { floor in
                Image("wr_loader_floor").resizable().scaledToFit()
                    .frame(width: 196, height: 65)
                    .padding(.bottom, 43 + CGFloat(floor) * 49)
                    .offset(y: addsFloor && floor == displayedFloors - 1 && !arrived && !reduceMotion ? -28 : 0)
            }
            if saved && result.collapsed {
                Image("wr_loader_floor").resizable().scaledToFit()
                    .frame(width: 150, height: 51)
                    .rotationEffect(.degrees(reduceMotion ? 12 : arrived ? 12 : 0))
                    .offset(x: 24, y: arrived || reduceMotion ? -30 : -54)
            } else if displayedFloors == 0 {
                Image("wr_crane_hook").resizable().scaledToFit()
                    .frame(height: 74).padding(.bottom, 55)
            }
            if saved && result.success {
                Image(result.newRecord ? "wr_ui_record_emblem" : "wr_ui_star")
                    .resizable().scaledToFit().frame(width: 52, height: 52)
                    .padding(.bottom, 98).offset(x: 103)
                    .scaleEffect(arrived || reduceMotion ? 1 : 0.75)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 164)
        .accessibilityHidden(true)
    }
    @ViewBuilder private var modeSummary: some View {
        switch result.mode {
        case .campaign:
            Text("Completed floors \(app.archive.floors)/30").font(.yardBody(.headline))
            if result.success {
                Text("Best result · \(result.bestStars) stars").font(.yardBody(.subheadline))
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
                ConstructionButton("Try Saving Again", usesGoldArtwork: true) { session.retrySaving() }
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
                        ConstructionButton(result.levelID == "L30" ? "View Skyline" : "Next Level", usesGoldArtwork: true) {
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
                        ConstructionButton(result.collapsed ? "Rebuild" : "Try Again", usesGoldArtwork: true) { continueRound() }
                    }
                case .endless:
                    ConstructionButton(result.collapsed ? "New Run" : "Continue", usesGoldArtwork: true) { continueRound() }
                case .practice:
                    ConstructionButton("New Pattern", usesGoldArtwork: true) { continueRound() }
                    ConstructionButton("Change Setup", secondary: true) {
                        app.finishRivetStep(.result)
                        Task { await app.leaveSession(resetPracticeStreak: false); onNavigate(.practice) }
                    }
                case .daily:
                    if canRetryDaily {
                        ConstructionButton("Try Again", usesGoldArtwork: true) { continueRound() }
                    } else {
                        ConstructionButton("Home", usesGoldArtwork: true) { exit() }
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
