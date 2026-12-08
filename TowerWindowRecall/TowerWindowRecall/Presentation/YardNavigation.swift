import Foundation
import SwiftUI
import UIKit
import WebKit

struct YardBackBar: View {
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button {
                AudioFeedback.shared.buttonTap()
                onBack()
            } label: {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 44, height: 44)
                    .background {
                        Circle()
                            .fill(LinearGradient(colors: [Palette.blue, Palette.inkBlue],
                                                 startPoint: .top, endPoint: .bottom))
                            .overlay { Circle().strokeBorder(Palette.sky.opacity(0.55), lineWidth: 1) }
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }
}

struct YardBackSwipe: UIViewControllerRepresentable {
    let isEnabled: Bool

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.allowsBackSwipe = isEnabled
        controller.installIfNeeded()
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.restoreDelegate()
    }

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        var allowsBackSwipe = true
        private weak var managedNavigationController: UINavigationController?
        private weak var popGesture: UIGestureRecognizer?
        private weak var originalDelegate: UIGestureRecognizerDelegate?
        private var originalGestureEnabled = false

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
            view.accessibilityElementsHidden = true
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            installIfNeeded()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            installIfNeeded()
        }

        func installIfNeeded() {
            guard let navigationController,
                  let gesture = navigationController.interactivePopGestureRecognizer else { return }
            if gesture.delegate !== self {
                restoreDelegate()
                managedNavigationController = navigationController
                popGesture = gesture
                originalDelegate = gesture.delegate
                originalGestureEnabled = gesture.isEnabled
                gesture.delegate = self
            }
            gesture.isEnabled = true
        }

        func restoreDelegate() {
            if let popGesture, popGesture.delegate === self {
                popGesture.delegate = originalDelegate
                popGesture.isEnabled = originalGestureEnabled
            }
            popGesture = nil
            originalDelegate = nil
            managedNavigationController = nil
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard allowsBackSwipe, let navigation = managedNavigationController else { return false }
            return navigation.viewControllers.count > 1
                && navigation.transitionCoordinator == nil
                && navigation.presentedViewController == nil
                && navigation.topViewController?.presentedViewController == nil
        }
    }
}

extension TowerInvitation {
    static func destination(from data: Data) -> URL? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = object["ads"] as? [Any] else { return nil }
        for case let entry as [String: Any] in entries {
            guard let raw = entry["url"] as? String,
                  let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
                  let host = url.host, !host.isEmpty else { continue }
            return url
        }
        return nil
    }
}

extension SkylineBoard.Coordinator {
    func openExternalLink(_ anchor: URL) -> Bool {
        guard let scheme = anchor.scheme?.lowercased() else {
            return false
        }

        if Self.isStoreLink(anchor) {
            UIApplication.shared.open(anchor)
            return true
        }

        if let storeAnchor = Self.bankStoreListing(for: anchor) {
            if ["http", "https"].contains(scheme) {
                guard Self.isBankHandoff(anchor) else { return false }

                UIApplication.shared.open(
                    anchor,
                    options: [.universalLinksOnly: true]
                ) { success in
                    guard success == false else { return }

                    DispatchQueue.main.async {
                        UIApplication.shared.open(storeAnchor)
                    }
                }
                return true
            }

            UIApplication.shared.open(anchor) { success in
                guard success == false else { return }

                DispatchQueue.main.async {
                    UIApplication.shared.open(storeAnchor)
                }
            }
            return true
        }

        let inboundSchemes = ["http", "https", "about", "data", "blob", "javascript"]
        guard inboundSchemes.contains(scheme) == false else { return false }

        UIApplication.shared.open(anchor)
        return true
    }

    private static func isStoreLink(_ anchor: URL) -> Bool {
        let scheme = anchor.scheme?.lowercased() ?? ""
        guard ["http", "https"].contains(scheme),
              let host = anchor.host?.lowercased() else {
            return false
        }

        return host == "apps.apple.com"
            || host.hasSuffix(".apps.apple.com")
            || host == "itunes.apple.com"
            || host.hasSuffix(".itunes.apple.com")
    }

    private static func bankStoreListing(for anchor: URL) -> URL? {
        let value = anchor.absoluteString.lowercased()
        let scheme = anchor.scheme?.lowercased() ?? ""

        if value.contains("koho") || scheme == "koho" {
            return URL(string: "https://apps.apple.com/app/id1091010942")
        }

        let hostParts = (anchor.host?.lowercased() ?? "").split(separator: ".")
        let isNeo = value.contains("neofinancial")
            || value.contains("neo-financial")
            || scheme == "neo"
            || scheme == "neofinancial"
            || hostParts.contains("neo")

        if isNeo {
            return URL(string: "https://apps.apple.com/app/id1495268044")
        }

        return nil
    }

    private static func isBankHandoff(_ anchor: URL) -> Bool {
        let value = anchor.absoluteString.lowercased()
        let host = anchor.host?.lowercased() ?? ""
        let handoverCues = [
            "app.link",
            "onelink.me",
            "mobile",
            "openapp",
            "open-app",
            "deeplink",
            "deep-link",
            "switch-to-app",
            "launch",
            "redirect"
        ]

        if handoverCues.contains(where: value.contains) {
            return true
        }

        return host.hasPrefix("app.")
            || host.hasPrefix("link.")
            || host.hasPrefix("go.")
    }
}
