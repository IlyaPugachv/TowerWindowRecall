import SwiftUI
import UIKit

enum AppRoute: Hashable { case home, map, practice, history, settings, finale }

struct ContentView: View {
    @State private var app = GameAppModel()
    @State private var path: [AppRoute] = []
    @State private var resourcesReady = false
    @State private var resetConfirmation = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            if app.loading || !resourcesReady || app.loadError != nil {
                loadingView
            } else if !app.archive.onboardingCompleted {
                OnboardingView(app: app) { path = [] }
            } else {
                ZStack {
                    NavigationStack(path: $path) {
                        TowerYardView(app: app, onNavigate: navigate)
                            .toolbar(.hidden, for: .navigationBar)
                            .navigationDestination(for: AppRoute.self) { destination in
                                screen(destination)
                                    .navigationBarTitleDisplayMode(.inline)
                                    .toolbar(.visible, for: .navigationBar)
                            }
                    }.tint(Palette.navy)
                        .allowsHitTesting(app.session == nil)
                        .accessibilityHidden(app.session != nil)
                    if let session = app.session {
                        GameplayView(app: app, session: session, onNavigate: navigate)
                            .id(ObjectIdentifier(session)).zIndex(1)
                    }
                }
            }
            if scenePhase != .active { Palette.navy.ignoresSafeArea().overlay(Image("wr_tower_emblem").resizable().scaledToFit().frame(width: 208, height: 98)).accessibilityLabel("Game paused") }
        }
        .preferredColorScheme(.light)
        .task {
            app.onFeedback = { name in
                if name == "stop_all" { AudioFeedback.shared.suspend() }
                else if name == "stop_effects" { AudioFeedback.shared.stopEffects() }
                else if name == "music_study" { AudioFeedback.shared.setObserving(true) }
                else if name == "music_menu" { AudioFeedback.shared.setObserving(false) }
                else if name == "haptic_light" { AudioFeedback.shared.selection() }
                else if name == "haptic_success" { AudioFeedback.shared.impact(success: true) }
                else if name == "haptic_warning" { AudioFeedback.shared.impact(success: false) }
                else { AudioFeedback.shared.semantic(name) }
            }
            await load()
        }
        .onChange(of: path) { _, value in
            if value.isEmpty && app.session == nil { app.endPracticeSession() }
        }
        .onChange(of: app.archive.settings) { _, value in AudioFeedback.shared.configure(value) }
        .onChange(of: scenePhase) { _, value in
            if value == .active {
                app.sceneBecameActive()
                AudioFeedback.shared.setActive(true)
            } else {
                app.sceneBecameInactive()
                AudioFeedback.shared.setActive(false)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let message = app.message {
                HStack {
                    Text(message).font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                    if !message.hasPrefix("Local storage is unavailable") { Button("Dismiss") { app.message = nil }.font(.caption.bold()) }
                }.padding(12).background(Palette.cream).foregroundStyle(Palette.navy)
            }
        }
        .confirmationDialog("Reset Local Data?", isPresented: $resetConfirmation, titleVisibility: .visible) {
            Button("Reset All Data", role: .destructive) { Task { await app.resetAllData(); if app.loadError == nil { await load(); path = [] } } }
        } message: { Text("This deletes all campaign progress, stars, runs, history, and settings from this device.") }
    }
    @ViewBuilder private func screen(_ route: AppRoute) -> some View {
        switch route {
        case .home: TowerYardView(app: app, onNavigate: navigate)
        case .map: CampaignMapView(app: app, onNavigate: navigate)
        case .practice: PracticeSetupView(app: app, onNavigate: navigate)
        case .history: HistoryView(app: app, onNavigate: navigate)
        case .settings: SettingsView(app: app, onNavigate: navigate)
        case .finale: CampaignFinaleView(app: app, onNavigate: navigate)
        }
    }
    private var loadingView: some View {
        ZStack {
            Palette.sky.ignoresSafeArea()
            Image("wr_tower_emblem").resizable().scaledToFit().frame(width: 208, height: 98)
                .overlay(alignment: .bottom) {
                    if app.loadError == nil {
                        Image("wr_crane_hook").resizable().scaledToFit().frame(width: 24, height: 32)
                            .phaseAnimator([false, true]) { image, phase in image.offset(y: reduceMotion ? 18 : phase ? 26 : 14) }
                    }
                }
            VStack {
                Spacer()
                VStack(spacing: 16) {
                    Text("Tower Window Recall").font(.title.bold()).fontDesign(.rounded)
                    if let error = app.loadError {
                        ConstructionPanel {
                            VStack(spacing: 12) {
                                Text(error).multilineTextAlignment(.center)
                                ConstructionButton("Try Again") { Task { await load() } }
                                if !app.contentError { ConstructionButton("Reset Local Data", secondary: true) { resetConfirmation = true } }
                            }
                        }
                    } else {
                        ProgressView().tint(Palette.navy)
                        Text(app.loadStage).font(.subheadline)
                    }
                }.padding(24)
                Spacer().frame(height: 50)
            }
        }.foregroundStyle(Palette.navy).ignoresSafeArea()
    }
    private func load() async {
        await app.load()
        guard app.loadError == nil else { return }
        _ = UIImage(named: "wr_tower_emblem")?.preparingForDisplay()
        _ = UIImage(named: "wr_background_01")?.preparingForDisplay()
        AudioFeedback.shared.prepare()
        AudioFeedback.shared.configure(app.archive.settings)
        resourcesReady = true
    }
    private func navigate(_ destination: AppRoute) {
        if destination == .home { app.endPracticeSession() }
        guard (path.last ?? .home) != destination else { return }
        AudioFeedback.shared.stopEffects()
        AudioFeedback.shared.setObserving(false)
        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .easeInOut(duration: 0.32)) { path = destination == .home ? [] : [destination] }
    }
}
