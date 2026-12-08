import AdjustSdk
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
    private var registration: Task<Void, Never>?
    private(set) var deliveryToken: String?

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
            deliveryToken = "pusherror"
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
        Adjust.setPushToken(token)
        guard FirebaseApp.app() != nil else { return }
        guard token != deviceToken || deliveryToken == "pusherror" else { return }
        deviceToken = token
        Messaging.messaging().apnsToken = token
        confirmDeliveryToken()
    }

    private func confirmDeliveryToken() {
        registration?.cancel()
        deliveryToken = nil
        registration = Task {
            for attempt in 0..<4 {
                guard !Task.isCancelled else { return }
                // The launch request uses an FCM registration token.
                let token = try? await Messaging.messaging().token()
                guard !Task.isCancelled else { return }
                if let token, !token.isEmpty {
                    deliveryToken = token
                    return
                }
                if attempt < 3 {
                    do { try await Task.sleep(for: .milliseconds(500)) }
                    catch { return }
                }
            }
            deliveryToken = "pusherror"
        }
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken token: String?) {
        Task { @MainActor in
            guard self.deviceToken != nil, let current = self.deliveryToken, current != token else { return }
            // Re-read against the current APNs registration instead of accepting a stale callback.
            self.confirmDeliveryToken()
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        registration?.cancel()
        deviceToken = nil
        deliveryToken = "pusherror"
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
        let mask: UIInterfaceOrientationMask = allowed ? .allButUpsideDown : .portrait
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
