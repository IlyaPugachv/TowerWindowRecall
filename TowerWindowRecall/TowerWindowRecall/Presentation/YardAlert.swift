import SwiftUI
import UIKit
import WebKit

struct YardAlert {
    let id = UUID()
    let title: String
    let message: String
    let symbol: String
    let confirmTitle: String
    var cancelTitle: String? = nil
    var isDestructive = false
    var confirm: @MainActor () -> Void = {}
}

struct PresentYardAlertAction {
    var alert: Binding<YardAlert?>? = nil

    @MainActor func callAsFunction(_ next: YardAlert) {
        guard let alert, alert.wrappedValue == nil else { return }
        alert.wrappedValue = next
    }

    @MainActor func confirmReplacingRound(_ draft: RoundDraft?, perform: @escaping @MainActor () -> Void) {
        guard draft != nil else { perform(); return }
        self(YardAlert(title: "Replace unfinished round?",
                       message: "Starting a new round will replace your unfinished one. Completed progress will be kept.",
                       symbol: "arrow.triangle.2.circlepath", confirmTitle: "Start New Round",
                       cancelTitle: "Cancel", isDestructive: true, confirm: perform))
    }
}

extension EnvironmentValues {
    @Entry var presentYardAlert = PresentYardAlertAction()
    @Entry var isYardAlertPresented = false
}

extension View {
    func yardAlertHost(_ alert: Binding<YardAlert?>) -> some View {
        modifier(YardAlertHost(alert: alert))
    }
}

private struct YardAlertHost: ViewModifier {
    @Binding var alert: YardAlert?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isPresented = alert != nil
        content
            .environment(\.presentYardAlert, PresentYardAlertAction(alert: $alert))
            .environment(\.isYardAlertPresented, isPresented)
            .allowsHitTesting(!isPresented)
            .accessibilityHidden(isPresented)
            .overlay {
                ZStack {
                    if scenePhase == .active, let alert {
                        YardAlertView(alert: alert,
                                      onConfirm: { dismiss(confirmed: true) },
                                      onCancel: { dismiss(confirmed: false) })
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isPresented)
            }
            .onChange(of: alert?.id) { _, _ in
                guard scenePhase == .active, let alert else { return }
                AudioFeedback.shared.haptic(alert.isDestructive ? .warning : .alert)
            }
    }

    private func dismiss(confirmed: Bool) {
        guard let alert else { return }
        self.alert = nil
        if confirmed { alert.confirm() }
    }
}

private struct YardAlertView: View {
    let alert: YardAlert
    let onConfirm: @MainActor () -> Void
    let onCancel: @MainActor () -> Void
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.65)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            ViewThatFits(in: .vertical) {
                card.fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    card.padding(.bottom, 6)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .frame(maxWidth: 380)
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            AudioFeedback.shared.buttonTap(sound: false)
            onCancel()
        }
        .onAppear { titleFocused = true }
    }

    private var card: some View {
        let accent = alert.isDestructive ? Palette.clay : Palette.gold
        return VStack(spacing: 16) {
            Image(systemName: alert.symbol)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 50, height: 50)
                .background(accent.opacity(0.13), in: Circle())
                .overlay { Circle().strokeBorder(accent.opacity(0.6), lineWidth: 1) }
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text(alert.title)
                    .font(.yardDisplay(.title2))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                Text(alert.message)
                    .font(.yardBody(.body))
                    .lineSpacing(2)
            }
            .foregroundStyle(Palette.cream)
            .multilineTextAlignment(.center)

            VStack(spacing: 8) {
                button(alert.confirmTitle, role: alert.isDestructive ? .destructive : nil, action: onConfirm)
                if let cancelTitle = alert.cancelTitle {
                    button(cancelTitle, role: .cancel, action: onCancel)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .arcadePanel(radius: 18)
    }

    private func button(_ title: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) -> some View {
        Button(role: role) {
            AudioFeedback.shared.buttonTap()
            action()
        } label: {
            Text(title)
                .font(.yardDisplay(.title3))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(ConstructionButtonStyle(secondary: role == .cancel, destructive: role == .destructive))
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
