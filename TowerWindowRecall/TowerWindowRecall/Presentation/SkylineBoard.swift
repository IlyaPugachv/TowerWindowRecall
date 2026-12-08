import Foundation
import SwiftUI
import UIKit
import WebKit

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

extension SkylineBoard {
    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, UIGestureRecognizerDelegate {
        private weak var pane: WKWebView?
        private var popup: WKWebView?
        private weak var popupCloseButton: UIButton?
        private var destination: URL
        private var lastDestination: URL?
        private var isUserAgentReady = false
        private var preparation: WKNavigation?
        private var awaitingFirstPage = false
        private var firstPageTimeout: Task<Void, Never>?
        private let onInitialFailure: () -> Void

        init(destination: URL, onInitialFailure: @escaping () -> Void) {
            self.destination = destination
            self.onInitialFailure = onInitialFailure
        }

        func attach(_ pane: WKWebView) {
            self.pane = pane
            pane.navigationDelegate = self
            pane.uiDelegate = self
            if let blank = URL(string: "about:blank") {
                preparation = pane.load(URLRequest(url: blank))
            }
            if preparation == nil { finishUserAgentPreparation(base: nil) }
        }

        func detach() {
            finishFirstPage(failed: false)
            preparation = nil
            removePopup()
            pane?.navigationDelegate = nil
            pane?.uiDelegate = nil
            pane?.stopLoading()
            pane = nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard webView === pane else { return }
            guard navigation === preparation else {
                finishFirstPage(failed: false)
                return
            }
            guard !isUserAgentReady else { return }

            webView.evaluateJavaScript("navigator.userAgent") { [weak self] result, error in
                self?.finishUserAgentPreparation(base: error == nil ? result as? String : nil)
            }
        }

        private func finishUserAgentPreparation(base: String?) {
            guard !isUserAgentReady, let pane else { return }
            isUserAgentReady = true
            if let base, !base.isEmpty {
                pane.customUserAgent = Self.safariUserAgent(from: base)
            }
            updateDestination(destination)
        }

        private static func safariUserAgent(from base: String) -> String {
            guard base.contains("Version/") == false else { return base }

            var version = "\(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).0"
            if let match = base.range(of: #"OS (\d+)_(\d+)"#, options: .regularExpression) {
                version = base[match].dropFirst(3).replacingOccurrences(of: "_", with: ".")
            }

            var agent = base
            if let range = agent.range(of: " Mobile/") {
                agent.replaceSubrange(range, with: " Version/\(version) Mobile/")
            } else {
                agent += " Version/\(version)"
            }

            if agent.contains("Safari/") == false {
                agent += " Safari/604.1"
            }
            return agent
        }

        func updateDestination(_ address: URL) {
            destination = address
            guard isUserAgentReady, let pane, lastDestination != address else { return }
            lastDestination = address
            firstPageTimeout?.cancel()
            awaitingFirstPage = true
            firstPageTimeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(15)) }
                catch { return }
                self?.finishFirstPage(failed: true)
            }
            if pane.load(URLRequest(url: destination)) == nil {
                finishFirstPage(failed: true)
            }
        }

        private func finishFirstPage(failed: Bool) {
            guard awaitingFirstPage else { return }
            awaitingFirstPage = false
            firstPageTimeout?.cancel()
            firstPageTimeout = nil
            if failed { onInitialFailure() }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            guard webView === pane, awaitingFirstPage, firstPageTimeout == nil else { return }
            finishFirstPage(failed: false)
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            guard webView === pane, navigation !== preparation else { return }
            firstPageTimeout?.cancel()
            firstPageTimeout = nil
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void
        ) {
            guard awaitingFirstPage, webView === pane, navigationResponse.isForMainFrame,
                  let response = navigationResponse.response as? HTTPURLResponse,
                  response.statusCode >= 400 || [204, 205].contains(response.statusCode) else {
                decisionHandler(.allow)
                return
            }
            decisionHandler(.cancel)
            finishFirstPage(failed: true)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            guard let anchor = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            if openExternalLink(anchor) {
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            guard navigationAction.targetFrame == nil, let pane else { return nil }

            if let anchor = navigationAction.request.url,
               openExternalLink(anchor) {
                return nil
            }

            let popup = WKWebView(frame: pane.bounds, configuration: configuration)
            popup.navigationDelegate = self
            popup.uiDelegate = self
            popup.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            popup.backgroundColor = webView.backgroundColor
            popup.isOpaque = webView.isOpaque
            popup.allowsLinkPreview = true
            popup.scrollView.bounces = true
            popup.scrollView.isScrollEnabled = true
            popup.allowsBackForwardNavigationGestures = false
            popup.customUserAgent = nil
            installPopupCloseGesture(on: popup)

            removePopup()
            pane.addSubview(popup)
            self.popup = popup
            installCloseButton(on: pane)

            return popup
        }

        func webViewDidClose(_ webView: WKWebView) {
            guard webView === popup else { return }
            closePopup()
        }

        func webView(
            _ webView: WKWebView,
            requestMediaCapturePermissionFor origin: WKSecurityOrigin,
            initiatedByFrame frame: WKFrameInfo,
            type: WKMediaCaptureType,
            decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void
        ) {
            decisionHandler(type == .camera ? .grant : .deny)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handleFailure(webView, navigation: navigation, error: error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleFailure(webView, navigation: navigation, error: error)
        }

        private func handleFailure(_ webView: WKWebView, navigation: WKNavigation?, error: Error) {
            guard webView === pane else { return }
            if navigation === preparation {
                finishUserAgentPreparation(base: nil)
                return
            }
            guard (error as NSError).code != NSURLErrorCancelled else { return }
            finishFirstPage(failed: true)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            guard webView === pane else { return }
            if isUserAgentReady {
                finishFirstPage(failed: true)
            } else {
                finishUserAgentPreparation(base: nil)
            }
        }

        private func installPopupCloseGesture(on surface: WKWebView) {
            let gesture = UIScreenEdgePanGestureRecognizer(
                target: self,
                action: #selector(handlePopupCloseGesture(_:))
            )
            gesture.edges = .left
            gesture.cancelsTouchesInView = false
            gesture.delegate = self
            surface.addGestureRecognizer(gesture)
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let surface = gestureRecognizer.view as? WKWebView else {
                return false
            }

            return surface === popup
        }

        @objc private func handlePopupCloseGesture(_ gesture: UIScreenEdgePanGestureRecognizer) {
            guard let surface = gesture.view as? WKWebView,
                  surface === popup else {
                return
            }

            let translationX = max(0, gesture.translation(in: surface).x)
            let width = max(surface.bounds.width, 1)

            switch gesture.state {
            case .began, .changed:
                let progress = min(translationX / width, 1)
                surface.transform = CGAffineTransform(
                    translationX: min(translationX, width),
                    y: 0
                )
                surface.layer.shadowColor = UIColor.black.cgColor
                surface.layer.shadowOpacity = Float(0.18 * (1 - progress))
                surface.layer.shadowRadius = 10
                surface.layer.shadowOffset = CGSize(width: -4, height: 0)

            case .ended:
                let velocityX = gesture.velocity(in: surface).x
                let shouldTrigger = translationX > width * 0.25 || velocityX > 500

                if shouldTrigger, surface.canGoBack {
                    restorePopupPosition(surface)
                    surface.goBack()
                } else if shouldTrigger {
                    let remaining = max(width - translationX, 0)
                    let duration = min(
                        max(TimeInterval(remaining / max(velocityX, 900)), 0.12),
                        0.28
                    )

                    UIView.animate(
                        withDuration: duration,
                        delay: 0,
                        options: [.curveEaseOut, .allowUserInteraction]
                    ) {
                        surface.transform = CGAffineTransform(translationX: width, y: 0)
                    } completion: { [weak self, weak surface] _ in
                        guard let self,
                              let surface,
                              surface === self.popup else {
                            return
                        }

                        self.closePopup()
                    }
                } else {
                    restorePopupPosition(surface)
                }

            case .cancelled, .failed:
                restorePopupPosition(surface)

            default:
                break
            }
        }

        private func restorePopupPosition(_ surface: WKWebView) {
            UIView.animate(
                withDuration: 0.2,
                delay: 0,
                options: [.curveEaseOut, .allowUserInteraction]
            ) {
                surface.transform = .identity
            } completion: { _ in
                surface.layer.shadowOpacity = 0
            }
        }

        private func closePopup() {
            removePopup()
            recoverMainIfBlank()
        }

        private func removePopup() {
            popupCloseButton?.removeFromSuperview()
            popupCloseButton = nil
            popup?.navigationDelegate = nil
            popup?.uiDelegate = nil
            popup?.stopLoading()
            popup?.removeFromSuperview()
            popup = nil
        }

        private func recoverMainIfBlank() {
            guard let pane else { return }
            let current = pane.url?.absoluteString ?? ""
            let isBlank = current.isEmpty || current == "about:blank"
            if isBlank { pane.load(URLRequest(url: destination)) }
        }

        @objc private func closePopupTapped() {
            closePopup()
        }

        private func installCloseButton(on host: UIView) {
            let button = UIButton(type: .system)
            button.setTitle("✕", for: .normal)
            button.accessibilityLabel = "Close window"
            button.titleLabel?.font = .systemFont(ofSize: 18, weight: .bold)
            button.tintColor = .white
            button.backgroundColor = UIColor.black.withAlphaComponent(0.55)
            button.layer.cornerRadius = 18
            button.translatesAutoresizingMaskIntoConstraints = false
            button.addTarget(self, action: #selector(closePopupTapped), for: .touchUpInside)
            host.addSubview(button)
            NSLayoutConstraint.activate([
                button.widthAnchor.constraint(equalToConstant: 36),
                button.heightAnchor.constraint(equalToConstant: 36),
                button.topAnchor.constraint(equalTo: host.safeAreaLayoutGuide.topAnchor, constant: 10),
                button.trailingAnchor.constraint(equalTo: host.safeAreaLayoutGuide.trailingAnchor, constant: -14)
            ])
            popupCloseButton = button
        }
    }
}
