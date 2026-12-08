import SwiftUI
import UIKit
import WebKit

struct TowerGuideSheet: View {
    let onExit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var html: String?
    @State private var ready = false
    @State private var deadline: ContinuousClock.Instant?

    var body: some View {
        ZStack {
            if let html {
                TowerGuideDocument(html: html, onReady: {
                    guard !ready, let deadline else { return }
                    guard ContinuousClock().now < deadline else {
                        onExit()
                        return
                    }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { ready = true }
                }, onFailure: onExit)
                .ignoresSafeArea(.container)
                .allowsHitTesting(ready)
                .accessibilityHidden(!ready)
            }

            if !ready {
                ProgressView {
                    GuideLoadingLabel(title: html == nil ? "Loading daily guide" : "Opening daily guide")
                }
                    .tint(Palette.gold)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Palette.night.ignoresSafeArea())
                    .transition(.opacity)
                    .task(id: deadline) {
                        guard let deadline else { return }
                        do { try await ContinuousClock().sleep(until: deadline) }
                        catch { return }
                        if !Task.isCancelled, !ready { onExit() }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.night)
        .foregroundStyle(Palette.cream)
        .overlay(alignment: .topTrailing) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 44, height: 44)
                    .contentShape([.interaction, .accessibility], Rectangle())
            }
            .buttonStyle(ConstructionButtonStyle(secondary: true))
            .accessibilityLabel("Close guide")
            .padding(.top, 4)
            .padding(.trailing, 12)
        }
        .accessibilityAction(.escape) { close() }
        .task {
            guard html == nil else { return }
            let limit = ContinuousClock().now.advanced(by: .seconds(10))
            deadline = limit
            let page = await TowerGuidePublication.load()
            guard !Task.isCancelled else { return }
            guard let page, ContinuousClock().now < limit else {
                onExit()
                return
            }
            html = page
        }
    }

    private func close() {
        AudioFeedback.shared.buttonTap()
        onExit()
    }
}

private struct TowerGuideDocument: UIViewRepresentable {
    let html: String
    let onReady: () -> Void
    let onFailure: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onReady: onReady, onFailure: onFailure)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let page = WKWebView(frame: .zero, configuration: configuration)
        page.isOpaque = false
        page.backgroundColor = .clear
        page.underPageBackgroundColor = .clear
        page.scrollView.contentInsetAdjustmentBehavior = .never
        page.navigationDelegate = context.coordinator
        if page.loadHTMLString(html, baseURL: nil) == nil {
            Task { @MainActor in onFailure() }
        }
        return page
    }

    func updateUIView(_ page: WKWebView, context: Context) {}

    static func dismantleUIView(_ page: WKWebView, coordinator: Coordinator) {
        page.navigationDelegate = nil
        page.stopLoading()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onReady: () -> Void
        private let onFailure: () -> Void
        private var loaded = false

        init(onReady: @escaping () -> Void, onFailure: @escaping () -> Void) {
            self.onReady = onReady
            self.onFailure = onFailure
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            let localDocument = action.targetFrame?.isMainFrame == true
                && action.navigationType == .other && action.request.url?.absoluteString == "about:blank"
            decisionHandler(localDocument ? .allow : .cancel)
            if !loaded && !localDocument { onFailure() }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            loaded = true
            onReady()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            onFailure()
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            onFailure()
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            onFailure()
        }
    }
}
