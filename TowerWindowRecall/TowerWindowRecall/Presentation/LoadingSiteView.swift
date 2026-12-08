import SwiftUI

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
        // The illustration's lit quay runs across this height of the full-bleed artwork.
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
