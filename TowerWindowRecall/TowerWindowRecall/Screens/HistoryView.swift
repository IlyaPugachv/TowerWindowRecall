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
    private var average: Double { attempts.isEmpty ? 0 : attempts.reduce(0) { $0 + $1.accuracy } / Double(attempts.count) }
    private var filterDescription: String {
        [rule.title, source == "all" ? "All sources" : GameMode(rawValue: source)?.title ?? source,
         geometry == "all" ? "All facades" : geometry.replacingOccurrences(of: "x", with: " × "),
         study == "all" ? "Standard + Guided" : study.capitalized,
         timing == "all" ? "All timings" : timing].joined(separator: " · ")
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeading(title: "History", subtitle: "Every attempt tells a story") { onNavigate(.home) }
            Picker("History type", selection: $tab) {
                Text("Attempts").tag("attempts")
                Text("Runs").tag("runs")
            }.pickerStyle(.segmented).padding(.horizontal, 20).padding(.bottom, 8)
            ScrollView {
                LazyVStack(spacing: 16) {
                    if tab == "attempts" {
                        filters
                        statistics
                        if attempts.isEmpty { emptyState }
                        ForEach(attempts) { attempt in attemptRow(attempt).id(attempt.id) }
                    } else {
                        runStatistics
                        if app.archive.runSummaries.isEmpty { emptyState }
                        ForEach(app.archive.runSummaries.sorted(by: { $0.endedAt > $1.endedAt })) { summary in runRow(summary) }
                    }
                }
                .scrollTargetLayout().padding(20)
            }
            .scrollPosition(id: $scrollID)
        }
        .background { SceneBackground(district: 1) }
        .foregroundStyle(Palette.navy)
        .onAppear {
            guard !loaded else { return }
            rule = app.archive.lastHistoryRule
            loaded = true
        }
        .onChange(of: rule) { _, value in
            timing = "all"
            AudioFeedback.shared.play(.uiTap)
            Task { await app.setHistoryRule(value) }
        }
        .sheet(item: $selectedAttempt) { attempt in ArchivedAttemptView(result: attempt) }
    }

    private var filters: some View {
        ConstructionPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text("Filter attempts").font(.headline)
                Picker("Memory rule", selection: $rule) {
                    ForEach(MemoryRule.allCases) { Text($0.shortTitle).tag($0) }
                }.pickerStyle(.segmented)
                filterPicker("Source", selection: $source) {
                    Text("All sources").tag("all")
                    ForEach(GameMode.allCases) { Text($0.title).tag($0.rawValue) }
                }
                filterPicker("Facade", selection: $geometry) {
                    Text("All facades").tag("all")
                    ForEach(FacadeSize.all) { Text($0.title).tag($0.id) }
                }
                filterPicker("Study", selection: $study) {
                    Text("Standard + Guided").tag("all")
                    Text("Standard").tag("standard")
                    Text("Guided").tag("guided")
                }
                filterPicker("Timing", selection: $timing) {
                    Text("All timings").tag("all")
                    ForEach(availableTimings, id: \.self) { Text($0).tag($0) }
                }
            }
        }
    }

    private func filterPicker<Options: View>(_ label: String, selection: Binding<String>, @ViewBuilder options: () -> Options) -> some View {
        HStack {
            Text(label).font(.subheadline)
            Spacer()
            Picker(label, selection: selection, content: options).tint(Palette.blue)
        }.frame(minHeight: 44)
    }

    private var statistics: some View {
        ConstructionPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text(rule.title).font(.title3.bold())
                HStack(alignment: .top, spacing: 10) {
                    statistic("Attempts", value: "\(attempts.count)")
                    statistic("Exact", value: "\(attempts.filter(\.success).count)")
                    statistic("Average", value: average.formatted(.number.precision(.fractionLength(1))) + "%")
                }
                Text(filterDescription).font(.caption).fixedSize(horizontal: false, vertical: true)
                Text("Based on the latest 900 saved attempts").font(.caption)
            }
        }
    }

    private var runStatistics: some View {
        ConstructionPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image("wr_ui_record_emblem").resizable().scaledToFit().frame(width: 56, height: 56).accessibilityHidden(true)
                    Text("Lifetime records").font(.title3.bold())
                }
                HStack {
                    statistic("Best height", value: "\(app.archive.endlessRecords.bestHeight)")
                    statistic("Best streak", value: "\(app.archive.endlessRecords.bestStreak)")
                }
                Text("Latest 100 completed or stopped runs. Records are kept even when older history is removed.").font(.caption)
                if let run = app.archive.endlessRun, run.status == .active {
                    Text("Current run: \(run.height) floors · \(run.stability)/3 stability").font(.subheadline.bold())
                }
            }
        }
    }

    private func statistic(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit()
            Text(label).font(.caption)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }

    private func attemptRow(_ attempt: AttemptResult) -> some View {
        Button { AudioFeedback.shared.play(.uiTap); selectedAttempt = attempt } label: {
            ConstructionPanel {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(attempt.title, systemImage: attempt.success ? "checkmark.circle.fill" : "arrow.counterclockwise.circle")
                            .font(.headline)
                        Spacer()
                        Text("\(attempt.roundedAccuracy)%").font(.headline.monospacedDigit())
                    }
                    Text(attempt.date.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                    Text("\(attempt.mode.title)\(attempt.levelID.map { " · \($0)" } ?? "") · \(attempt.rule.shortTitle)").font(.subheadline)
                    if let daily = attempt.daily { Text(daily.title).font(.subheadline.bold()) }
                    Text("\(attempt.pattern.grid.title) · \(attempt.pattern.signalCount) \(attempt.rule == .sequence ? "steps" : "targets") · \(attempt.pattern.timingTitle)").font(.caption)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint("Open this saved result")
    }

    private func runRow(_ run: RunSummary) -> some View {
        ConstructionPanel {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(run.height) floors").font(.system(.title2, design: .rounded, weight: .bold))
                Text(run.endedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                Text("Best streak \(run.bestStreak) · \(run.checkedAttempts) checks").font(.subheadline)
                Text(run.reason.capitalized).font(.caption.weight(.semibold))
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var emptyState: some View {
        ConstructionPanel {
            VStack(spacing: 14) {
                Image("wr_onboarding_recall").resizable().scaledToFit().frame(height: 130).accessibilityHidden(true)
                Text("Your next attempt starts here.").font(.title3.bold()).multilineTextAlignment(.center)
                ConstructionButton(title: "Practice", systemImage: "play.fill") { onNavigate(.practice) }
            }
        }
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
                VStack(spacing: 20) {
                    Text(result.title).font(.system(.largeTitle, design: .rounded, weight: .bold)).multilineTextAlignment(.center)
                    Text("\(result.roundedAccuracy)%").font(.system(.largeTitle, design: .rounded, weight: .heavy)).monospacedDigit()
                    Text("\(result.mode.title) · \(result.rule.title)").font(.headline)
                    if let daily = result.daily { Text("\(daily.title) · \(daily.day)").font(.subheadline) }
                    Text(result.date.formatted(date: .abbreviated, time: .shortened)).font(.subheadline)
                    Text("\(result.pattern.grid.title) · \(result.pattern.timingTitle)")
                    if let level = result.levelID { Text("Level \(level.dropFirst())") }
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
                    Text("Saved result. Viewing it never changes your tower or records.").font(.footnote).multilineTextAlignment(.center)
                    ConstructionButton(title: "Review", systemImage: "rectangle.split.2x1") { reviewing = true }
                    ConstructionButton(title: "Back", secondary: true) { dismiss() }
                }.padding(24)
            }
            .background(Palette.cream).foregroundStyle(Palette.navy)
            .navigationTitle("Saved Attempt").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Back") { dismiss() } } }
            .sheet(isPresented: $reviewing) {
                NavigationStack {
                    WindowReviewView(result: result)
                        .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Back") { reviewing = false } } }
                }
            }
        }
    }
}
