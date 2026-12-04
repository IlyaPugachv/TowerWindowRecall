import SwiftUI

struct TowerYardView: View {
    var app: GameAppModel
    var onNavigate: (AppRoute) -> Void
    var isFrontmost = true
    @Environment(\.presentYardAlert) private var presentYardAlert
    @Environment(\.isYardAlertPresented) private var isYardAlertPresented
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var counterHeight: CGFloat = 34
    @State private var starting = false

    private var district: Int { min(5, app.archive.floors / 6 + 1) }
    private var activeRun: EndlessRun? {
        guard let run = app.archive.endlessRun, run.status == .active else { return nil }
        return run
    }
    private var primaryTitle: String {
        if app.resumableDraft != nil { return "Resume Round" }
        return app.archive.floors < 30 ? "Continue Building" : app.archive.stars < 90 ? "Improve Stars" : "Explore Tower"
    }

    private var canShowTour: Bool {
        isFrontmost && app.session == nil && !starting
    }

    private var dailyFeedVisible: Bool {
        isFrontmost && app.session == nil && scenePhase == .active
    }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 740
            VStack(spacing: compact ? 8 : 12) {
                yardToolbar
                brand(compact: compact)
                HStack(spacing: 10) {
                    yardCounter("Floors", value: "\(app.archive.floors)/30", symbol: "building.2.fill")
                    yardCounter("Stars", value: "\(app.archive.stars)/90", symbol: "star.fill")
                }
                towerScene
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .layoutPriority(-1)
                dailyBlueprintRow
                ConstructionButton(primaryTitle, systemImage: app.resumableDraft == nil ? "arrow.up.right" : "play.fill", rivetStep: .yard) {
                    if app.resumableDraft != nil {
                        app.finishRivetStep(.yard)
                        app.resumeSavedRound()
                    } else {
                        continueCampaign()
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.75)
                .disabled(starting)
                HStack(spacing: 10) {
                    ConstructionButton("Campaign", imageAsset: "wr_nav_campaign", secondary: true) { leaveYard(for: .map) }
                    ConstructionButton("Practice", imageAsset: "wr_nav_practice", secondary: true) { leaveYard(for: .practice) }
                }.lineLimit(1).minimumScaleFactor(0.7)
                endlessPanel
            }
            .padding(.horizontal, 20).padding(.vertical, compact ? 8 : 12)
            .frame(maxWidth: 450)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .background {
            SceneBackground(district: district, paused: !dailyFeedVisible || isYardAlertPresented, showsYardMotion: true)
        }
        .task(id: dailyFeedVisible) {
            if dailyFeedVisible { await app.dailyFeed.observe() }
        }
        .foregroundStyle(Palette.cream)
        .rivetTour(step: canShowTour ? .yard : nil, app: app,
                   message: app.resumableDraft != nil ? "Tap Resume Round to pick up where you left off." : "Tap \(primaryTitle) to open your campaign. Each new floor starts with a window pattern.")
    }

    private var yardToolbar: some View {
        HStack {
            iconButton("Settings", asset: "wr_nav_settings") { leaveYard(for: .settings) }
            Spacer()
            iconButton("History", asset: "wr_nav_history") { leaveYard(for: .history) }
        }
    }

    private func brand(compact: Bool) -> some View {
        Image("wr_loading_wordmark").resizable().scaledToFit()
            .frame(height: compact ? 76 : 92)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Tower Window Recall")
            .accessibilityAddTraits(.isHeader)
    }

    private var towerScene: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                ZStack {
                    TowerIllustration(floors: app.archive.floors,
                                      completed: app.archive.floors == 30, swayingCrane: dailyFeedVisible)
                        .frame(width: 300, height: max(150, geometry.size.height))
                        .scaleEffect(min(1, geometry.size.height / 150), anchor: .bottom)
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .bottom)
                        .accessibilityLabel("Your campaign tower has \(app.archive.floors) completed floors")
                }.frame(width: geometry.size.width, height: geometry.size.height)
            }
            Text(app.catalog?.districts.first(where: { $0.number == district })?.title ?? "Canal Yard")
                .font(.yardBody(.footnote).weight(.semibold))
                .foregroundStyle(Palette.cream)
                .lineLimit(1)
                .padding(.vertical, 5).padding(.horizontal, 14)
                .arcadePanel(radius: 10)
                .padding(.bottom, 2)
        }
    }

    @ViewBuilder private var dailyBlueprintRow: some View {
        if let blueprint = app.dailyFeed.current {
            let completed = app.isDailyCompleted(blueprint)
            if completed {
                dailyRow(subtitle: blueprint.title, action: "Completed", symbol: "checkmark")
            } else {
                let draft = app.resumableDraft
                let resume = draft?.daily?.day == blueprint.day && draft?.daily?.sourceID == blueprint.sourceID
                Button {
                    guard !starting else { return }
                    AudioFeedback.shared.buttonTap()
                    app.finishRivetStep(.yard)
                    if resume {
                        app.resumeSavedRound()
                    } else {
                        presentYardAlert.confirmReplacingRound(draft) {
                            starting = true
                            Task { await app.startDaily(blueprint); starting = false }
                        }
                    }
                } label: {
                    dailyRow(subtitle: blueprint.title, action: resume ? "Resume" : "Play", symbol: "play.fill")
                }
                .buttonStyle(.plain)
                .disabled(starting)
            }
        } else if app.dailyFeed.state == .waiting {
            dailyRow(subtitle: "Waiting for the next update", action: nil, symbol: nil)
        } else if app.dailyFeed.state == .unavailable {
            Button {
                AudioFeedback.shared.buttonTap()
                Task { await app.dailyFeed.refresh() }
            } label: {
                dailyRow(subtitle: "Today's plan is unavailable", action: "Retry", symbol: "arrow.clockwise")
            }
            .buttonStyle(.plain)
        } else {
            dailyRow(subtitle: "Checking today's plan…", action: nil, symbol: nil)
        }
    }

    private func dailyRow(subtitle: String, action: String?, symbol: String?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "calendar")
                .font(.title3.weight(.medium))
                .foregroundStyle(Palette.sky)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Daily Blueprint").font(.yardDisplay(.headline))
                Text(subtitle).font(.yardBody(.caption))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let action, let symbol {
                Label(action, systemImage: symbol)
                    .font(.yardBody(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.sky)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(minHeight: 44)
        .foregroundStyle(Palette.cream)
        .arcadePanel(radius: 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var endlessPanel: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image("wr_ui_record_emblem").resizable().scaledToFit().frame(width: 42, height: 42).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Endless Tower").font(.yardDisplay(.headline))
                    Text(endlessSubtitle).font(.yardBody(.caption).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                ConstructionButton(title: activeRun != nil ? "Resume Run" : "Endless Tower", systemImage: app.archive.endlessUnlocked ? "arrow.up" : "lock.fill", secondary: true) {
                    guard app.archive.endlessUnlocked else {
                        showEndlessLock()
                        return
                    }
                    startEndless(new: false)
                }
                if activeRun != nil {
                    ConstructionButton("Start New Run", systemImage: "arrow.clockwise") { confirmNewRun() }
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .disabled(starting)
        }
        .padding(12)
        .arcadePanel()
    }

    private func showEndlessLock() {
        presentYardAlert(YardAlert(title: "Endless Tower",
                                   message: "Complete Level 6 to unlock. Your campaign tower is waiting.",
                                   symbol: "lock.fill", confirmTitle: "Continue Building",
                                   cancelTitle: "Not Now", confirm: continueCampaign))
    }

    private func confirmNewRun() {
        let message = app.resumableDraft == nil
            ? "Your current run will be recorded as stopped. Your personal records are kept."
            : "Your unfinished round will be discarded and your current run recorded as stopped. Your personal records are kept."
        presentYardAlert(YardAlert(title: "Start a new run?",
                                   message: message,
                                   symbol: "arrow.clockwise", confirmTitle: "End Current Run and Start New",
                                   cancelTitle: "Cancel", isDestructive: true) {
            startEndless(new: true)
        })
    }

    private var endlessSubtitle: String {
        if let run = activeRun { return "Height \(run.height) · Stability \(run.stability)/3" }
        return app.archive.endlessUnlocked ? "How high can you remember?" : "Complete Level 6 to unlock"
    }

    private func iconButton(_ title: String, asset: String, action: @escaping () -> Void) -> some View {
        Button { AudioFeedback.shared.buttonTap(); action() } label: {
            Image(decorative: asset)
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)
                .frame(width: 48, height: 48)
                .arcadePanel(radius: 13)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func yardCounter(_ title: String, value: String, symbol: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.subheadline).foregroundStyle(Palette.sky).accessibilityHidden(true)
            Text("\(title) \(value)")
                .font(.yardBody(.subheadline).weight(.semibold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(reduceMotion ? .identity : .numericText())
                .animation(reduceMotion || scenePhase != .active ? nil : .easeOut(duration: 0.25), value: value)
        }
        .frame(minWidth: 0, maxWidth: .infinity)
        .frame(height: counterHeight)
        .arcadePanel(radius: 11)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title) \(value)"))
        .accessibilityIdentifier("yard.counter." + title.lowercased())
    }

    private func leaveYard(for destination: AppRoute) {
        app.finishRivetStep(.yard)
        onNavigate(destination)
    }

    private func continueCampaign() {
        guard !starting else { return }
        app.finishRivetStep(.yard)
        if app.archive.stars == 90 { onNavigate(.map); return }
        let levelID = app.archive.floors == 30 ? app.archive.improvementLevelID ?? "L30" : app.archive.currentLevelID
        if let draft = app.resumableDraft, draft.mode == .campaign, draft.levelID == levelID {
            app.resumeSavedRound()
        } else {
            presentYardAlert.confirmReplacingRound(app.resumableDraft) {
                starting = true
                Task { await app.startCampaign(levelID, newCycle: app.archive.floors == 30); starting = false }
            }
        }
    }

    private func startEndless(new: Bool) {
        guard !starting else { return }
        app.finishRivetStep(.yard)
        if !new, app.resumableDraft?.mode == .endless {
            app.resumeSavedRound()
        } else {
            // Start New Run already confirms discarding the current run and round.
            presentYardAlert.confirmReplacingRound(new ? nil : app.resumableDraft) {
                starting = true
                Task { await app.startEndless(newRun: new); starting = false }
            }
        }
    }
}

struct ScreenHeading: View {
    var title: String
    var subtitle: String? = nil
    var onBack: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.yardDisplay(.largeTitle)).accessibilityAddTraits(.isHeader)
                if let subtitle { Text(subtitle).font(.yardBody(.caption)) }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Palette.cream)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .arcadePanel()
        .padding(.horizontal, 20).padding(.top, 5).padding(.bottom, 8)
    }
}
