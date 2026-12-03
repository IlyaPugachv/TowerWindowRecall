import SwiftUI

struct TowerYardView: View {
    var app: GameAppModel
    var onNavigate: (AppRoute) -> Void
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

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    iconButton("Settings", symbol: "gearshape.fill") { onNavigate(.settings) }
                    Spacer()
                    Text("TOWER YARD").font(.caption.weight(.black)).tracking(3)
                    Spacer()
                    iconButton("History", symbol: "clock.arrow.circlepath") { onNavigate(.history) }
                }
                VStack(spacing: -8) {
                    Image("wr_tower_emblem").resizable().scaledToFit().frame(width: 210, height: 98)
                        .accessibilityHidden(true)
                    Text("Tower Window\nRecall").font(.system(.largeTitle, design: .rounded, weight: .heavy))
                        .multilineTextAlignment(.center).lineSpacing(-3)
                }
                HStack(spacing: 12) {
                    yardCounter("Floors", value: "\(app.archive.floors)/30", symbol: "building.2.fill")
                    yardCounter("Stars", value: "\(app.archive.stars)/90", symbol: "star.fill")
                }
                TowerIllustration(floors: app.archive.floors, district: district, completed: app.archive.floors == 30)
                    .frame(height: 240)
                    .accessibilityLabel("Your campaign tower has \(app.archive.floors) completed floors")
                Text(app.catalog?.districts.first(where: { $0.number == district })?.title ?? "Canal Yard")
                    .font(.subheadline.weight(.semibold)).padding(.horizontal, 16).padding(.vertical, 7)
                    .background(Palette.cream, in: Capsule())
                ConstructionButton(title: primaryTitle, systemImage: "arrow.up.right") { continueCampaign() }
                    .disabled(starting)
                HStack(spacing: 12) {
                    ConstructionButton(title: "Campaign", systemImage: "map.fill", secondary: true) { onNavigate(.map) }
                    ConstructionButton(title: "Practice", systemImage: "slider.horizontal.3", secondary: true) { onNavigate(.practice) }
                }
                ConstructionPanel {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            Image("wr_ui_record_emblem").resizable().scaledToFit().frame(width: 54, height: 54).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Endless Tower").font(.title3.bold())
                                if let run = activeRun {
                                    Text("Height \(run.height) · Stability \(run.stability)/3").font(.subheadline.monospacedDigit())
                                } else {
                                    Text(app.archive.endlessUnlocked ? "How high can you remember?" : "Complete Level 6 to unlock")
                                        .font(.subheadline)
                                }
                            }
                        }
                        ConstructionButton(title: activeRun != nil ? "Resume Run" : "Endless Tower", systemImage: app.archive.endlessUnlocked ? "arrow.up" : "lock.fill", secondary: true) {
                            guard app.archive.endlessUnlocked else { showEndlessLock = true; return }
                            startEndless(new: false)
                        }.disabled(starting)
                        if activeRun != nil {
                            Button("Start New Run") { confirmNewRun = true }.frame(minHeight: 44)
                        }
                    }
                }
                if let message = app.message { Text(message).font(.footnote).foregroundStyle(Palette.navy) }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: 450).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background { SceneBackground(district: district) }
        .foregroundStyle(Palette.navy)
        .alert("Endless Tower", isPresented: $showEndlessLock) {
            Button("Continue Building") { continueCampaign() }
            Button("Not Now", role: .cancel) {}
        } message: { Text("Complete Level 6 to unlock. Your campaign tower is waiting.") }
        .confirmationDialog("Start a new run?", isPresented: $confirmNewRun, titleVisibility: .visible) {
            Button("End Current Run and Start New", role: .destructive) { startEndless(new: true) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your current run will be recorded as stopped. Your personal records are kept.") }
    }

    private func iconButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button { AudioFeedback.shared.play(.uiTap); action() } label: {
            Image(systemName: symbol).font(.title3.weight(.semibold)).frame(width: 48, height: 48)
                .background(Palette.cream, in: RoundedRectangle(cornerRadius: 16))
        }.accessibilityLabel(title)
    }

    private func yardCounter(_ title: String, value: String, symbol: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).foregroundStyle(Palette.navy)
            Text("\(title) \(value)").font(.headline.monospacedDigit())
        }.frame(maxWidth: .infinity).padding(.vertical, 11)
            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 14))
            .accessibilityElement(children: .combine)
    }

    private func continueCampaign() {
        guard !starting else { return }
        if app.archive.stars == 90 { onNavigate(.map); return }
        let levelID = app.archive.floors == 30 ? app.archive.improvementLevelID ?? "L30" : app.archive.currentLevelID
        starting = true
        Task { await app.startCampaign(levelID, newCycle: app.archive.floors == 30); starting = false }
    }

    private func startEndless(new: Bool) {
        guard !starting else { return }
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
        .foregroundStyle(Palette.navy).padding(.horizontal, 20).padding(.vertical, 8)
    }
}
