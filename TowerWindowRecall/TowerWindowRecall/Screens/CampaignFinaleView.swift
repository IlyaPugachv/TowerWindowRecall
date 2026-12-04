import SwiftUI

struct CampaignFinaleView: View {
    var app: GameAppModel
    var onNavigate: (AppRoute) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.presentYardAlert) private var presentYardAlert
    @State private var roofPlaced = false
    @State private var beaconLit = false
    @State private var finaleTask: Task<Void, Never>?
    @State private var starting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ConstructionPanel {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Image(decorative: "wr_ui_district_token")
                                .resizable().scaledToFit().frame(width: 46, height: 46)
                            Text("Tower Complete").font(.yardDisplay(.largeTitle))
                                .accessibilityAddTraits(.isHeader)
                        }
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 16) { totals }
                            VStack(alignment: .leading, spacing: 4) { totals }
                        }
                    }
                }
                ZStack(alignment: .top) {
                    TowerIllustration(floors: app.archive.floors, completed: roofPlaced)
                        .frame(height: 306)
                    if beaconLit {
                        Image(systemName: "sparkle").font(.system(size: 38)).foregroundStyle(Palette.gold)
                            .shadow(color: Palette.gold.opacity(0.7), radius: 16).offset(y: 8)
                            .transition(.opacity).accessibilityHidden(true)
                    }
                }
                ConstructionPanel {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(app.catalog?.districts ?? []) { district in
                            HStack {
                                Image("wr_ui_district_token").resizable().scaledToFit().frame(width: 32, height: 32).accessibilityHidden(true)
                                Text(district.title)
                                Spacer()
                                Text("\(district.levelIDs.reduce(0) { $0 + app.archive.bestStars(for: $1) })/18").monospacedDigit()
                            }.font(.yardBody(.subheadline))
                            if district.id != app.catalog?.districts.last?.id { Divider() }
                        }
                    }
                }
                ConstructionButton(title: app.archive.stars == 90 ? "Explore Tower" : "Improve Stars", systemImage: "star.fill") {
                    guard !starting else { return }
                    if app.archive.stars == 90 { onNavigate(.map) }
                    else if let id = app.archive.improvementLevelID {
                        if let draft = app.resumableDraft, draft.mode == .campaign, draft.levelID == id {
                            app.resumeSavedRound()
                        } else {
                            presentYardAlert.confirmReplacingRound(app.resumableDraft) {
                                guard !starting else { return }
                                starting = true
                                Task { await app.startCampaign(id, newCycle: true); starting = false }
                            }
                        }
                    }
                }.disabled(starting)
                ConstructionButton(title: "Endless Tower", systemImage: "arrow.up", secondary: true) {
                    guard !starting else { return }
                    if app.resumableDraft?.mode == .endless {
                        app.resumeSavedRound()
                    } else {
                        presentYardAlert.confirmReplacingRound(app.resumableDraft) {
                            guard !starting else { return }
                            starting = true
                            Task { await app.startEndless(); starting = false }
                        }
                    }
                }.disabled(starting)
                ConstructionButton(title: "Home", systemImage: "house.fill", secondary: true) { onNavigate(.home) }
            }.font(.yardBody(.body)).padding(24).frame(maxWidth: 450).frame(maxWidth: .infinity)
        }
        .background { SceneBackground(district: 5, paused: app.session != nil) }
        .foregroundStyle(Palette.cream)
        .onAppear { beginFinale() }
        .onDisappear { finaleTask?.cancel(); AudioFeedback.shared.stopEffects() }
        .onChange(of: app.session == nil) { _, isVisible in
            if !isVisible { finaleTask?.cancel() }
            else if !beaconLit { beginFinale() }
        }
        .onChange(of: scenePhase) { _, value in
            if value != .active { finaleTask?.cancel() }
            else if !beaconLit { beginFinale() }
        }
    }

    @ViewBuilder private var totals: some View {
        Text("Floors \(app.archive.floors)/30").font(.yardDisplay(.title2)).monospacedDigit()
        Label("Stars \(app.archive.stars)/90", systemImage: "star.fill")
            .font(.yardDisplay(.title2)).monospacedDigit().foregroundStyle(Palette.sky)
    }

    private func beginFinale() {
        finaleTask?.cancel()
        guard app.session == nil, scenePhase == .active else { return }
        if app.archive.finalePresented { roofPlaced = true; beaconLit = true; return }
        finaleTask = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(reduceMotion ? 80 : 430)) } catch { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.28)) { roofPlaced = true }
            do { try await Task.sleep(for: .milliseconds(reduceMotion ? 80 : 320)) } catch { return }
            guard scenePhase == .active, app.session == nil, !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { beaconLit = true }
            AudioFeedback.shared.play(.districtComplete)
            AudioFeedback.shared.impact(success: true)
            await app.markFinalePresented()
        }
    }
}
