import SwiftUI

struct PracticeSetupView: View {
    var app: GameAppModel
    var onNavigate: (AppRoute) -> Void
    @State private var configuration = PracticeConfiguration()
    @State private var configurations: [MemoryRule: PracticeConfiguration] = [:]
    @State private var loaded = false
    @State private var starting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var preview: Pattern { Pattern(rule: configuration.rule, grid: configuration.grid) }
    private var ruleBinding: Binding<MemoryRule> {
        Binding(get: { configuration.rule }, set: { rule in
            configurations[configuration.rule] = configuration
            let previous = configuration
            withAnimation(reduceMotion ? .linear(duration: 0.1) : .easeInOut(duration: 0.2)) {
                configuration = configurations[rule] ?? app.archive.practice(for: rule)
            }
            app.practiceSetupRule = rule
            app.setPracticeStreak(0)
            AudioFeedback.shared.play(.uiTap)
            AudioFeedback.shared.selection()
            Task { await app.savePracticeConfiguration(previous) }
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeading(title: "Practice", subtitle: "Build confidence at your own pace") { saveAndLeave() }
            ScrollView {
                VStack(spacing: 18) {
                    ConstructionPanel {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Challenge").font(.headline)
                            Picker("Challenge", selection: ruleBinding) {
                                ForEach(MemoryRule.allCases) { Text($0.shortTitle).tag($0) }
                            }.pickerStyle(.segmented)
                            Text(configuration.rule.instruction).font(.subheadline)
                            Divider()
                            Picker("Facade", selection: $configuration.grid) {
                                ForEach(FacadeSize.all) { Text($0.title).tag($0) }
                            }.pickerStyle(.segmented).accessibilityLabel("Facade size")
                            if configuration.rule == .sequence {
                                Stepper("Steps: \(configuration.sequenceLength)", value: $configuration.sequenceLength, in: 2...12)
                                Picker("Tempo", selection: $configuration.tempo) {
                                    ForEach(SequenceTempo.allCases) { Text($0.title).tag($0) }
                                }.pickerStyle(.segmented)
                                Text("\(configuration.tempo.pulseOnMs) ms light · \(configuration.tempo.pulseGapMs) ms between signals")
                                    .font(.caption.monospacedDigit())
                            } else {
                                Stepper("Targets: \(configuration.targetCount)", value: $configuration.targetCount, in: configuration.targetRange)
                                if configuration.rule == .focus {
                                    Stepper("Distractors: \(configuration.distractorCount)", value: $configuration.distractorCount, in: configuration.distractorRange)
                                }
                                Picker("Study time", selection: $configuration.revealMs) {
                                    ForEach([3000, 4000, 6000, 8000], id: \.self) { Text("\($0 / 1000)s").tag($0) }
                                }.pickerStyle(.segmented).accessibilityLabel("Study duration")
                            }
                            Divider()
                            Toggle("Guided Study", isOn: $configuration.guided).tint(Palette.blue)
                            Text(configuration.guided ? "You decide when to hide the pattern. In Sequence, advance one signal at a time." : "Study the pattern for the selected time, then recall it without a timer.")
                                .font(.footnote)
                        }
                    }
                    VStack(spacing: 8) {
                        Text("Your practice facade").font(.headline)
                        FacadeBoard(pattern: preview)
                            .frame(height: CGFloat(configuration.grid.rows * 48 + 30))
                        Text("A new pattern is created when you start.").font(.footnote)
                    }
                    if let message = app.message { Text(message).font(.footnote) }
                }.padding(20)
            }
            ConstructionButton(title: "Start Practice", systemImage: "play.fill") {
                guard !starting else { return }
                configuration.clamp()
                configurations[configuration.rule] = configuration
                starting = true
                Task { await app.startPractice(configuration); starting = false }
            }.disabled(starting).padding(.horizontal, 20).padding(.vertical, 10)
        }
        .background { SceneBackground(district: 1) }
        .foregroundStyle(Palette.navy)
        .onAppear {
            guard !loaded else { return }
            configuration = app.archive.practice(for: app.practiceSetupRule)
            for rule in MemoryRule.allCases { configurations[rule] = app.archive.practice(for: rule) }
            loaded = true
        }
        .onChange(of: app.session == nil) { _, isMenu in
            guard isMenu else { return }
            configuration = app.archive.practice(for: app.practiceSetupRule)
            for rule in MemoryRule.allCases { configurations[rule] = app.archive.practice(for: rule) }
        }
        .onChange(of: configuration.grid) { _, _ in configuration.clamp() }
        .onChange(of: configuration.targetCount) { _, _ in configuration.clamp() }
        .onChange(of: configuration) { old, new in
            guard loaded, old.rule == new.rule else { return }
            configurations[new.rule] = new
            app.setPracticeStreak(0)
            AudioFeedback.shared.play(.uiTap)
            AudioFeedback.shared.selection()
        }
        .onDisappear {
            let snapshot = configuration
            Task { await app.savePracticeConfiguration(snapshot) }
        }
    }

    private func saveAndLeave() {
        let snapshot = configuration
        Task { await app.savePracticeConfiguration(snapshot); onNavigate(.home) }
    }
}
