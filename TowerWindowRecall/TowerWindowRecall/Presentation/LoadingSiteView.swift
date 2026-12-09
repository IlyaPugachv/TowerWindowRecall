import Foundation
import SwiftUI
import UIKit
import WebKit

struct SiteIntroLayout {
    static let maximumWidth: CGFloat = 480
    let height: CGFloat
    let largeText: Bool

    var compact: Bool { largeText || height < 720 }
    var sideInset: CGFloat { compact ? 18 : 24 }
    var topInset: CGFloat { 8 }
    var bottomInset: CGFloat { 12 }
    var spacing: CGFloat { compact ? 10 : 14 }
    var controlSpacing: CGFloat { compact ? 6 : 8 }
    var cardInset: CGFloat { compact ? 14 : 18 }
    var stageHeight: CGFloat { min(318, max(246, height * 0.40)) }
}

extension View {
    func siteIntroRail() -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return background {
            shape.fill(Palette.panel)
                .overlay {
                    shape.strokeBorder(Palette.sky.opacity(0.65), lineWidth: 1.5)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

struct LoadingSiteView: View {
    private static let harborAsset = "wr_loading_harbor"
    let error: String?
    let allowsReset: Bool
    @Binding var playback: LoaderTowerPlayback
    let preparingGuide: Bool
    let onRetry: () -> Void
    let onReset: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { geometry in
            let layout = SiteIntroLayout(height: geometry.size.height, largeText: typeSize.isAccessibilitySize)
            if let error {
                ScrollView {
                    VStack(spacing: layout.spacing) {
                        wordmark
                            .frame(maxWidth: 300, maxHeight: 125)
                            .padding(.vertical, 16)
                        errorPanel(error)
                    }
                    .padding(.horizontal, layout.sideInset)
                    .padding(.top, layout.topInset)
                    .padding(.bottom, layout.bottomInset)
                    .frame(maxWidth: SiteIntroLayout.maximumWidth)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
            } else {
                loadingScene(in: geometry, layout: layout)
            }
        }
        .background { backdrop }
        .foregroundStyle(Palette.cream)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .statusBarHidden(true)
    }

    private func loadingScene(in geometry: GeometryProxy, layout: SiteIntroLayout) -> some View {
        let size = geometry.size
        let midpoint = size.width / 2
        let availableWidth = max(0, min(360, size.width - layout.sideInset * 2))
        let design = LoaderTowerView.designSize
        let fullHeight = size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom
        let stageBottom = fullHeight * 0.805 - geometry.safeAreaInsets.top
        let titleWidth = min(320, min(availableWidth * 0.94, size.height * 0.48))
        let titleHeight = titleWidth * 0.4
        let gap = min(30, max(12, size.height * 0.035))
        let stageHeightBudget = max(0, stageBottom - layout.topInset - titleHeight - gap)
        let stageHeight = min(availableWidth * design.height / design.width, size.height * 0.58, stageHeightBudget)
        let stageWidth = stageHeight * design.width / design.height
        let titleTop = max(layout.topInset, stageBottom - stageHeight - gap - titleHeight)

        return ZStack {
            wordmark
                .frame(width: titleWidth, height: titleHeight)
                .position(x: midpoint, y: titleTop + titleHeight / 2)

            LoaderTowerView(playback: $playback, animate: scenePhase == .active)
                .frame(width: stageWidth, height: stageHeight)
                .position(x: midpoint, y: stageBottom - stageHeight / 2)

            if preparingGuide {
                GuideLoadingLabel(title: "Preparing daily guide")
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Palette.night.opacity(0.9), in: Capsule())
                    .frame(width: availableWidth)
                    .position(x: midpoint, y: (stageBottom + size.height) / 2)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(preparingGuide ? "Preparing daily guide" : "Loading Tower Window Recall")
    }

    private var wordmark: some View {
        Image("wr_loading_wordmark")
            .resizable()
            .scaledToFit()
            .accessibilityLabel("Tower Window Recall")
            .accessibilityAddTraits(.isHeader)
    }

    private var backdrop: some View {
        GeometryReader { geometry in
            Image(decorative: Self.harborAsset)
                .resizable()
                .scaledToFill()
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
        .background(Palette.night)
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func errorPanel(_ message: String) -> some View {
        ConstructionPanel {
            VStack(spacing: 12) {
                Text(message).font(.yardBody(.subheadline)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                ConstructionButton("Try Again", action: onRetry)
                if allowsReset {
                    ConstructionButton("Reset Local Data", secondary: true, action: onReset)
                }
            }
        }
    }
}

struct GuideLoadingLabel: View {
    let title: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        HStack(spacing: 0) {
            Text(title)
            TimelineView(.animation(minimumInterval: 0.4, paused: reduceMotion || scenePhase != .active)) { context in
                let count = reduceMotion ? 3 : Int(context.date.timeIntervalSinceReferenceDate / 0.4) % 3 + 1
                Text("...").hidden().overlay(alignment: .leading) {
                    Text(String(repeating: ".", count: count))
                }
            }
            .foregroundStyle(Palette.gold)
            .accessibilityHidden(true)
        }
        .font(.yardBody(.headline))
        .foregroundStyle(Palette.cream)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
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
        private var attemptedProcessRecovery = false
        private var firstPageTimeout: Task<Void, Never>?
        private let onLoadFailure: () -> Void

        init(destination: URL, onLoadFailure: @escaping () -> Void) {
            self.destination = destination
            self.onLoadFailure = onLoadFailure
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
            attemptedProcessRecovery = false
            loadPage(address, in: pane)
        }

        private func loadPage(_ address: URL, in pane: WKWebView) {
            firstPageTimeout?.cancel()
            awaitingFirstPage = true
            firstPageTimeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(15)) }
                catch { return }
                self?.finishFirstPage(failed: true)
            }
            if pane.load(URLRequest(url: address)) == nil {
                finishFirstPage(failed: true)
            }
        }

        private func finishFirstPage(failed: Bool) {
            guard awaitingFirstPage else { return }
            awaitingFirstPage = false
            firstPageTimeout?.cancel()
            firstPageTimeout = nil
            if failed { onLoadFailure() }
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
            if webView === popup {
                removePopup()
                return
            }
            guard webView === pane else { return }
            guard isUserAgentReady else {
                finishUserAgentPreparation(base: nil)
                return
            }
            if awaitingFirstPage {
                finishFirstPage(failed: true)
                return
            }
            guard !attemptedProcessRecovery else {
                onLoadFailure()
                return
            }

            attemptedProcessRecovery = true
            removePopup()
            // Start a GET so recovery does not replay a submitted form.
            let address = webView.url.flatMap { url in
                ["http", "https"].contains(url.scheme?.lowercased() ?? "") ? url : nil
            } ?? destination
            loadPage(address, in: webView)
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
