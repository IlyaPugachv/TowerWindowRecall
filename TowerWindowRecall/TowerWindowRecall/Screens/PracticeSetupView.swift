import SwiftUI

struct PracticeSetupView: View {
    var app: GameAppModel
    var onNavigate: (AppRoute) -> Void
    @State private var configuration = PracticeConfiguration()
    @State private var configurations: [MemoryRule: PracticeConfiguration] = [:]
    @State private var loaded = false
    @State private var starting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.presentYardAlert) private var presentYardAlert

    private var preview: Pattern { Pattern(rule: configuration.rule, grid: configuration.grid) }
    private var ruleBinding: Binding<MemoryRule> {
        Binding(get: { configuration.rule }, set: { rule in
            guard rule != configuration.rule else { return }
            configurations[configuration.rule] = configuration
            let previous = configuration
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                configuration = configurations[rule] ?? app.archive.practice(for: rule)
            }
            app.practiceSetupRule = rule
            app.setPracticeStreak(0)
            Task { await app.savePracticeConfiguration(previous) }
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeading(title: "Practice") { saveAndLeave() }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ConstructionPanel {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    sectionTitle("Challenge")
                                    Text(configuration.rule.instruction)
                                        .font(.yardBody(.subheadline))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                                Image(decorative: "wr_onboarding_\(configuration.rule.rawValue)")
                                    .resizable().scaledToFit().frame(width: 72, height: 58)
                                    .id(configuration.rule).transition(.opacity)
                            }
                            YardInlinePicker("Challenge", choices: MemoryRule.allCases, selection: ruleBinding, title: \.shortTitle)
                        }
                    }
                    ConstructionPanel {
                        VStack(alignment: .leading, spacing: 10) {
                            sectionTitle("Facade")
                            YardInlinePicker("Facade size", choices: FacadeSize.all, selection: $configuration.grid, title: \.title)
                            if configuration.rule == .sequence {
                                Stepper("Steps: \(configuration.sequenceLength)", value: configurationBinding(\.sequenceLength), in: 2...12)
                                sectionTitle("Tempo")
                                YardInlinePicker("Tempo", choices: SequenceTempo.allCases, selection: $configuration.tempo, title: \.title)
                                Text("\(configuration.tempo.pulseOnMs) ms light · \(configuration.tempo.pulseGapMs) ms between signals")
                                    .font(.yardBody(.caption)).monospacedDigit()
                            } else {
                                Stepper("Targets: \(configuration.targetCount)", value: configurationBinding(\.targetCount), in: configuration.targetRange)
                                if configuration.rule == .focus {
                                    Stepper("Distractors: \(configuration.distractorCount)", value: configurationBinding(\.distractorCount), in: configuration.distractorRange)
                                }
                                sectionTitle("Study time")
                                YardInlinePicker("Study duration", choices: [3000, 4000, 6000, 8000], selection: $configuration.revealMs) { "\($0 / 1000)s" }
                            }
                            Divider()
                            Toggle("Guided Study", isOn: configurationBinding(\.guided))
                                .font(.yardBody(.headline)).tint(Palette.sky)
                            Text(configuration.guided ? "You decide when to hide the pattern. In Sequence, advance one signal at a time." : "Study the pattern for the selected time, then recall it without a timer.")
                                .font(.yardBody(.footnote)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        sectionTitle("Your practice facade")
                        FacadeBoard(pattern: preview)
                            .frame(height: CGFloat(configuration.grid.rows * 48 + 30))
                        Text("A new pattern is created when you start.").font(.yardBody(.footnote))
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .arcadePanel()
                    if let message = app.message {
                        Text(message).font(.yardBody(.footnote)).padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading).arcadePanel()
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            ConstructionButton(title: "Start Practice", systemImage: "play.fill") {
                guard !starting else { return }
                presentYardAlert.confirmReplacingRound(app.resumableDraft) {
                    guard !starting else { return }
                    configuration.clamp()
                    configurations[configuration.rule] = configuration
                    let snapshot = configuration
                    starting = true
                    Task { await app.startPractice(snapshot); starting = false }
                }
            }
            .disabled(starting)
            .frame(maxWidth: 580)
            .padding(.horizontal, 20).padding(.vertical, 10)
        }
        .background { SceneBackground(district: 1, paused: app.session != nil) }
        .font(.yardBody(.body))
        .foregroundStyle(Palette.cream)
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
        }
        .onDisappear {
            let snapshot = configuration
            Task { await app.savePracticeConfiguration(snapshot) }
        }
    }

    private func configurationBinding<Value: Equatable>(_ keyPath: WritableKeyPath<PracticeConfiguration, Value>) -> Binding<Value> {
        Binding(get: { configuration[keyPath: keyPath] }, set: { value in
            guard configuration[keyPath: keyPath] != value else { return }
            configuration[keyPath: keyPath] = value
            AudioFeedback.shared.choiceChanged()
        })
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.yardDisplay(.title3)).accessibilityAddTraits(.isHeader)
    }

    private func saveAndLeave() {
        let snapshot = configuration
        Task { await app.savePracticeConfiguration(snapshot); onNavigate(.home) }
    }
}
