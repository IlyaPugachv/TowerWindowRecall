import SwiftUI

struct HistoryView: View {
    var app: GameAppModel
    var onNavigate: (AppRoute) -> Void
    @SceneStorage("historyTab") private var tab = "attempts"
    @SceneStorage("historyMode") private var source = "all"
    @SceneStorage("historyGeometry") private var geometry = "all"
    @SceneStorage("historyStudy") private var study = "all"
    @SceneStorage("historyTiming") private var timing = "all"
    @State private var rule: MemoryRule = .recall
    @State private var loaded = false
    @State private var selectedAttempt: AttemptResult?
    @State private var scrollID: UUID?
    @State private var filtersOpen = false
    @State private var expandedFilter: String?
    @AccessibilityFocusState private var focusedFilter: String?
    @Namespace private var tabIndicator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var attempts: [AttemptResult] {
        app.archive.attempts.filter { attempt in
            attempt.rule == rule
            && (source == "all" || attempt.mode.rawValue == source)
            && (geometry == "all" || attempt.pattern.grid.id == geometry)
            && (study == "all" || attempt.pattern.guided == (study == "guided"))
            && (timing == "all" || timingKey(attempt.pattern) == timing)
        }.sorted { lhs, rhs in lhs.date == rhs.date ? lhs.roundID.uuidString > rhs.roundID.uuidString : lhs.date > rhs.date }
    }
    private var availableTimings: [String] {
        Array(Set(app.archive.attempts.filter { $0.rule == rule }.map { timingKey($0.pattern) })).sorted()
    }
    private var filterCount: Int {
        [source, geometry, study, timing].filter { $0 != "all" }.count
    }

    private var activeFilterSummary: String {
        [GameMode(rawValue: source)?.title,
         FacadeSize.all.first { $0.id == geometry }?.title,
         study == "all" ? nil : study.capitalized,
         timing == "all" ? nil : timing]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private var motion: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.26)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeading(title: "History") { onNavigate(.home) }
            historyTabs
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if tab == "attempts" {
                        modeToolbar
                        if filtersOpen {
                            filters.transition(.opacity)
                        }
                        let entries = attempts
                        if entries.isEmpty {
                            attemptEmptyState
                        } else {
                            statistics(for: entries)
                            ForEach(entries) { attempt in attemptRow(attempt).id(attempt.id) }
                        }
                    } else {
                        if !app.archive.runSummaries.isEmpty || app.archive.endlessRun?.status == .active
                            || app.archive.endlessRecords.bestHeight > 0 || app.archive.endlessRecords.bestStreak > 0 {
                            runStatistics
                        }
                        if app.archive.runSummaries.isEmpty {
                            ConstructionPanel {
                                HStack(spacing: 16) {
                                    Image(decorative: "wr_ui_record_emblem").resizable().scaledToFit().frame(width: 60, height: 60)
                                    Text("No finished runs yet").font(.yardDisplay(.title2))
                                }
                            }
                        }
                        ForEach(app.archive.runSummaries.sorted(by: { $0.endedAt > $1.endedAt })) { summary in
                            runRow(summary)
                        }
                    }
                }
                .scrollTargetLayout()
                .frame(maxWidth: 620)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            .scrollPosition(id: $scrollID)
        }
        .background { SceneBackground(district: 1, paused: selectedAttempt != nil || app.session != nil) }
        .foregroundStyle(Palette.cream)
        .font(.yardBody(.body))
        .onAppear {
            guard !loaded else { return }
            rule = app.archive.lastHistoryRule
            loaded = true
        }
        .sheet(item: $selectedAttempt) { attempt in ArchivedAttemptView(result: attempt) }
    }

    private var historyTabs: some View {
        HStack(spacing: 4) {
            ForEach(["attempts", "runs"], id: \.self) { value in
                Button {
                    tabSelection.wrappedValue = value
                } label: {
                    Label(value.capitalized, systemImage: value == "attempts" ? "square.stack.3d.up.fill" : "flag.checkered")
                        .font(.yardDisplay(.title3))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(tab == value ? Palette.navy : Palette.cream)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .padding(.vertical, 2)
                        .background {
                            if value == tab {
                                RoundedRectangle(cornerRadius: 12).fill(Palette.gold)
                                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.cream.opacity(0.7), lineWidth: 2) }
                                    .matchedGeometryEffect(id: "tab", in: tabIndicator)
                            }
                        }
                        .contentShape(Rectangle())
                }
            }
        }
        .buttonStyle(.plain)
        .padding(4)
        .background(Palette.navy, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: Palette.navy.opacity(0.28), radius: 0, y: 3)
        .accessibilityRepresentation {
            Picker("History type", selection: tabSelection) {
                Text("Attempts").tag("attempts")
                Text("Runs").tag("runs")
            }.pickerStyle(.segmented)
        }
        .frame(maxWidth: 620)
        .padding(.horizontal, 20)
    }

    private var tabSelection: Binding<String> {
        Binding(get: { tab }, set: { value in
            guard tab != value else {
                AudioFeedback.shared.buttonTap()
                return
            }
            withAnimation(motion) {
                expandedFilter = nil
                tab = value
            }
            AudioFeedback.shared.choiceChanged()
        })
    }

    private var selectedRule: Binding<MemoryRule> {
        Binding(get: { rule }, set: { value in
            guard rule != value else { return }
            withAnimation(motion) {
                expandedFilter = nil
                rule = value
                timing = "all"
            }
            Task { await app.setHistoryRule(value) }
        })
    }

    private var ruleSelector: some View {
        YardInlinePicker("Memory rule", choices: MemoryRule.allCases, selection: selectedRule, title: \.shortTitle)
    }

    private var modeToolbar: some View {
        let stack = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return stack {
            ruleSelector
            filterButton.fixedSize()
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .arcadePanel()
    }

    private var filterButton: some View {
        Button {
            AudioFeedback.shared.buttonTap()
            withAnimation(motion) {
                expandedFilter = nil
                filtersOpen.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "slider.horizontal.3")
                Text("Filters")
                if filterCount > 0 { Text("\(filterCount)").monospacedDigit() }
            }
            .font(.yardDisplay(.headline))
            .foregroundStyle(filtersOpen || filterCount > 0 ? Palette.sky : Palette.cream)
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Filters")
        .accessibilityValue("\(filtersOpen ? "Expanded" : "Collapsed"), \(filterCount) active")
    }

    private var filters: some View {
        VStack(spacing: 3) {
            filterPicker("Source", artwork: "wr_nav_campaign", selection: $source,
                         options: [.init(id: "all", title: "All sources")] + GameMode.allCases.map { .init(id: $0.rawValue, title: $0.title) })
            filterPicker("Facade", artwork: "wr_history_facade", selection: $geometry,
                         options: [.init(id: "all", title: "All facades")] + FacadeSize.all.map { .init(id: $0.id, title: $0.title) })
            filterPicker("Study", artwork: "wr_game_window_lit", selection: $study,
                         options: [.init(id: "all", title: "Standard + Guided"), .init(id: "standard", title: "Standard"), .init(id: "guided", title: "Guided")])
            filterPicker("Timing", artwork: "wr_nav_history", selection: $timing,
                         options: [.init(id: "all", title: "All timings")] + availableTimings.map { .init(id: $0, title: $0) })
            if filterCount > 0 {
                Button("Clear filters") {
                    AudioFeedback.shared.buttonTap()
                    clearFilters()
                }
                .buttonStyle(.plain)
                .font(.yardDisplay(.headline))
                .foregroundStyle(Palette.gold)
                .frame(minHeight: 44)
            }
        }
        .padding(8)
        .arcadePanel()
    }

    private func clearFilters() {
        withAnimation(motion) {
            expandedFilter = nil
            source = "all"
            geometry = "all"
            study = "all"
            timing = "all"
        }
    }

    private struct FilterOption: Identifiable {
        let id: String
        let title: String
    }

    private func filterPicker(_ label: String, artwork: String, selection: Binding<String>, options: [FilterOption]) -> some View {
        let isOpen = expandedFilter == label
        let current = options.first { $0.id == selection.wrappedValue }?.title ?? selection.wrappedValue
        return VStack(spacing: 0) {
            Button {
                AudioFeedback.shared.buttonTap()
                withAnimation(motion) { expandedFilter = isOpen ? nil : label }
            } label: {
                HStack(spacing: 12) {
                    Image(decorative: artwork)
                        .resizable().scaledToFit().frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(label.uppercased())
                            .font(.yardDisplay(.footnote)).tracking(1)
                            .foregroundStyle(Palette.sky)
                        Text(current)
                            .font(.yardDisplay(.title3))
                            .foregroundStyle(selection.wrappedValue == "all" ? Palette.cream : Palette.gold)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(Palette.gold)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("\(label), \(current)")
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            .accessibilityFocused($focusedFilter, equals: label)

            if isOpen {
                VStack(spacing: 2) {
                    ForEach(options) { option in
                        let selected = option.id == selection.wrappedValue
                        Button {
                            if selected { AudioFeedback.shared.buttonTap() }
                            else { AudioFeedback.shared.choiceChanged() }
                            withAnimation(motion) {
                                selection.wrappedValue = option.id
                                expandedFilter = nil
                            }
                            focusedFilter = label
                        } label: {
                            HStack(spacing: 10) {
                                Text(option.title)
                                    .font(.yardBody(.headline))
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                                if selected {
                                    Image(systemName: "checkmark").font(.body.bold())
                                        .accessibilityHidden(true)
                                }
                            }
                            .padding(.horizontal, 12).padding(.vertical, 4)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .foregroundStyle(selected ? Palette.navy : Palette.cream)
                            .background(selected ? Palette.gold : .clear, in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 6).padding(.bottom, 6)
                .transition(.opacity)
            }
        }
        .multilineTextAlignment(.leading)
        .buttonStyle(.plain)
        .background(Palette.night.opacity(isOpen ? 0.9 : 0.55), in: RoundedRectangle(cornerRadius: 10))
    }

    private func statistics(for entries: [AttemptResult]) -> some View {
        let average = entries.reduce(0) { $0 + $1.accuracy } / Double(entries.count)
        return ConstructionPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text(rule.title).font(.yardDisplay(.title3))
                HStack(alignment: .top, spacing: 10) {
                    statistic("Attempts", value: "\(entries.count)")
                    statistic("Exact", value: "\(entries.filter(\.success).count)")
                    statistic("Average", value: average.formatted(.number.precision(.fractionLength(1))) + "%")
                }
                if filterCount > 0 {
                    Text(activeFilterSummary).font(.yardBody(.caption))
                }
                Text("Based on the latest 900 saved attempts").font(.yardBody(.caption))
            }
        }
    }

    private var runStatistics: some View {
        ConstructionPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image("wr_ui_record_emblem").resizable().scaledToFit().frame(width: 56, height: 56).accessibilityHidden(true)
                    Text("Lifetime records").font(.yardDisplay(.title3))
                }
                HStack {
                    statistic("Best height", value: "\(app.archive.endlessRecords.bestHeight)")
                    statistic("Best streak", value: "\(app.archive.endlessRecords.bestStreak)")
                }
                Text("Latest 100 completed or stopped runs. Records are kept even when older history is removed.").font(.yardBody(.caption))
                if let run = app.archive.endlessRun, run.status == .active {
                    Text("Current run: \(run.height) floors · \(run.stability)/3 stability").font(.yardBody(.subheadline)).bold()
                }
            }
        }
    }

    private func statistic(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value).font(.yardDisplay(.title2)).monospacedDigit()
            Text(label).font(.yardBody(.caption))
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }

    private func attemptRow(_ attempt: AttemptResult) -> some View {
        Button { AudioFeedback.shared.buttonTap(); selectedAttempt = attempt } label: {
            ConstructionPanel {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(attempt.title, systemImage: attempt.success ? "checkmark.circle.fill" : "arrow.counterclockwise.circle")
                            .font(.yardBody(.headline))
                        Spacer()
                        Text("\(attempt.roundedAccuracy)%").font(.yardDisplay(.headline)).monospacedDigit()
                    }
                    Text(attempt.date.formatted(date: .abbreviated, time: .shortened)).font(.yardBody(.caption))
                    Text("\(attempt.mode.title)\(attempt.levelID.map { " · \($0)" } ?? "") · \(attempt.rule.shortTitle)").font(.yardBody(.subheadline))
                    if let daily = attempt.daily { Text(daily.title).font(.yardBody(.subheadline)).bold() }
                    Text("\(attempt.pattern.grid.title) · \(attempt.pattern.signalCount) \(attempt.rule == .sequence ? "steps" : "targets") · \(attempt.pattern.timingTitle)").font(.yardBody(.caption))
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint("Open this saved result")
    }

    private func runRow(_ run: RunSummary) -> some View {
        ConstructionPanel {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(run.height) floors").font(.yardDisplay(.title2))
                Text(run.endedAt.formatted(date: .abbreviated, time: .shortened)).font(.yardBody(.caption))
                Text("Best streak \(run.bestStreak) · \(run.checkedAttempts) checks").font(.yardBody(.subheadline))
                Text(run.reason.capitalized).font(.yardBody(.caption)).fontWeight(.semibold)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var attemptEmptyState: some View {
        let archiveIsEmpty = app.archive.attempts.isEmpty
        let noMatches = !archiveIsEmpty && filterCount > 0
        let title = noMatches ? "No matching attempts" : archiveIsEmpty ? "No attempts yet" : "No \(rule.shortTitle) attempts yet"
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            Image(decorative: "wr_history_facade")
                .resizable().scaledToFit()
                .frame(width: typeSize.isAccessibilitySize ? 96 : 108, height: typeSize.isAccessibilitySize ? 100 : 132)
            VStack(alignment: .leading, spacing: 12) {
                Text(title)
                    .font(.yardDisplay(.title2))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                ConstructionButton(title: noMatches ? "Clear filters" : "Practice",
                                   systemImage: noMatches ? "slider.horizontal.3" : "play.fill") {
                    if noMatches { clearFilters() }
                    else { onNavigate(.practice) }
                }
            }
            .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .arcadePanel()
    }

    private func timingKey(_ pattern: Pattern) -> String {
        pattern.rule == .sequence ? "\(pattern.pulseOnMs)/\(pattern.pulseGapMs) ms" : "\(pattern.revealMs / 1000) seconds"
    }
}

private struct ArchivedAttemptView: View {
    let result: AttemptResult
    @Environment(\.dismiss) private var dismiss
    @State private var reviewing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ConstructionPanel {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(result.title).font(.yardDisplay(.largeTitle)).accessibilityAddTraits(.isHeader)
                            Label("\(result.roundedAccuracy)%", systemImage: result.success ? "checkmark.seal.fill" : "scope")
                                .font(.yardDisplay(.largeTitle)).monospacedDigit().foregroundStyle(Palette.sky)
                            Text("\(result.mode.title) · \(result.rule.title)").font(.yardBody(.headline))
                            if let daily = result.daily { Text("\(daily.title) · \(daily.day)").font(.yardBody(.subheadline)) }
                            Text(result.date.formatted(date: .abbreviated, time: .shortened)).font(.yardBody(.subheadline))
                            Text("\(result.pattern.grid.title) · \(result.pattern.timingTitle)")
                            if let level = result.levelID { Text("Level \(level.dropFirst())") }
                        }
                    }
                    ConstructionPanel {
                        VStack(spacing: 12) {
                            if result.rule == .sequence {
                                Text("Correct steps \(result.correctSteps) of \(result.pattern.sequence.count)")
                            } else {
                                Text("Correct \(result.correctCells.count) · Missed \(result.missedCells.count) · Extra \(result.extraCells.count)")
                            }
                            if let stability = result.remainingStability { StabilityMeter(value: stability) }
                            if result.mode == .campaign && result.success { StarsView(count: result.starsAwarded) }
                            if result.mode == .endless { Text("Height \(result.height) · Streak \(result.streak)") }
                        }
                    }
                    Text("Saved result. Viewing it never changes your tower or records.")
                        .font(.yardBody(.footnote)).padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .arcadePanel()
                    ConstructionButton(title: "Review", systemImage: "rectangle.split.2x1") { reviewing = true }
                    ConstructionButton(title: "Back", secondary: true) { dismiss() }
                }
                .padding(24)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background { SceneBackground(district: 1, paused: reviewing) }
            .font(.yardBody(.body))
            .foregroundStyle(Palette.cream)
            .navigationTitle("Saved Attempt").navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Back") { AudioFeedback.shared.buttonTap(); dismiss() } } }
            .sheet(isPresented: $reviewing) {
                NavigationStack {
                    WindowReviewView(result: result)
                        .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Back") { AudioFeedback.shared.buttonTap(); reviewing = false } } }
                }
            }
        }
    }
}
