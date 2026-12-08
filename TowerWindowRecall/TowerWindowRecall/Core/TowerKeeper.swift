import FirebaseCore
import FirebaseMessaging
import Foundation
import UIKit
import UserNotifications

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

        // Only accept a direct FCM result for the current APNs registration.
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
        // Keep one decision for the process, including scene reconnections and storage retries.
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
