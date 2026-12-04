import SwiftUI

struct SettingsView: View {
    var app: GameAppModel
    var onNavigate: (AppRoute) -> Void
    @State private var settings = GameSettings()
    @State private var showHowTo = false
    @State private var showOnboarding = false
    @State private var showAbout = false
    @State private var showPrivacyPolicy = false
    @State private var resetting = false
    @State private var resetFailed = false
    @Environment(\.presentYardAlert) private var presentYardAlert
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeading(title: "Settings") { onNavigate(.home) }
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ConstructionPanel {
                        VStack(alignment: .leading, spacing: 0) {
                            sectionTitle("Sound & haptics")
                            settingSwitch("Sound Effects", symbol: "speaker.wave.2", selection: binding(\.soundEffects, setting: .soundEffects))
                            Divider()
                            settingSwitch("Music", symbol: "music.note", selection: binding(\.music, setting: .music))
                            Divider()
                            settingSwitch("Haptics", symbol: "hand.tap", selection: binding(\.haptics, setting: .haptics))
                        }
                    }
                    ConstructionPanel {
                        VStack(alignment: .leading, spacing: 0) {
                            sectionTitle("Learn & explore")
                            settingSwitch("Rivet Hints", symbol: "bubble.left.fill", selection: binding(\.rivetHints, setting: .rivetHints))
                            Divider()
                            settingsRow("How to Play", symbol: "questionmark.circle") { showHowTo = true }
                            Divider()
                            settingsRow("Replay Introduction", symbol: "play.rectangle") { showOnboarding = true }
                            Divider()
                            settingsRow("About", symbol: "info.circle") { showAbout = true }
                            Label(reduceMotion ? "Reduced motion is active" : "Follows your system motion settings", systemImage: "accessibility")
                                .font(.yardBody(.footnote)).padding(.top, 12)
                        }
                    }
                    ConstructionPanel {
                        VStack(alignment: .leading, spacing: 8) {
                            sectionTitle("Local data")
                            Text("Your tower, records, settings, and attempt history are saved on this device.")
                            settingsRow("Privacy Policy", symbol: "hand.raised.fill") { showPrivacyPolicy = true }
                            Button(role: .destructive) { AudioFeedback.shared.buttonTap(); confirmReset() } label: {
                                Label("Reset All Data", systemImage: "trash")
                                    .font(.yardBody(.headline)).frame(minHeight: 44)
                            }.disabled(resetting)
                            if resetFailed {
                                Text("Your data could not be reset. Your saved progress has been kept.").font(.yardBody(.footnote))
                                Button("Retry") { AudioFeedback.shared.buttonTap(); reset() }.frame(minHeight: 44)
                            }
                        }
                    }
                    if let message = app.message {
                        ConstructionPanel { Text(message).font(.yardBody(.footnote)) }
                    }
                }
                .font(.yardBody(.body))
                .padding(.horizontal, 22).padding(.vertical, 16)
                .frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .background { SceneBackground(district: 1, paused: showHowTo || showOnboarding || showAbout || showPrivacyPolicy) }
        .foregroundStyle(Palette.cream)
        .onAppear { settings = app.archive.settings }
        .sheet(isPresented: $showHowTo) {
            HowToPlayView { openGuidedPractice() }
        }
        .sheet(isPresented: $showAbout) { AboutView() }
        .sheet(isPresented: $showPrivacyPolicy) { GamePrivacyPolicy() }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView(app: app, replay: true) { showOnboarding = false }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.yardDisplay(.title2)).accessibilityAddTraits(.isHeader)
    }

    private func settingSwitch(_ title: String, symbol: String, selection: Binding<Bool>) -> some View {
        Toggle(isOn: selection) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol).foregroundStyle(Palette.sky)
            }
        }
        .tint(Palette.sky)
        .frame(minHeight: 48)
        .accessibilityLabel(title)
    }

    private func settingsRow(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button { AudioFeedback.shared.buttonTap(); action() } label: {
            HStack {
                Label {
                    Text(title).foregroundStyle(Palette.cream)
                } icon: {
                    Image(systemName: symbol).foregroundStyle(Palette.sky)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.yardBody(.caption).bold())
                    .foregroundStyle(Palette.sky).accessibilityHidden(true)
            }
            .frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func binding(_ keyPath: WritableKeyPath<GameSettings, Bool>, setting: GameAppModel.SettingKey) -> Binding<Bool> {
        Binding(get: { settings[keyPath: keyPath] }, set: { value in
            guard settings[keyPath: keyPath] != value else { return }
            settings[keyPath: keyPath] = value
            AudioFeedback.shared.configure(settings)
            AudioFeedback.shared.choiceChanged()
            Task {
                await app.updateSetting(setting, enabled: value)
                if settings[keyPath: keyPath] == value {
                    settings[keyPath: keyPath] = app.archive.settings[keyPath: keyPath]
                    AudioFeedback.shared.configure(settings)
                }
            }
        })
    }

    private func confirmReset() {
        presentYardAlert(YardAlert(
            title: "Reset All Data?",
            message: "This permanently removes campaign floors and stars, stability, daily blueprints, all attempts and runs, records, settings, and introduction progress from this device.",
            symbol: "trash", confirmTitle: "Delete All Local Data",
            cancelTitle: "Cancel", isDestructive: true, confirm: reset
        ))
    }

    private func reset() {
        guard !resetting else { return }
        resetting = true
        Task {
            await app.resetAllData()
            resetting = false
            resetFailed = app.archive.onboardingCompleted
            if !resetFailed { AudioFeedback.shared.stopEffects(); onNavigate(.home) }
        }
    }

    private func openGuidedPractice() {
        showHowTo = false
        var config = app.archive.practice(for: .recall)
        config.guided = true
        app.practiceSetupRule = .recall
        Task { await app.savePracticeConfiguration(config); onNavigate(.practice) }
    }
}

private struct GamePrivacyPolicy: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Privacy Policy").font(.yardDisplay(.largeTitle)).accessibilityAddTraits(.isHeader)
                section("Your game", "Tower Window Recall saves your tower, unfinished rounds, results and settings on this device so you can pick up where you left off. You can play without an account. The game has no ads, analytics or tracking.")
                section("Daily Blueprint", "When you open the tower yard, the game checks for a saved challenge for today. If it needs a new one, it requests a public puzzle from Lichess. Lichess receives your IP address and connection information when it handles the request. Your answers, scores and game history are never included.")
                if let url = URL(string: "https://lichess.org/privacy") {
                    Link("Lichess privacy policy", destination: url)
                        .font(.yardBody(.headline)).foregroundStyle(Palette.sky)
                        .frame(minHeight: 44)
                }
                section("Delete your game data", "Open Settings and choose Reset All Data to erase your local progress, history, settings and downloaded challenge. For questions about connection information held by Lichess, use the contact details in its privacy policy.")
                ConstructionButton("Done", secondary: true) { dismiss() }
            }
            .font(.yardBody(.body)).lineSpacing(2)
            .padding(20).arcadePanel()
            .padding(20).frame(maxWidth: 480).frame(maxWidth: .infinity)
        }
        .background { SceneBackground(animated: false) }
        .foregroundStyle(Palette.cream)
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.yardDisplay(.title2)).accessibilityAddTraits(.isHeader)
            Text(body)
        }
    }
}

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0" }
    private var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 14) {
                        Image(decorative: "wr_tower_emblem").resizable().scaledToFit().frame(width: 82)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Tower Window Recall").font(.yardDisplay(.title))
                                .accessibilityAddTraits(.isHeader)
                            Text("Version \(version) (\(build))").font(.yardBody(.subheadline)).monospacedDigit()
                        }
                    }
                    Text("Build a skyline one remembered pattern at a time. Thirty handcrafted challenges, three ways to remember, and a tower that grows with you.")
                    Divider()
                    Text("Stored on your device").font(.yardDisplay(.title2)).accessibilityAddTraits(.isHeader)
                    Text("Daily Blueprint downloads a shared challenge for the day. Once downloaded, you can play it offline. Campaign, Practice, and Endless Tower also work offline. Progress and settings are saved on this device. Reset All Data clears your progress and the downloaded blueprint.")
                    Text("The game has no account, ads, purchases, or analytics.")
                    Text("Each daily window pattern is adapted from the moves in the Lichess daily puzzle.")
                    if let database = URL(string: "https://database.lichess.org/#puzzles") {
                        Link("Lichess open puzzle database", destination: database)
                    }
                    Divider()
                    Text("Art & sound credits").font(.yardDisplay(.title2)).accessibilityAddTraits(.isHeader)
                    Text("Original artwork created for Tower Window Recall with OpenAI ImageGen. Original synthesized sound effects and music were created for this project. No third-party recordings or stock image packs are bundled. These project resources require no in-app attribution to an external stock provider.")
                    Text("Barlow and Barlow Condensed © 2017 The Barlow Project Authors. Licensed under the SIL Open Font License 1.1. SF Symbols are provided by Apple under its platform terms.")
                        .font(.yardBody(.footnote))
                    Divider()
                    Text("Accessibility").font(.yardDisplay(.title2)).accessibilityAddTraits(.isHeader)
                    Text("Gold circles and blue diamonds distinguish signals by shape and color. Practice includes Guided Study. Interface text supports Dynamic Type, and motion follows the system Reduce Motion setting.")
                }
                .font(.yardBody(.body)).lineSpacing(2)
                .padding(16).arcadePanel()
                .padding(20).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .background { SceneBackground(animated: false) }
            .foregroundStyle(Palette.cream)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationTitle("About").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("About").font(.yardDisplay(.title2)).accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { AudioFeedback.shared.buttonTap(); dismiss() }.font(.yardBody(.headline))
                }
            }
            .tint(Palette.sky)
        }
    }
}
