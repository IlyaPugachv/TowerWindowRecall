import SwiftUI

struct SettingsView: View {
    var app: GameAppModel
    var onNavigate: (AppRoute) -> Void
    @State private var settings = GameSettings()
    @State private var showHowTo = false
    @State private var showOnboarding = false
    @State private var showAbout = false
    @State private var confirmReset = false
    @State private var resetting = false
    @State private var resetFailed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeading(title: "Settings") { onNavigate(.home) }
            ScrollView {
                VStack(spacing: 20) {
                    Image("wr_tower_emblem").resizable().scaledToFit().frame(width: 210, height: 98).accessibilityHidden(true)
                    ConstructionPanel {
                        VStack(alignment: .leading, spacing: 18) {
                            Text("Make yourself at home").font(.title3.bold())
                            Toggle("Sound Effects", isOn: binding(\.soundEffects, setting: .soundEffects))
                            Divider()
                            Toggle("Music", isOn: binding(\.music, setting: .music))
                            Divider()
                            Toggle("Haptics", isOn: binding(\.haptics, setting: .haptics))
                        }.tint(Palette.blue)
                    }
                    ConstructionPanel {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Learn & explore").font(.title3.bold())
                            settingsRow("How to Play", symbol: "questionmark.circle") { showHowTo = true }
                            settingsRow("Replay Introduction", symbol: "play.rectangle") { showOnboarding = true }
                            settingsRow("About", symbol: "info.circle") { showAbout = true }
                            Label(reduceMotion ? "Reduced motion is active" : "Follows your system motion settings", systemImage: "accessibility")
                                .font(.footnote)
                        }
                    }
                    ConstructionPanel {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Local data").font(.title3.bold())
                            Text("Your tower, records, settings, and attempt history are saved on this device. No account or internet connection is needed.")
                            Button(role: .destructive) { confirmReset = true } label: {
                                Label("Reset All Data", systemImage: "trash").font(.headline).frame(minHeight: 44)
                            }.disabled(resetting)
                            if resetFailed {
                                Text("Your data could not be reset. Your saved progress has been kept.").font(.footnote)
                                Button("Retry") { reset() }.frame(minHeight: 44)
                            }
                        }
                    }
                    if let message = app.message { Text(message).font(.footnote) }
                }.padding(20)
            }
        }
        .background { SceneBackground(district: 1) }
        .foregroundStyle(Palette.navy)
        .onAppear { settings = app.archive.settings }
        .confirmationDialog("Reset All Data?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Delete All Local Data", role: .destructive) { reset() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This permanently removes campaign floors and stars, stability, daily blueprints, all attempts and runs, records, settings, and introduction progress from this device.") }
        .sheet(isPresented: $showHowTo) {
            HowToPlayView { openGuidedPractice() }
        }
        .sheet(isPresented: $showAbout) { AboutView() }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView(app: app, replay: true) { showOnboarding = false }
        }
    }

    private func settingsRow(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button { AudioFeedback.shared.play(.uiTap); action() } label: {
            HStack { Label(title, systemImage: symbol); Spacer(); Image(systemName: "chevron.right").font(.caption.bold()) }
                .frame(minHeight: 44)
        }
    }

    private func binding(_ keyPath: WritableKeyPath<GameSettings, Bool>, setting: GameAppModel.SettingKey) -> Binding<Bool> {
        Binding(get: { settings[keyPath: keyPath] }, set: { value in
            settings[keyPath: keyPath] = value
            AudioFeedback.shared.configure(settings)
            AudioFeedback.shared.play(.uiTap)
            Task {
                await app.updateSetting(setting, enabled: value)
                if settings[keyPath: keyPath] == value {
                    settings[keyPath: keyPath] = app.archive.settings[keyPath: keyPath]
                    AudioFeedback.shared.configure(settings)
                }
            }
        })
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

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0" }
    private var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Image("wr_tower_emblem").resizable().scaledToFit().frame(height: 110).frame(maxWidth: .infinity).accessibilityHidden(true)
                    Text("Tower Window Recall").font(.system(.title, design: .rounded, weight: .bold))
                    Text("Version \(version) (\(build))").font(.subheadline.monospacedDigit())
                    Text("Build a skyline one remembered pattern at a time. Thirty handcrafted challenges, three ways to remember, and a tower that grows with you.")
                    Text("Stored on your device").font(.headline)
                    Text("Daily Blueprint downloads a shared challenge for the day. Once downloaded, you can play it offline. Campaign, Practice, and Endless Tower also work offline. Progress and settings are saved on this device. Reset All Data clears your progress and the downloaded blueprint.")
                    Text("The game has no account, ads, purchases, or analytics.")
                    Text("Each daily window pattern is adapted from the moves in the Lichess daily puzzle.")
                    if let database = URL(string: "https://database.lichess.org/#puzzles") {
                        Link("Lichess open puzzle database", destination: database)
                    }
                    Text("Art & sound credits").font(.headline)
                    Text("Original artwork created for Tower Window Recall with OpenAI ImageGen. Original synthesized sound effects and music were created for this project. No third-party recordings or stock image packs are bundled. These project resources require no in-app attribution to an external stock provider.")
                    Text("System typefaces and SF Symbols are provided by Apple and used under Apple's platform terms.").font(.footnote)
                    Text("Accessibility").font(.headline)
                    Text("Gold circles and blue diamonds distinguish signals by shape and color. Practice includes Guided Study. Interface text supports Dynamic Type, and motion follows the system Reduce Motion setting.")
                }.padding(24)
            }
            .background(Palette.cream).foregroundStyle(Palette.navy)
            .navigationTitle("About").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}
