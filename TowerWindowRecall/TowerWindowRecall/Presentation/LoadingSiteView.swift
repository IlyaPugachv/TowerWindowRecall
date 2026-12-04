import SwiftUI

/// The same illustrated site accompanies loading and the first introduction page.
struct LoadingSiteView: View {
    let error: String?
    let allowsReset: Bool
    let onRetry: () -> Void
    let onReset: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 680
            let needsScroll = error != nil && (compact || typeSize.isAccessibilitySize)
            if needsScroll {
                ScrollView {
                    loadingContent(height: geometry.size.height, compact: true)
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            } else {
                loadingContent(height: geometry.size.height, compact: compact)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .background {
            SceneBackground(district: 1, paused: error != nil || scenePhase != .active || reduceMotion)
        }
        .foregroundStyle(Palette.navy)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .statusBarHidden(true)
    }

    private func loadingContent(height: CGFloat, compact: Bool) -> some View {
        VStack(spacing: compact ? 12 : 18) {
            Spacer(minLength: 0)
            title
            ConstructionVignette(animate: error == nil && !reduceMotion && scenePhase == .active)
                .frame(height: min(370, height * (error == nil ? 0.43 : 0.22)))
            if let error {
                errorPanel(error)
            } else {
                loadingIndicator
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, compact ? 12 : 20)
        .frame(maxWidth: 480)
    }

    private var title: some View {
        Text("Tower Window Recall")
            .font(.yardDisplay(.largeTitle))
            .foregroundStyle(Palette.navy)
            .minimumScaleFactor(0.75)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 11)
            .arcadePanel()
            .accessibilityAddTraits(.isHeader)
    }

    private var loadingIndicator: some View {
        VStack(spacing: 8) {
            TimelineView(.animation(minimumInterval: 1.0 / 30,
                                    paused: reduceMotion || scenePhase != .active)) { frame in
                let time = frame.date.timeIntervalSinceReferenceDate
                HStack(spacing: 6) {
                    ForEach(0..<3) { index in
                        let wave = (cos(time * .pi - Double(index) * 0.8) + 1) / 2
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Palette.gold)
                            .frame(width: 11, height: 14)
                            .opacity(reduceMotion ? 1 : 0.45 + 0.55 * wave)
                            .offset(y: reduceMotion ? 0 : -2 * wave)
                    }
                }
            }
            Text("Warming up the site…")
                .font(.yardBody(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.cream)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Palette.navy, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.sky.opacity(0.7), lineWidth: 1.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading Tower Window Recall")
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

struct ConstructionVignette: View {
    let animate: Bool

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate)) { frame in
                let wave = animate ? sin(frame.date.timeIntervalSinceReferenceDate * .pi / 2.4) : 0
                Image(decorative: "wr_onboarding_build")
                    .resizable().scaledToFit()
                    .frame(width: side * 0.95, height: side * 0.95)
                    .shadow(color: Palette.navy.opacity(0.32), radius: 5, y: 4)
                    .rotationEffect(.degrees(wave * 0.45), anchor: .bottom)
                    .offset(y: wave * 2)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
