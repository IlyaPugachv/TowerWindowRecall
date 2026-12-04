import SwiftUI

/// A repeating construction vignette, not a measure of loading progress.
struct LoadingSiteView: View {
    let error: String?
    let allowsReset: Bool
    let onRetry: () -> Void
    let onReset: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 680
            VStack(spacing: compact ? 10 : 14) {
                Spacer(minLength: 0)
                title
                LoadingTowerVignette(isAnimating: error == nil && !reduceMotion && scenePhase == .active)
                    .frame(height: min(370, geometry.size.height * (error == nil ? 0.43 : 0.22)))
                    .accessibilityHidden(true)
                if let error {
                    errorPanel(error)
                } else {
                    loadingIndicator
                }
                Spacer(minLength: 0)
                if error == nil {
                    Text("LOOK. REMEMBER. BUILD.")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .tracking(2.2)
                        .foregroundStyle(Palette.navy.opacity(0.75))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, compact ? 16 : 24)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background {
            SceneBackground(district: 1)
                .overlay {
                    LinearGradient(colors: [Palette.blue.opacity(0.1), .clear, Palette.cream.opacity(0.9)],
                                   startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                }
        }
        .foregroundStyle(Palette.navy)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .statusBarHidden(true)
    }

    private var title: some View {
        VStack(spacing: 0) {
            Text("TOWER")
                .font(.system(size: 53, weight: .black, design: .rounded))
                .tracking(1)
                .foregroundStyle(LinearGradient(colors: [Palette.cream, Palette.gold], startPoint: .top, endPoint: .bottom))
                .shadow(color: Palette.navy, radius: 0, x: 0, y: 4)
                .shadow(color: Palette.blue.opacity(0.5), radius: 14, y: 6)
            Text("WINDOW RECALL")
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .tracking(3)
                .foregroundStyle(Palette.cream)
                .padding(.horizontal, 20).padding(.vertical, 9)
                .background(Palette.navy, in: Capsule())
                .overlay(Capsule().strokeBorder(Palette.gold.opacity(0.8), lineWidth: 2))
                .rotationEffect(.degrees(-2))
        }
        .minimumScaleFactor(0.75)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tower Window Recall")
        .accessibilityAddTraits(.isHeader)
    }

    private var loadingIndicator: some View {
        VStack(spacing: 14) {
            TimelineView(.animation(minimumInterval: 1.0 / 30,
                                    paused: reduceMotion || scenePhase != .active)) { timeline in
                let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                HStack(spacing: 12) {
                    ForEach(0..<3) { index in
                        let glow = (sin(time * .pi * 2 / 1.8 - Double(index) * 1.1) + 1) / 2
                        RoundedRectangle(cornerRadius: 9)
                            .fill(LinearGradient(colors: [Palette.cream, Palette.gold],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 26, height: 34)
                            .overlay {
                                RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.navy, lineWidth: 3)
                            }
                            .overlay {
                                Rectangle().fill(Palette.navy).frame(width: 3)
                                Rectangle().fill(Palette.navy).frame(height: 3)
                            }
                            .shadow(color: Palette.gold.opacity(glow * 0.65), radius: 10)
                            .offset(y: reduceMotion ? 0 : -6 * glow)
                    }
                }
            }
            Text("Warming up the site…")
                .font(.system(.subheadline, design: .rounded, weight: .bold))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading Tower Window Recall")
    }

    private func errorPanel(_ message: String) -> some View {
        ConstructionPanel {
            VStack(spacing: 12) {
                Text(message).font(.subheadline).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                ConstructionButton("Try Again", action: onRetry)
                if allowsReset {
                    ConstructionButton("Reset Local Data", secondary: true, action: onReset)
                }
            }
        }
    }
}

private struct LoadingTowerVignette: View {
    let isAnimating: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isAnimating)) { timeline in
            let time = isAnimating ? timeline.date.timeIntervalSinceReferenceDate : 0
            let phase = time * .pi * 2 / 2.4
            GeometryReader { geometry in
                let side = min(geometry.size.width, geometry.size.height)
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Palette.cream.opacity(0.95), Palette.gold.opacity(0.32), .clear],
                                             center: .center, startRadius: 0, endRadius: side * 0.58))
                        .frame(width: side * 1.3, height: side * 1.3)
                    sunbeams(side: side)
                        .rotationEffect(.degrees(isAnimating ? time * 5 : 0))
                    Ellipse().fill(Palette.navy.opacity(0.15))
                        .frame(width: side * 0.65, height: 18)
                        .blur(radius: 7)
                        .scaleEffect(x: isAnimating ? 1 - sin(phase) * 0.06 : 1)
                        .offset(y: side * 0.43)
                    Image("wr_onboarding_build")
                        .resizable().scaledToFit()
                        .frame(width: side * 1.08, height: side * 1.08)
                        .shadow(color: Palette.blue.opacity(0.22), radius: 12, y: 14)
                        .offset(y: isAnimating ? sin(phase) * 7 : 0)
                        .rotationEffect(.degrees(isAnimating ? sin(phase) * 1.2 : 0))
                    ForEach(0..<3) { index in
                        let angle = Double(index) * .pi * 2 / 3 + .pi / 6
                        Image("wr_ui_star").resizable().scaledToFit()
                            .frame(width: index == 1 ? 32 : 23)
                            .rotationEffect(.degrees(isAnimating ? sin(phase + Double(index)) * 14 : 0))
                            .scaleEffect(isAnimating ? 0.92 + sin(phase + Double(index)) * 0.08 : 1)
                            .shadow(color: Palette.gold.opacity(0.6), radius: 9)
                            .offset(x: cos(angle) * side * 0.45,
                                    y: sin(angle) * side * 0.4 + (isAnimating ? cos(phase + Double(index)) * 6 : 0))
                    }
                }.frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .allowsHitTesting(false)
    }

    private func sunbeams(side: CGFloat) -> some View {
        ZStack {
            ForEach(0..<10) { index in
                UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 16,
                                       bottomTrailingRadius: 16, topTrailingRadius: 2)
                    .fill(LinearGradient(colors: [Palette.cream.opacity(0.32), .clear],
                                         startPoint: .bottom, endPoint: .top))
                    .frame(width: side * 0.13, height: side * 0.58)
                    .offset(y: -side * 0.27)
                    .rotationEffect(.degrees(Double(index) * 36))
            }
        }
    }
}
