import SwiftUI

struct GameResultView: View {
    let app: GameAppModel
    let session: GameSession
    let result: AttemptResult
    let onNavigate: (AppRoute) -> Void
    @Binding var review: Bool
    @State private var burstStart: ContinuousClock.Instant?
    @State private var navigating = false
    @Environment(\.presentYardAlert) private var presentYardAlert
    @Environment(\.isYardAlertPresented) private var alertPresented
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var saved: Bool { session.phase == .result }
    private var victory: Bool { saved && result.success }
    private var frontmost: Bool {
        scenePhase == .active && app.session === session && !review && !alertPresented
            && !navigating && !app.isNavigating
    }
    private var playsBurst: Bool { victory && frontmost && !reduceMotion }

    var body: some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(spacing: 16) {
                    resultCard(sceneHeight: min(230, max(154, bounds.size.height * 0.29)))
                    if saved, let districtID = result.completedDistrictID {
                        districtAward(districtID)
                    }
                    actions.disabled(navigating || app.isNavigating)
                }
                .font(.yardBody(.body)).foregroundStyle(Palette.cream)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity, minHeight: bounds.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .rivetClipsTargets()
        }
        .rivetTour(step: saved && frontmost && burstStart == nil ? .result : nil, app: app, message: accuracyTip)
        .sheet(isPresented: $review) {
            NavigationStack {
                WindowReviewView(result: result).toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Back") { AudioFeedback.shared.buttonTap(); review = false }
                    }
                }
            }
        }
        .task(id: playsBurst) {
            burstStart = nil
            guard victory, frontmost, session.consumeVictoryPresentation(for: result.roundID), !reduceMotion else { return }
            let clock = ContinuousClock()
            let start = clock.now
            burstStart = start
            do { try await clock.sleep(until: start.advanced(by: ResultLaunchScene.duration)) }
            catch { return }
            burstStart = nil
        }
    }

    private func resultCard(sceneHeight: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(spacing: 0) {
            header.padding(18)
            if victory {
                victoryStage(height: sceneHeight)
            } else if saved && !typeSize.isAccessibilitySize {
                setbackScene
            }
            VStack(alignment: .leading, spacing: 12) {
                if saved {
                    modeSummary
                    RivetResultCue(result: result)
                } else {
                    Label("Progress not saved", systemImage: "exclamationmark.triangle.fill")
                        .font(.yardBody(.headline)).foregroundStyle(Palette.gold)
                    Text("Progress changes are not confirmed. You can retry saving this same answer.")
                        .font(.yardBody(.subheadline))
                }
                Rectangle().fill(Palette.rim.opacity(0.35)).frame(height: 1)
                    .accessibilityHidden(true)
                answerSummary
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.panel)
        }
        .background(LinearGradient(colors: [Palette.panelTop, Palette.night],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Palette.sky.opacity(0.50), lineWidth: 1).allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.32), radius: 8, y: 4)
    }

    private var header: some View {
        let stacked = typeSize > .xLarge || !saved
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                             : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text([result.mode.title, result.levelID].compactMap { $0 }.joined(separator: " · ").uppercased())
                    .font(.yardBody(.caption).weight(.semibold)).tracking(1.5)
                    .foregroundStyle(Palette.sky)
                Text(saved ? result.title : "Result could not be saved.")
                    .font(.yardDisplay(.largeTitle))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            score
        }
    }

    private var score: some View {
        let accuracy = VStack(alignment: .leading, spacing: 0) {
            Text("\(result.roundedAccuracy)%")
                .font(.custom("BarlowCondensed-Bold", size: 38, relativeTo: .title))
                .monospacedDigit()
                .foregroundStyle(victory ? Palette.gold : Palette.cream)
            Text("ACCURACY")
                .font(.yardBody(.caption2).weight(.semibold)).tracking(1.4)
                .foregroundStyle(Palette.cream.opacity(0.82))
        }
        .fixedSize(horizontal: true, vertical: false)
        return accuracy.rivetTarget(.result) { accuracy }
    }

    @ViewBuilder private func victoryStage(height: CGFloat) -> some View {
        if let burstStart, playsBurst {
            TimelineView(.animation(minimumInterval: 1.0 / 60)) { _ in
                let progress = burstStart.duration(to: ContinuousClock().now) / ResultLaunchScene.duration
                stage(progress: min(1, max(0, progress)), height: height)
            }
        } else {
            let awaitingLaunch = playsBurst && session.hasPendingVictoryPresentation(for: result.roundID)
            stage(progress: awaitingLaunch ? 0 : 1, height: height)
        }
    }

    private func stage(progress: Double, height: CGFloat) -> some View {
        let floors = result.mode == .campaign || result.mode == .endless ? max(1, result.height) : 1
        return VStack(spacing: 0) {
            ResultLaunchScene(floorCount: floors, progress: progress,
                              seatsFloor: result.firstCompletion || result.mode == .endless)
                .frame(height: typeSize.isAccessibilitySize ? 136 : height)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            if result.mode == .campaign {
                HStack(spacing: 8) {
                    ForEach(0..<3) { index in
                        ZStack {
                            Image(systemName: "star").foregroundStyle(Palette.rim)
                            if index < result.starsAwarded {
                                let reveal = min(1, max(0, (progress - 0.44 - Double(index) * 0.11) / 0.16))
                                Image(decorative: "wr_ui_star").resizable().scaledToFit()
                                    .scaleEffect(0.72 + 0.28 * reveal)
                                    .opacity(reveal)
                            }
                        }
                        .frame(width: 26, height: 26)
                    }
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Palette.night)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(result.starsAwarded) of 3 stars")
            }
        }
    }

    private var setbackScene: some View {
        let floors = min(2, max(0, result.height))
        return ZStack(alignment: .bottom) {
            Image(decorative: "wr_foundation_platform").resizable().scaledToFit()
                .frame(width: 180, height: 55)
            ForEach(0..<floors, id: \.self) { floor in
                Image(decorative: "wr_loader_floor").resizable().scaledToFit()
                    .frame(width: 150, height: 50)
                    .padding(.bottom, 32 + CGFloat(floor) * 37)
            }
            if result.collapsed {
                Image(decorative: "wr_loader_floor").resizable().scaledToFit()
                    .frame(width: 130, height: 44)
                    .rotationEffect(.degrees(12)).offset(x: 24, y: -24)
            } else if floors == 0 {
                Image(decorative: "wr_crane_hook").resizable().scaledToFit()
                    .frame(height: 58).padding(.bottom, 44)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 12)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var answerSummary: some View {
        if result.rule == .sequence {
            Label("\(result.correctSteps) of \(result.pattern.sequence.count) steps matched", systemImage: "list.number")
                .font(.yardBody(.subheadline))
        } else {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                                                      : AnyLayout(HStackLayout(spacing: 10))
            layout {
                count("Correct", value: result.correctCells.count)
                count("Missed", value: result.missedCells.count)
                count("Extra", value: result.extraCells.count)
            }
        }
        if result.pattern.guided { Text("Guided Study").font(.yardBody(.caption).bold()) }
    }

    private func count(_ title: String, value: Int) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 8))
                                                 : AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
        return layout {
            Text("\(value)").font(.yardDisplay(.title2)).monospacedDigit()
            Text(title).font(.yardBody(.caption)).foregroundStyle(Palette.cream.opacity(0.84))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(value)")
    }

    private func districtAward(_ id: String) -> some View {
        ConstructionPanel {
            HStack(spacing: 12) {
                Image(decorative: "wr_ui_district_token").resizable().scaledToFit().frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("District Complete").font(.yardDisplay(.title2)).foregroundStyle(Palette.gold)
                    Text(app.catalog?.districts.first(where: { $0.id == id })?.title ?? id)
                        .font(.yardBody(.subheadline))
                }
            }
        }
    }
    @ViewBuilder private var modeSummary: some View {
        switch result.mode {
        case .campaign:
            Text("Completed floors \(result.height)/30").font(.yardBody(.headline))
            if result.success {
                Text("Best result · \(result.bestStars) stars").font(.yardBody(.subheadline))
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
    private var canRetryDaily: Bool {
        !result.success && result.daily?.day == DailyBlueprint.dayKey(for: Date())
    }

    private var actions: some View {
        let links = typeSize > .large ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(spacing: 9) {
            primaryAction
            links {
                if saved && result.mode == .campaign && result.success {
                    ConstructionButton("Replay", secondary: true) { continueRound() }
                } else if saved && result.mode == .practice {
                    ConstructionButton("Change Setup", secondary: true) {
                        navigate {
                            await app.leaveSession(resetPracticeStreak: false)
                            onNavigate(.practice)
                        }
                    }
                }
                ConstructionButton("Review", secondary: true) {
                    if saved { app.finishRivetStep(.result) }
                    review = true
                }
                if !saved {
                    ConstructionButton("Leave", secondary: true) {
                        presentYardAlert(YardAlert(title: "Leave without saving?",
                                                   message: "This result and its progress changes will be lost.",
                                                   symbol: "exclamationmark.triangle.fill", confirmTitle: "Leave",
                                                   cancelTitle: "Cancel", isDestructive: true, confirm: exit))
                    }
                } else if result.mode != .daily || canRetryDaily {
                    ConstructionButton(result.mode == .campaign ? "Map" : "Home", secondary: true) { exit() }
                }
            }
            .lineLimit(typeSize > .large ? nil : 1)
            .minimumScaleFactor(typeSize > .large ? 1 : 0.8)
        }
    }

    @ViewBuilder private var primaryAction: some View {
        if !saved {
            ConstructionButton("Try Saving Again", usesGoldArtwork: true) { session.retrySaving() }
        } else {
            switch result.mode {
            case .campaign where result.success:
                ConstructionButton(result.levelID == "L30" ? "View Skyline" : "Next Level", usesGoldArtwork: true) {
                    navigate {
                        if result.levelID == "L30" {
                            await app.leaveSession()
                            onNavigate(.finale)
                        } else if let id = result.levelID, let number = Int(id.dropFirst()) {
                            let next = String(format: "L%02d", number + 1)
                            await app.startCampaign(next, newCycle: app.archive.activeCampaignBuilds[next]?.status == .completed,
                                                    acknowledgingDistrict: result.completedDistrictID)
                        }
                    }
                }
            case .campaign:
                ConstructionButton(result.collapsed ? "Rebuild" : "Try Again", usesGoldArtwork: true) { continueRound() }
            case .endless:
                ConstructionButton(result.collapsed ? "New Run" : "Continue", usesGoldArtwork: true) { continueRound() }
            case .practice:
                ConstructionButton("New Pattern", usesGoldArtwork: true) { continueRound() }
            case .daily where canRetryDaily:
                ConstructionButton("Try Again", usesGoldArtwork: true) { continueRound() }
            case .daily:
                ConstructionButton("Home", usesGoldArtwork: true) { exit() }
            }
        }
    }

    private var accuracyTip: String {
        result.rule == .sequence
            ? "Accuracy counts the steps you matched in order. Open Review to compare each step."
            : "Accuracy measures how closely your marks matched the pattern. Open Review to compare the windows."
    }

    private func navigate(_ action: @escaping @MainActor () async -> Void) {
        guard app.session === session, !navigating, !app.isNavigating else { return }
        if saved { app.finishRivetStep(.result) }
        navigating = true
        Task {
            defer { navigating = false }
            await action()
        }
    }

    private func continueRound() {
        navigate { await session.continueRound() }
    }

    private func exit() {
        navigate {
            await app.leaveSession()
            onNavigate(result.mode == .campaign ? .map : .home)
        }
    }
}
