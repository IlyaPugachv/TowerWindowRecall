import SwiftUI

struct CampaignMapView: View {
    var app: GameAppModel
    var onNavigate: (AppRoute) -> Void
    @SceneStorage("campaignMapVisibleLevel") private var storedPosition = ""
    @State private var scrollPosition: String?
    @State private var selectedLevel: LevelDefinition?
    @State private var districtSummary: DistrictDefinition?
    @State private var sheetAlert: YardAlert?
    @State private var starting = false
    @Environment(\.presentYardAlert) private var presentYardAlert
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeading(title: "Campaign", subtitle: "Floors \(app.archive.floors)/30 · Stars \(app.archive.stars)/90") { onNavigate(.home) }
            ScrollView {
                LazyVStack(spacing: 22) {
                    if let catalog = app.catalog {
                        ForEach(catalog.districts) { district in
                            districtSection(district)
                        }
                    }
                    if app.archive.floors == 30 {
                        ConstructionButton(title: "View Skyline", systemImage: "sparkles") { onNavigate(.finale) }
                    }
                    Image("wr_foundation_platform").resizable().scaledToFit().frame(height: 110).accessibilityHidden(true)
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20).padding(.vertical, 12)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .scrollPosition(id: $scrollPosition, anchor: .top)
            .onChange(of: scrollPosition) { _, value in if let value { storedPosition = value } }
        }
        .background { SceneBackground(district: min(5, app.archive.floors / 6 + 1),
                                      paused: selectedLevel != nil || districtSummary != nil || app.session != nil) }
        .font(.yardBody(.body))
        .foregroundStyle(Palette.cream)
        .onAppear {
            if scrollPosition == nil {
                let current = app.catalog?.level(app.archive.currentLevelID)?.districtID ?? "D01"
                scrollPosition = storedPosition.isEmpty ? current : storedPosition
            }
            presentUnseenDistrict()
        }
        .onChange(of: app.session == nil) { _, isMenu in
            if isMenu { presentUnseenDistrict() }
        }
        .sheet(item: $selectedLevel, onDismiss: { sheetAlert = nil }) { level in
            levelDetails(level)
                .yardAlertHost($sheetAlert)
                .interactiveDismissDisabled(sheetAlert != nil || starting)
        }
        .sheet(item: $districtSummary, onDismiss: { sheetAlert = nil }) { district in
            districtReward(district)
                .yardAlertHost($sheetAlert)
                .interactiveDismissDisabled(sheetAlert != nil || starting)
        }
    }

    private func districtSection(_ district: DistrictDefinition) -> some View {
        let completed = district.levelIDs.filter { app.archive.bestStars(for: $0) > 0 }.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("DISTRICT \(district.number)")
                        .font(.yardBody(.caption)).fontWeight(.semibold).tracking(1)
                    Text(district.title)
                        .font(.yardDisplay(.title2)).accessibilityAddTraits(.isHeader)
                    Text("\(completed)/6 floors · \(district.grid.title)").font(.yardBody(.subheadline))
                }
                Spacer(minLength: 0)
                if completed == district.levelIDs.count {
                    Image("wr_ui_district_token").resizable().scaledToFit().frame(width: 48, height: 48)
                        .overlay { Image(systemName: districtSymbol(district.number)).font(.title3).foregroundStyle(Palette.navy) }
                        .accessibilityLabel("District complete")
                } else if !typeSize.isAccessibilitySize {
                    Image(decorative: district.backgroundID)
                        .resizable().scaledToFill()
                        .frame(width: 88, height: 62, alignment: .bottom)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 8) {
                ForEach(district.levelIDs, id: \.self) { id in
                    if let level = app.catalog?.level(id) { levelNode(level) }
                }
            }
        }
        .padding(14)
        .arcadePanel()
        .id(district.id)
    }

    private func levelNode(_ level: LevelDefinition) -> some View {
        let unlocked = app.archive.isUnlocked(level.id)
        let stars = app.archive.bestStars(for: level.id)
        let build = app.archive.activeCampaignBuilds[level.id]
        let current = level.id == app.archive.currentLevelID && app.archive.floors < 30
        let status = build?.status == .active ? "In progress" : build?.status == .collapsed ? "Rebuild" : stars > 0 ? "Completed" : unlocked ? "Available" : "Locked"
        return Button {
            AudioFeedback.shared.buttonTap()
            if unlocked {
                selectedLevel = level
            } else {
                presentYardAlert(YardAlert(title: "Level Locked",
                                           message: "Complete the previous level to unlock",
                                           symbol: "lock.fill", confirmTitle: "OK"))
            }
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    Image(decorative: "wr_ui_map_node").resizable().scaledToFit()
                    VStack(spacing: 0) {
                        Text("\(level.number)").font(.yardDisplay(.title3)).monospacedDigit()
                            .foregroundStyle(Palette.navy)
                        Image(systemName: unlocked ? level.rule.symbol : "lock.fill")
                            .font(.yardBody(.caption)).foregroundStyle(unlocked ? Palette.inkBlue : Palette.navy)
                    }
                    .padding(5)
                }
                .frame(minHeight: 62)
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: typeSize.isAccessibilitySize ? 150 : 78)
                .saturation(unlocked ? 1 : 0.26)
                HStack(spacing: 3) {
                    ForEach(0..<3) { index in
                        if index < stars {
                            Image(decorative: "wr_ui_star").resizable().scaledToFit().frame(width: 16, height: 16)
                        } else {
                            Image(systemName: "star").font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.cream.opacity(0.72)).frame(width: 16, height: 16)
                        }
                    }
                }
                Text(status)
                    .font(.yardBody(.caption)).fontWeight(current ? .bold : .regular)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 3).padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .background {
                if current {
                    RoundedRectangle(cornerRadius: 12).fill(Palette.gold.opacity(0.14))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.gold, lineWidth: 2) }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MapNodeButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Level \(level.number), \(level.title), \(level.rule.title)")
        .accessibilityValue("\(stars) stars, \(status)")
    }

    private func levelDetails(_ level: LevelDefinition) -> some View {
        let build = app.archive.activeCampaignBuilds[level.id]
        let draft = app.resumableDraft
        let hasSavedRound = draft?.mode == .campaign && draft?.levelID == level.id
        let label = hasSavedRound ? "Resume" : build?.status == .collapsed ? "Rebuild" : build?.status == .active ? "Resume" : app.archive.bestStars(for: level.id) > 0 ? "Replay" : "Play"
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("LEVEL \(level.number)").font(.yardBody(.caption)).fontWeight(.bold).tracking(1)
                Text(level.title).font(.yardDisplay(.largeTitle)).accessibilityAddTraits(.isHeader)
                Label(level.rule.title, systemImage: level.rule.symbol).font(.yardBody(.headline))
                Text("\(level.grid.title) · \(level.pattern.signalCount) \(level.rule == .sequence ? "steps" : "targets")")
                Text(level.rule.instruction)
                if build?.status == .active { StabilityMeter(value: build?.stability ?? 3) }
                StarsView(count: app.archive.bestStars(for: level.id))
                ConstructionButton(title: label, systemImage: "play.fill") {
                    startLevel(level.id, newCycle: build?.status == .collapsed || build?.status == .completed)
                }.disabled(starting)
                if let message = app.message { Text(message).font(.yardBody(.footnote)) }
                Button("Close") { AudioFeedback.shared.buttonTap(); selectedLevel = nil }.frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(18).frame(maxWidth: 560, alignment: .leading)
            .arcadePanel()
            .padding(14).frame(maxWidth: .infinity)
        }
        .font(.yardBody(.body))
        .foregroundStyle(Palette.cream)
        .presentationBackground(Palette.night)
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }

    private func districtReward(_ district: DistrictDefinition) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image("wr_ui_district_token").resizable().scaledToFit().frame(width: 82, height: 82)
                    .overlay { Image(systemName: districtSymbol(district.number)).font(.title).foregroundStyle(Palette.navy) }
                    .accessibilityHidden(true)
                Text("District Complete").font(.yardDisplay(.largeTitle)).accessibilityAddTraits(.isHeader)
                Text(district.title).font(.yardDisplay(.title2))
                Text("Six new floors. A new horizon.")
                ConstructionButton(title: "Continue", systemImage: "arrow.right") {
                    let nextID = String(format: "L%02d", district.number * 6 + 1)
                    startLevel(nextID)
                }.disabled(starting)
                if let message = app.message { Text(message).font(.yardBody(.footnote)) }
                Button("Close") {
                    AudioFeedback.shared.buttonTap()
                    districtSummary = nil
                    Task { await app.markDistrictPresented(district.id) }
                }.frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(18).frame(maxWidth: 560, alignment: .leading)
            .arcadePanel()
            .padding(14).frame(maxWidth: .infinity)
        }
        .font(.yardBody(.body)).foregroundStyle(Palette.cream)
        .presentationBackground(Palette.night)
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        .onDisappear { Task { await app.markDistrictPresented(district.id) } }
    }

    private func startLevel(_ levelID: String, newCycle: Bool = false) {
        guard !starting else { return }
        if let draft = app.resumableDraft, draft.mode == .campaign, draft.levelID == levelID {
            app.resumeSavedRound()
            if app.session != nil {
                selectedLevel = nil
                districtSummary = nil
            }
            return
        }
        PresentYardAlertAction(alert: $sheetAlert).confirmReplacingRound(app.resumableDraft) {
            guard !starting else { return }
            starting = true
            Task {
                await app.startCampaign(levelID, newCycle: newCycle)
                starting = false
                if app.session != nil {
                    selectedLevel = nil
                    districtSummary = nil
                }
            }
        }
    }

    private func presentUnseenDistrict() {
        guard app.session == nil, let catalog = app.catalog else { return }
        districtSummary = catalog.districts.first {
            $0.number < 5 && !app.archive.districtPresentations.contains($0.id) && $0.levelIDs.allSatisfy { app.archive.bestStars(for: $0) > 0 }
        }
    }

    private func districtSymbol(_ number: Int) -> String {
        ["water.waves", "building.2.fill", "sun.max.fill", "sailboat.fill", "crown.fill"][max(0, min(4, number - 1))]
    }
}

private struct MapNodeButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.07 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: configuration.isPressed ? 0.09 : 0.15), value: configuration.isPressed)
    }
}
