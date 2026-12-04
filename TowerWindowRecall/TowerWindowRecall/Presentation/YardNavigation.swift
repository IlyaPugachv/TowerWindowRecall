import SwiftUI
import UIKit

/// Travels with the screen, with no separate navigation-bar appearance animation.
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

/// Keeps UIKit's interactive edge swipe when the main stack's bar is hidden.
/// Installed once in the persistent root, so pushes never replace its delegate.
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
