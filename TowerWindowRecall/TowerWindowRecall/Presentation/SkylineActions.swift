import Foundation
import UIKit
import WebKit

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
        if ["itms-apps", "itms-appss", "itms-services"].contains(scheme) {
            return true
        }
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

extension SkylineBoard.Coordinator {
    private static func topController(from pane: WKWebView) -> UIViewController? {
        guard let window = pane.window else { return nil }
        var top = window.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        guard let top, !(top is UIAlertController), !top.isBeingDismissed, top.viewIfLoaded?.window != nil else {
            return nil
        }
        return top
    }

    @objc func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame _: WKFrameInfo,
        completionHandler: @escaping @MainActor () -> Void
    ) {
        guard let controller = Self.topController(from: webView) else {
            completionHandler()
            return
        }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        controller.present(alert, animated: true)
    }

    @objc func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame _: WKFrameInfo,
        completionHandler: @escaping @MainActor (Bool) -> Void
    ) {
        guard let controller = Self.topController(from: webView) else {
            completionHandler(false)
            return
        }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        controller.present(alert, animated: true)
    }

    @objc func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame _: WKFrameInfo,
        completionHandler: @escaping @MainActor (String?) -> Void
    ) {
        guard let controller = Self.topController(from: webView) else {
            completionHandler(nil)
            return
        }
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
            completionHandler(alert.textFields?.first?.text)
        })
        controller.present(alert, animated: true)
    }
}
