import FirebaseCore
import FirebaseMessaging
import Foundation
import SwiftUI
import UIKit
import UserNotifications
import WebKit

enum AppRoute: Hashable { case home, map, practice, history, settings, finale }

struct ContentView: View {
    private static let minimumLoadingDuration: Duration = .seconds(Double.random(in: 2.09...5.09))

    let keeper: TowerKeeper
    @Binding var guideFinished: Bool
    @State private var destination: URL?
    @State private var app = GameAppModel()
    @State private var path: [AppRoute] = []
    @State private var resourcesReady = false
    @State private var loaderPlayback = LoaderTowerPlayback()
    @State private var activeAlert: YardAlert?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            if let destination {
                SkylineBoard(destination: destination, onInitialFailure: returnToYard)
                    .background(Color.black.ignoresSafeArea())
                    .transition(.opacity)
            } else if app.loading || !resourcesReady || app.loadError != nil {
                loadingView.transition(.opacity)
            } else if !guideFinished {
                TowerGuideSheet { guideFinished = true }
            } else if !app.archive.onboardingCompleted {
                OnboardingView(app: app) { path = [] }
                    .transition(.opacity)
            } else {
                ZStack {
                    NavigationStack(path: $path) {
                        TowerYardView(app: app, onNavigate: navigate, isFrontmost: path.isEmpty)
                            .background {
                                YardBackSwipe(isEnabled: app.session == nil && activeAlert == nil && scenePhase == .active)
                            }
                            .allowsHitTesting(path.isEmpty && app.session == nil)
                            .accessibilityHidden(!path.isEmpty || app.session != nil)
                            .toolbar(.hidden, for: .navigationBar)
                            .navigationDestination(for: AppRoute.self) { destination in
                                screen(destination)
                                    .safeAreaInset(edge: .top, spacing: 0) {
                                        YardBackBar { navigate(.home) }
                                    }
                                    .allowsHitTesting(app.session == nil)
                                    .accessibilityHidden(app.session != nil)
                                    .navigationBarBackButtonHidden()
                                    .toolbar(.hidden, for: .navigationBar)
                            }
                    }.tint(Palette.sky)
                        .allowsHitTesting(app.session == nil)
                        .accessibilityHidden(app.session != nil)
                    ZStack {
                        if let session = app.session {
                            GameplayView(app: app, session: session, onNavigate: navigate)
                                .transition(.opacity)
                        }
                    }
                    .zIndex(1)
                    .allowsHitTesting(app.session != nil)
                    .accessibilityHidden(app.session == nil)
                    .animation(reduceMotion || scenePhase != .active ? nil : .easeInOut(duration: 0.22),
                               value: app.session != nil)
                }
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: app.archive.onboardingCompleted)
        .overlay {
            if scenePhase != .active && resourcesReady {
                Palette.night.ignoresSafeArea()
                    .overlay(Image("wr_tower_emblem").resizable().scaledToFit().frame(width: 208, height: 98))
                    .accessibilityLabel("Game paused")
            }
        }
        .background(Palette.night.ignoresSafeArea())
        .font(.yardBody(.body))
        .foregroundStyle(Palette.cream)
        .tint(Palette.sky)
        .preferredColorScheme(destination == nil ? .dark : .light)
        .statusBarHidden(true)
        .task {
            guard !resourcesReady else { return }
            app.onFeedback = { name in
                if name == "stop_all" { AudioFeedback.shared.suspend() }
                else if name == "stop_effects" { AudioFeedback.shared.stopEffects() }
                else if name == "music_study" { AudioFeedback.shared.setObserving(true) }
                else if name == "music_menu" { AudioFeedback.shared.setObserving(false) }
                else { AudioFeedback.shared.semantic(name) }
            }
            await load()
        }
        .onChange(of: path) { _, value in
            if value.isEmpty && app.session == nil { app.endPracticeSession() }
        }
        .onChange(of: app.archive.settings) { _, value in AudioFeedback.shared.configure(value) }
        .onChange(of: app.message) { _, value in
            if value != nil { AudioFeedback.shared.haptic(.warning) }
        }
        .onChange(of: scenePhase == .active && destination == nil) { _, gameActive in
            if gameActive {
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
                    Text(message).font(.yardBody(.caption)).frame(maxWidth: .infinity, alignment: .leading)
                    if !message.hasPrefix("Local storage is unavailable") { Button("Dismiss") { AudioFeedback.shared.buttonTap(); app.message = nil }.font(.yardBody(.caption).bold()) }
                }.padding(12).background(Palette.panel).foregroundStyle(Palette.cream)
            }
        }
        .rivetTourHost(app: app)
        .yardAlertHost($activeAlert)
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
        LoadingSiteView(error: app.loadError, allowsReset: !app.contentError, playback: $loaderPlayback,
                        preparingGuide: !guideFinished,
                        onRetry: { Task { await load() } },
                        onReset: confirmLoadingReset)
    }
    private func confirmLoadingReset() {
        activeAlert = YardAlert(title: "Reset Local Data?",
                                message: "This deletes your tower, daily blueprints, runs, history, and settings from this device.",
                                symbol: "trash", confirmTitle: "Reset All Data",
                                cancelTitle: "Cancel", isDestructive: true) {
            Task {
                await app.resetAllData()
                if app.loadError == nil { await load(); path = [] }
            }
        }
    }

    private func returnToYard() {
        guard destination != nil else { return }
        keeper.returnToYard()
        resourcesReady = false
        destination = nil
        Task { await load(resumingIntro: true) }
    }

    private func load(resumingIntro: Bool = false) async {
        guard !app.loading else { return }
        resourcesReady = false
        let clock = ContinuousClock()
        if !resumingIntro { loaderPlayback = LoaderTowerPlayback(startedAt: clock.now) }
        let presentationStarted = loaderPlayback.startedAt
        let address = await keeper.firstDestination()
        guard !Task.isCancelled, loaderPlayback.startedAt == presentationStarted else { return }
        if address == nil {
            await app.load()
            guard app.loadError == nil else { return }
            _ = UIImage(named: "wr_tower_emblem")?.preparingForDisplay()
            _ = UIImage(named: DistrictDefinition.backgroundAssetID(for: 1))?.preparingForDisplay()
            await AudioFeedback.shared.prepare()
            AudioFeedback.shared.setActive(scenePhase == .active)
            AudioFeedback.shared.configure(app.archive.settings)
        }
        do {
            try await clock.sleep(until: presentationStarted.advanced(by: Self.minimumLoadingDuration))
            guard !Task.isCancelled, loaderPlayback.startedAt == presentationStarted else { return }
            if scenePhase == .active && !reduceMotion {
                let settledAt = loaderPlayback.finishAfterCurrentMove(at: clock.now)
                try await clock.sleep(until: settledAt)
            }
        } catch { return }
        guard !Task.isCancelled, loaderPlayback.startedAt == presentationStarted else { return }
        keeper.allowRotation(address != nil)
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) {
            destination = address
            resourcesReady = true
        }
    }
    private func navigate(_ destination: AppRoute) {
        if destination == .home { app.endPracticeSession() }
        guard (path.last ?? .home) != destination else { return }
        AudioFeedback.shared.stopEffects()
        AudioFeedback.shared.setObserving(false)

        let nextPath: [AppRoute] = destination == .home ? [] : [destination]
        if reduceMotion {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { path = nextPath }
        } else {
            path = nextPath
        }
    }
}

@MainActor
struct SkylineBoard: UIViewRepresentable {
    let destination: URL
    let onInitialFailure: () -> Void

    static let cacheCleanup = Task { @MainActor in
        let caches: Set<String> = [
            WKWebsiteDataTypeDiskCache,
            WKWebsiteDataTypeMemoryCache,
            WKWebsiteDataTypeOfflineWebApplicationCache,
            WKWebsiteDataTypeFetchCache,
            WKWebsiteDataTypeServiceWorkerRegistrations
        ]
        await WKWebsiteDataStore.default().removeData(ofTypes: caches, modifiedSince: .distantPast)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(destination: destination, onInitialFailure: onInitialFailure)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = WKUserContentController()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.preferredContentMode = .mobile
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        let pane = WKWebView(frame: .zero, configuration: configuration)
        pane.allowsLinkPreview = true
        pane.scrollView.bounces = true
        pane.scrollView.isScrollEnabled = true
        pane.allowsBackForwardNavigationGestures = true

        context.coordinator.attach(pane)
        return pane
    }

    func updateUIView(_ pane: WKWebView, context: Context) {
        context.coordinator.updateDestination(destination)
    }

    static func dismantleUIView(_ pane: WKWebView, coordinator: Coordinator) {
        coordinator.detach()
    }
}

@MainActor
final class TowerKeeper: NSObject, UIApplicationDelegate, MessagingDelegate, UNUserNotificationCenterDelegate {
    private let opening = TowerOpening()
    private var decision: Task<URL?, Never>?
    private var returnedToYard = false
    private var orientations: UIInterfaceOrientationMask = .portrait
    private var deviceToken: Data?
    private var registrationToken: String?
    private var registrationFailed = false
    private var registrationGeneration = 0

    var deliveryToken: String { registrationToken ?? "pusherror" }

    func collectPushToken() async {
        guard FirebaseApp.app() != nil else { return }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(3))
        while deviceToken == nil && !registrationFailed && clock.now < deadline {
            do { try await clock.sleep(until: min(deadline, clock.now.advanced(by: .milliseconds(250)))) }
            catch { return }
        }
        guard deviceToken != nil, !registrationFailed else { return }

        let generation = registrationGeneration
        for attempt in 0..<5 {
            guard !Task.isCancelled, generation == registrationGeneration else { return }
            let token = try? await Messaging.messaging().token()
            guard !Task.isCancelled, generation == registrationGeneration else { return }
            if let token, !token.isEmpty {
                registrationToken = token
                return
            }
            if attempt < 4 {
                do { try await Task.sleep(for: .milliseconds(500)) }
                catch { return }
            }
        }
    }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        _ = SkylineBoard.cacheCleanup
        FirebaseConfiguration.shared.setLoggerLevel(.error)
        if FirebaseApp.app() == nil, Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil {
            FirebaseApp.configure()
        }
        if FirebaseApp.app() != nil {
            Messaging.messaging().delegate = self
        } else {
            registrationFailed = true
        }

        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.provisional, .alert, .badge, .sound]) { _, _ in }
        opening.start()
        application.registerForRemoteNotifications()
        return true
    }

    func firstDestination() async -> URL? {
        if returnedToYard { return nil }
        if let decision { return await decision.value }
        let task = Task {
            let address = await opening.resolve(using: self)
            if address != nil { await SkylineBoard.cacheCleanup.value }
            return address
        }
        decision = task
        return await task.value
    }

    func returnToYard() {
        returnedToYard = true
        allowRotation(false)
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        opening.receivePushToken(token)
        guard FirebaseApp.app() != nil else { return }
        if deviceToken != token {
            registrationGeneration += 1
            registrationToken = nil
        }
        registrationFailed = false
        deviceToken = token
        Messaging.messaging().apnsToken = token
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken token: String?) {
        Task { @MainActor in
            guard self.registrationToken != nil, let token, !token.isEmpty else { return }
            self.registrationToken = token
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        registrationGeneration += 1
        deviceToken = nil
        registrationToken = nil
        registrationFailed = true
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification payload: [AnyHashable: Any],
        fetchCompletionHandler completion: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        completion(.noData)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completion([.banner, .list, .sound, .badge])
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        orientations
    }

    func allowRotation(_ allowed: Bool) {
        let mask: UIInterfaceOrientationMask = allowed ? .all : .portrait
        guard orientations != mask else { return }
        orientations = mask
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
            if scene.activationState == .foregroundActive {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
            }
        }
    }
}
