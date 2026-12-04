import SwiftUI

struct OnboardingView: View {
    var app: GameAppModel
    var replay = false
    var onComplete: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var page = 0
    @State private var pageDirection: CGFloat = 1
    @State private var finished = false

    private let lessons: [(title: String, instructions: String)] = [
        ("Tower Window Recall", "Study patterns in the windows and recreate them from memory. Each new level you clear adds a floor to your tower."),
        ("Remember the windows", "Memorize the lit windows. When they go dark, tap the same windows and then tap Check."),
        ("Follow the light", "Watch the windows light up, then tap them in the same order. A window can appear more than once. Tap Check when you finish the sequence."),
        ("Choose the right signals", "Remember where the gold circles appear. Ignore blue diamonds. When the signals disappear, select only the gold positions and tap Check."),
        ("Keep your tower standing", "Each campaign level starts with three stability segments. A mistake costs one segment. Clear the level to earn one star for each segment left."),
    ]

    var body: some View {
        GeometryReader { proxy in
            let layout = SiteIntroLayout(height: proxy.size.height, largeText: typeSize.isAccessibilitySize)
            VStack(spacing: layout.spacing) {
                pageNavigation(layout: layout)
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear.frame(height: 0)
                                .id("lesson-top")
                                .accessibilityHidden(true)
                            lessonContent(layout: layout)
                        }
                        .padding(.bottom, 5)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .simultaneousGesture(pageSwipe)
                    .onChange(of: page) { _, _ in
                        reader.scrollTo("lesson-top", anchor: .top)
                    }
                }
                pageActions
            }
            .padding(.horizontal, layout.sideInset)
            .padding(.top, layout.topInset)
            .padding(.bottom, layout.bottomInset)
            .frame(maxWidth: SiteIntroLayout.maximumWidth)
            .frame(maxWidth: .infinity)
        }
        .background {
            SceneBackground(paused: page != 0 || scenePhase != .active || reduceMotion,
                            artwork: "wr_onboarding_site")
        }
        .foregroundStyle(Palette.cream)
    }

    private func pageNavigation(layout: SiteIntroLayout) -> some View {
        VStack(spacing: layout.controlSpacing) {
            HStack(spacing: 8) {
                Group {
                    if page == 0 {
                        Color.clear
                            .frame(height: 44)
                            .accessibilityHidden(true)
                    } else {
                        Button { changePage(page - 1) } label: {
                            Label("Back", systemImage: "chevron.left")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)

                Text("\(page + 1) / \(lessons.count)")
                    .font(.yardDisplay(.headline).monospacedDigit())
                    .foregroundStyle(Palette.gold)
                    .fixedSize()
                    .accessibilityLabel("Introduction, page \(page + 1) of \(lessons.count)")

                Button { finish() } label: {
                    Text(replay ? "Close" : "Skip")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .frame(maxWidth: .infinity)
            }
            .font(.yardBody(.subheadline).weight(.semibold))
            .buttonStyle(.plain)
            .foregroundStyle(Palette.cream)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

            HStack(spacing: 4) {
                ForEach(lessons.indices, id: \.self) { index in
                    Capsule()
                        .fill(index <= page ? Palette.gold : Palette.cream.opacity(0.28))
                        .frame(height: 4)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, layout.cardInset)
        .padding(.bottom, layout.controlSpacing)
        .siteIntroRail()
    }

    private func lessonContent(layout: SiteIntroLayout) -> some View {
        VStack(alignment: .leading, spacing: layout.spacing) {
            lessonHeading(layout: layout)
            if page != 0 {
                lessonIllustration(layout: layout)
                    .frame(maxWidth: .infinity, minHeight: layout.stageHeight, alignment: .top)
            }

            if let message = app.message {
                lessonSheet(layout) {
                    Text(message).font(.yardBody(.caption))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .id(page)
        .transition(lessonTransition)
    }

    @ViewBuilder private func lessonIllustration(layout: SiteIntroLayout) -> some View {
        let boardHeight = layout.stageHeight - layout.cardInset * 2
        switch page {
        case 1:
            lessonSheet(layout) {
                FacadeBoard(pattern: Pattern(rule: .recall, grid: .small, targetCells: [3, 11]),
                            presentation: .original)
                    .frame(height: boardHeight)
            }
        case 2:
            lessonSheet(layout) {
                SequenceRoutePreview(compact: layout.compact)
                    .frame(height: boardHeight)
            }
        case 3:
            lessonSheet(layout) {
                FocusWorkedExample(compact: layout.compact)
                    .frame(minHeight: boardHeight)
            }
        default:
            closingLesson(layout: layout)
        }
    }

    private func lessonHeading(layout: SiteIntroLayout) -> some View {
        // Fit the tallest heading so the example starts on the same baseline on every page.
        ZStack(alignment: .topLeading) {
            ForEach(lessons.indices, id: \.self) { index in
                let lesson = lessons[index]
                VStack(alignment: .leading, spacing: layout.controlSpacing) {
                    Text(lesson.title)
                        .font(.yardDisplay(layout.compact ? .title : .largeTitle))
                        .accessibilityAddTraits(.isHeader)
                    Text(lesson.instructions)
                        .font(.yardBody(.body))
                        .lineSpacing(2)
                }
                .fixedSize(horizontal: false, vertical: true)
                .opacity(index == page ? 1 : 0)
                .accessibilityHidden(index != page)
            }
        }
        .padding(layout.cardInset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .arcadePanel()
    }

    private func lessonSheet<Content: View>(_ layout: SiteIntroLayout, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(layout.cardInset)
            .frame(maxWidth: .infinity)
            .arcadePanel()
    }

    private var lessonTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .offset(x: pageDirection * 32).combined(with: .opacity),
            removal: .offset(x: -pageDirection * 32).combined(with: .opacity)
        )
    }

    private var pageSwipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                let horizontal = value.translation.width
                let vertical = value.translation.height
                let projected = value.predictedEndTranslation.width
                guard abs(horizontal) > abs(vertical) * 1.3 else { return }
                let deliberateSwipe = abs(horizontal) >= 48
                let quickFlick = abs(horizontal) >= 20 && abs(projected) >= 120 && horizontal * projected > 0
                guard deliberateSwipe || quickFlick else { return }
                changePage(page + (horizontal < 0 ? 1 : -1))
            }
    }

    private var pageActions: some View {
        let isLastPage = page == lessons.count - 1
        let title = isLastPage ? (replay ? "Done" : "Start Building") : "Next"
        return ConstructionButton(title, systemImage: isLastPage && !replay ? "building.2.fill" : nil,
                                  sound: false, haptic: false, usesGoldArtwork: true) {
            if isLastPage { finish() } else { changePage(page + 1) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .disabled(finished)
    }

    private func closingLesson(layout: SiteIntroLayout) -> some View {
        lessonSheet(layout) {
            VStack(alignment: .leading, spacing: layout.spacing) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Stability").accessibilityHidden(true)
                        StabilityMeter(value: 3).frame(height: 24)
                    }
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 5) {
                        Text("Stars").accessibilityHidden(true)
                        StarsView(count: 3)
                    }
                }
                .font(.yardBody(.headline))

                Text("If you lose all three segments, rebuild the level. Floors you already completed stay in your tower.")
                    .font(.yardBody(.body))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                VStack(alignment: .leading, spacing: layout.controlSpacing) {
                    Label("Campaign · 30 levels", systemImage: "building.2.fill")
                    Label("Practice · Choose a rule and learn at your own pace", systemImage: "slider.horizontal.3")
                    Label("Endless · Unlocks after Level 6", systemImage: "lock.fill")
                }
                .font(.yardBody(.callout))
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: layout.stageHeight - layout.cardInset * 2, alignment: .topLeading)
        }
    }

    private func changePage(_ next: Int) {
        guard !finished, scenePhase == .active, lessons.indices.contains(next), next != page else { return }
        pageDirection = next > page ? 1 : -1
        AudioFeedback.shared.buttonTap()
        withAnimation(reduceMotion ? .linear(duration: 0.12) : .easeInOut(duration: 0.32)) { page = next }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        AudioFeedback.shared.buttonTap()
        if replay { onComplete(); return }
        app.finishRivetStep(.welcome)
        Task {
            await app.finishOnboarding()
            if app.archive.onboardingCompleted { onComplete() }
            else { finished = false }
        }
    }
}
