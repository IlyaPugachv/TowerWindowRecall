import SwiftUI

struct CampaignMapView: View {
    var app: GameAppModel
    var onNavigate: (AppRoute) -> Void
    @SceneStorage("campaignMapVisibleLevel") private var storedPosition = ""
    @State private var scrollPosition: String?
    @State private var selectedLevel: LevelDefinition?
    @State private var districtSummary: DistrictDefinition?
    @State private var locked = false
    @State private var starting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                .padding(20)
            }
            .scrollPosition(id: $scrollPosition, anchor: .top)
            .onChange(of: scrollPosition) { _, value in if let value { storedPosition = value } }
        }
        .background { SceneBackground(district: min(5, app.archive.floors / 6 + 1)) }
        .foregroundStyle(Palette.navy)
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
        .sheet(item: $selectedLevel) { level in levelDetails(level) }
        .sheet(item: $districtSummary) { district in districtReward(district) }
        .alert("Level Locked", isPresented: $locked) {
            Button("OK", role: .cancel) {}
        } message: { Text("Complete the previous level to unlock") }
    }

    private func districtSection(_ district: DistrictDefinition) -> some View {
        ConstructionPanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("DISTRICT \(district.number)").font(.caption.weight(.bold)).tracking(2)
                        Text(district.title).font(.system(.title2, design: .rounded, weight: .bold))
                        Text("\(district.levelIDs.filter { app.archive.bestStars(for: $0) > 0 }.count)/6 floors · \(district.grid.title)").font(.subheadline)
                    }
                    Spacer()
                    if district.levelIDs.allSatisfy({ app.archive.bestStars(for: $0) > 0 }) {
                        Image("wr_ui_district_token").resizable().scaledToFit().frame(width: 54, height: 54)
                            .overlay { Image(systemName: districtSymbol(district.number)).font(.system(size: 20)).foregroundStyle(Palette.navy) }
                            .accessibilityLabel("District complete")
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 16) {
                    ForEach(district.levelIDs, id: \.self) { id in
                        if let level = app.catalog?.level(id) { levelNode(level) }
                    }
                }
            }
        }.id(district.id)
    }

    private func levelNode(_ level: LevelDefinition) -> some View {
        let unlocked = app.archive.isUnlocked(level.id)
        let stars = app.archive.bestStars(for: level.id)
        let build = app.archive.activeCampaignBuilds[level.id]
        let current = level.id == app.archive.currentLevelID && app.archive.floors < 30
        return Button {
            AudioFeedback.shared.play(.uiTap)
            if unlocked { selectedLevel = level } else { locked = true }
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    Image("wr_ui_map_node").resizable().scaledToFit()
                    Circle().stroke(current ? Palette.gold : .clear, lineWidth: 4).padding(2)
                    VStack(spacing: 1) {
                        Text("\(level.number)").font(.system(size: 20, weight: .heavy, design: .rounded))
                        Image(systemName: unlocked ? level.rule.symbol : "lock.fill").font(.system(size: 13))
                    }.foregroundStyle(Palette.navy)
                }
                .frame(width: 70, height: 70).opacity(unlocked ? 1 : 0.62)
                StarsView(count: stars).dynamicTypeSize(.large)
                Text(build?.status == .active ? "In progress" : build?.status == .collapsed ? "Rebuild" : stars > 0 ? "Completed" : unlocked ? "Available" : "Locked")
                    .font(.caption2.weight(.semibold)).foregroundStyle(Palette.navy)
                    .fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(MapNodeButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Level \(level.number), \(level.title), \(level.rule.title)")
        .accessibilityValue("\(stars) stars, \(unlocked ? (build?.status == .active ? "in progress" : "available") : "locked")")
    }

    private func levelDetails(_ level: LevelDefinition) -> some View {
        let build = app.archive.activeCampaignBuilds[level.id]
        let label = build?.status == .collapsed ? "Rebuild" : build?.status == .active ? "Resume" : app.archive.bestStars(for: level.id) > 0 ? "Replay" : "Play"
        return ScrollView {
          VStack(spacing: 18) {
            Text("LEVEL \(level.number)").font(.caption.bold()).tracking(2)
            Text(level.title).font(.system(.title, design: .rounded, weight: .bold)).multilineTextAlignment(.center)
            Label(level.rule.title, systemImage: level.rule.symbol).font(.headline)
            Text("\(level.grid.title) · \(level.pattern.signalCount) \(level.rule == .sequence ? "steps" : "targets")")
            Text(level.rule.instruction).multilineTextAlignment(.center)
            if build?.status == .active { StabilityMeter(value: build?.stability ?? 3) }
            StarsView(count: app.archive.bestStars(for: level.id))
            ConstructionButton(title: label, systemImage: "play.fill") {
                guard !starting else { return }
                starting = true
                Task {
                    await app.startCampaign(level.id, newCycle: build?.status == .collapsed || build?.status == .completed)
                    starting = false
                    if app.session != nil { selectedLevel = nil }
                }
            }.disabled(starting)
            if let message = app.message { Text(message).font(.footnote) }
            Button("Close") { selectedLevel = nil }.frame(minHeight: 44)
          }.padding(24).frame(maxWidth: .infinity)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.cream).foregroundStyle(Palette.navy)
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }

    private func districtReward(_ district: DistrictDefinition) -> some View {
        VStack(spacing: 20) {
            Image("wr_ui_district_token").resizable().scaledToFit().frame(width: 100, height: 100)
                .overlay { Image(systemName: districtSymbol(district.number)).font(.system(size: 34)).foregroundStyle(Palette.navy) }
            Text("District Complete").font(.system(.title, design: .rounded, weight: .bold))
            Text(district.title).font(.title2.bold())
            Text("Six new floors. A new horizon.").multilineTextAlignment(.center)
            ConstructionButton(title: "Continue", systemImage: "arrow.right") {
                districtSummary = nil
                let nextID = String(format: "L%02d", district.number * 6 + 1)
                Task { await app.markDistrictPresented(district.id); await app.startCampaign(nextID) }
            }
            Button("Close") { districtSummary = nil; Task { await app.markDistrictPresented(district.id) } }.frame(minHeight: 44)
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.cream).foregroundStyle(Palette.navy)
            .presentationDetents([.medium, .large])
            .onDisappear { Task { await app.markDistrictPresented(district.id) } }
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
            .animation(.easeOut(duration: configuration.isPressed ? 0.09 : 0.11), value: configuration.isPressed)
    }
}
