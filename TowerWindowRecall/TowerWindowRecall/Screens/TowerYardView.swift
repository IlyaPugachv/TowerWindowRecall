import SwiftUI

struct TowerYardView: View {
    var app: GameAppModel
    var onNavigate: (AppRoute) -> Void
    var isFrontmost = true
    @Environment(\.scenePhase) private var scenePhase
    @State private var showEndlessLock = false
    @State private var confirmNewRun = false
    @State private var starting = false

    private var district: Int { min(5, app.archive.floors / 6 + 1) }
    private var activeRun: EndlessRun? {
        guard let run = app.archive.endlessRun, run.status == .active else { return nil }
        return run
    }
    private var primaryTitle: String {
        app.archive.floors < 30 ? "Continue Building" : app.archive.stars < 90 ? "Improve Stars" : "Explore Tower"
    }

    private var canShowTour: Bool {
        isFrontmost && app.session == nil && !starting && !showEndlessLock && !confirmNewRun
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
                ConstructionButton(primaryTitle, systemImage: "arrow.up.right", rivetStep: .yard) { continueCampaign() }
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .disabled(starting)
                HStack(spacing: 10) {
                    ConstructionButton(title: "Campaign", systemImage: "map.fill", secondary: true) { leaveYard(for: .map) }
                    ConstructionButton(title: "Practice", systemImage: "slider.horizontal.3", secondary: true) { leaveYard(for: .practice) }
                }.lineLimit(1).minimumScaleFactor(0.7)
                endlessPanel
            }
            .padding(.horizontal, 20).padding(.vertical, compact ? 8 : 12)
            .frame(maxWidth: 450)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .background { SceneBackground(district: district) }
        .task(id: dailyFeedVisible) {
            if dailyFeedVisible { await app.dailyFeed.observe() }
        }
        .foregroundStyle(Palette.navy)
        .rivetTour(step: canShowTour ? .yard : nil, app: app,
                   message: "Tap \(primaryTitle) to open your campaign. Each new floor starts with a window pattern.")
        .alert("Endless Tower", isPresented: $showEndlessLock) {
            Button("Continue Building") { continueCampaign() }
            Button("Not Now", role: .cancel) {}
        } message: { Text("Complete Level 6 to unlock. Your campaign tower is waiting.") }
        .confirmationDialog("Start a new run?", isPresented: $confirmNewRun, titleVisibility: .visible) {
            Button("End Current Run and Start New", role: .destructive) { startEndless(new: true) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your current run will be recorded as stopped. Your personal records are kept.") }
    }

    private var yardToolbar: some View {
        HStack {
            iconButton("Settings", symbol: "gearshape.fill") { leaveYard(for: .settings) }
            Spacer(minLength: 8)
            Text("TOWER YARD").font(.system(size: 12, weight: .black, design: .rounded)).tracking(3)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Palette.cream.opacity(0.85), in: Capsule())
            Spacer(minLength: 8)
            iconButton("History", symbol: "clock.arrow.circlepath") { leaveYard(for: .history) }
        }
    }

    private func brand(compact: Bool) -> some View {
        HStack(spacing: 8) {
            Image("wr_tower_emblem").resizable().scaledToFit()
                .frame(width: compact ? 100 : 118)
                .shadow(color: Palette.blue.opacity(0.25), radius: 8, y: 5)
                .accessibilityHidden(true)
            Text("Tower Window\nRecall")
                .font(.system(size: compact ? 27 : 32, weight: .black, design: .rounded))
                .lineSpacing(-3).minimumScaleFactor(0.8)
                .foregroundStyle(Palette.cream)
                .shadow(color: Palette.blue, radius: 0, x: 0, y: 3)
                .shadow(color: Palette.navy.opacity(0.25), radius: 5, y: 4)
                .accessibilityAddTraits(.isHeader)
        }.frame(height: compact ? 62 : 76)
    }

    private var towerScene: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                ZStack {
                    Ellipse().fill(RadialGradient(colors: [Palette.cream.opacity(0.8), Palette.gold.opacity(0.18), .clear], center: .center, startRadius: 0, endRadius: 150))
                    TowerIllustration(floors: app.archive.floors, district: district, completed: app.archive.floors == 30)
                        .frame(width: 300, height: max(150, geometry.size.height))
                        .scaleEffect(min(1, geometry.size.height / 150), anchor: .bottom)
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .bottom)
                        .accessibilityLabel("Your campaign tower has \(app.archive.floors) completed floors")
                }.frame(width: geometry.size.width, height: geometry.size.height)
            }
            Text(app.catalog?.districts.first(where: { $0.number == district })?.title ?? "Canal Yard")
                .font(.system(size: 13, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 16).padding(.vertical, 6)
                .background(Palette.cream, in: Capsule())
                .overlay(Capsule().strokeBorder(Palette.gold, lineWidth: 2))
        }
    }

    @ViewBuilder private var dailyBlueprintRow: some View {
        if let blueprint = app.dailyFeed.current {
            let completed = app.isDailyCompleted(blueprint)
            if completed {
                dailyRow(subtitle: blueprint.title, action: "Completed", symbol: "checkmark")
            } else {
                Button {
                    guard !starting else { return }
                    app.finishRivetStep(.yard)
                    starting = true
                    Task { await app.startDaily(blueprint); starting = false }
                } label: {
                    dailyRow(subtitle: blueprint.title, action: "Play", symbol: "play.fill")
                }
                .buttonStyle(.plain)
                .disabled(starting)
            }
        } else if app.dailyFeed.state == .waiting {
            dailyRow(subtitle: "Waiting for the next update", action: nil, symbol: nil)
        } else if app.dailyFeed.state == .unavailable {
            Button {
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
                .font(.title3.bold())
                .foregroundStyle(Palette.gold)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Daily Blueprint").font(.subheadline.bold())
                Text(subtitle).font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let action, let symbol {
                Label(action, systemImage: symbol)
                    .font(.subheadline.bold())
                    .foregroundStyle(Palette.gold)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(minHeight: 44)
        .foregroundStyle(Palette.cream)
        .background(Palette.navy, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var endlessPanel: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image("wr_ui_record_emblem").resizable().scaledToFit().frame(width: 42, height: 42).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Endless Tower").font(.headline.weight(.heavy))
                    Text(endlessSubtitle).font(.caption.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                ConstructionButton(title: activeRun != nil ? "Resume Run" : "Endless Tower", systemImage: app.archive.endlessUnlocked ? "arrow.up" : "lock.fill", secondary: true) {
                    guard app.archive.endlessUnlocked else { showEndlessLock = true; return }
                    startEndless(new: false)
                }.lineLimit(1).minimumScaleFactor(0.7).disabled(starting)
                if activeRun != nil {
                    Button("Start New Run") { confirmNewRun = true }
                        .font(.subheadline.bold()).multilineTextAlignment(.center)
                        .lineLimit(2).minimumScaleFactor(0.7)
                        .frame(width: 96, height: 52)
                        .background(Palette.gold.opacity(0.3), in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .padding(12)
        .background(Palette.cream, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Palette.gold, lineWidth: 2))
        .shadow(color: Palette.navy.opacity(0.12), radius: 0, y: 4)
    }

    private var endlessSubtitle: String {
        if let run = activeRun { return "Height \(run.height) · Stability \(run.stability)/3" }
        return app.archive.endlessUnlocked ? "How high can you remember?" : "Complete Level 6 to unlock"
    }

    private func iconButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button { AudioFeedback.shared.play(.uiTap); action() } label: {
            Image(systemName: symbol).font(.system(size: 21, weight: .semibold)).frame(width: 48, height: 48)
                .background(Palette.cream, in: RoundedRectangle(cornerRadius: 16))
        }.accessibilityLabel(title)
    }

    private func yardCounter(_ title: String, value: String, symbol: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 21, weight: .semibold)).foregroundStyle(Palette.navy).accessibilityHidden(true)
            Text("\(title) \(value)").font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity).padding(.vertical, 11)
            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.gold.opacity(0.8), lineWidth: 2))
            .accessibilityElement(children: .combine)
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
        starting = true
        Task { await app.startCampaign(levelID, newCycle: app.archive.floors == 30); starting = false }
    }

    private func startEndless(new: Bool) {
        guard !starting else { return }
        app.finishRivetStep(.yard)
        starting = true
        Task { await app.startEndless(newRun: new); starting = false }
    }
}

struct ScreenHeading: View {
    var title: String
    var subtitle: String? = nil
    var onBack: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(.title2, design: .rounded, weight: .bold)).accessibilityAddTraits(.isHeader)
                if let subtitle { Text(subtitle).font(.caption) }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Palette.navy)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Palette.cream, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16).padding(.vertical, 8)
    }
}
