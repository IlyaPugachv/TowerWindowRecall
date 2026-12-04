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
            let compact = proxy.size.height < 760 || typeSize.isAccessibilitySize
            VStack(spacing: compact ? 4 : 10) {
                pageNavigation
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear.frame(height: 0)
                                .id("lesson-top")
                                .accessibilityHidden(true)
                            lessonContent(compact: compact)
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
            .padding(.horizontal, compact ? 18 : 24)
            .padding(.top, 4)
            .padding(.bottom, 8)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .background {
            SceneBackground(district: 1, paused: page != 0 || scenePhase != .active || reduceMotion)
        }
        .foregroundStyle(Palette.navy)
    }

    private var pageNavigation: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if page == 0 {
                    Color.clear.frame(width: 70, height: 44).accessibilityHidden(true)
                } else {
                    Button { changePage(page - 1) } label: {
                        Label("Back", systemImage: "chevron.left")
                            .frame(minWidth: 70, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                }
                Spacer(minLength: 0)
                Text("\(page + 1) / \(lessons.count)")
                    .font(.yardDisplay(.headline).monospacedDigit())
                    .foregroundStyle(Palette.gold)
                    .accessibilityLabel("Introduction, page \(page + 1) of \(lessons.count)")
                Spacer(minLength: 0)
                Button { finish() } label: {
                    Text(replay ? "Close" : "Skip")
                        .frame(minWidth: 70, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
            }
            .font(.yardBody(.subheadline).weight(.semibold))
            .buttonStyle(.plain)
            .foregroundStyle(Palette.cream)

            HStack(spacing: 4) {
                ForEach(lessons.indices, id: \.self) { index in
                    Capsule()
                        .fill(index <= page ? Palette.gold : Palette.cream.opacity(0.28))
                        .frame(height: 4)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        .background(Palette.navy, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.sky.opacity(0.6), lineWidth: 1.5)
                .allowsHitTesting(false)
        }
    }

    private func lessonContent(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 9 : 14) {
            lessonHeading(compact: compact)

            switch page {
            case 0:
                ConstructionVignette(animate: scenePhase == .active && !reduceMotion)
                    .frame(height: compact ? 210 : 300)
            case 1:
                lessonSheet(compact) {
                    FacadeBoard(pattern: Pattern(rule: .recall, grid: .small, targetCells: [3, 11]),
                                presentation: .original)
                        .frame(height: compact ? 237 : 276)
                }
            case 2:
                lessonSheet(compact) {
                    SequenceRoutePreview(compact: compact)
                        .frame(height: compact ? 220 : 276)
                }
            case 3:
                lessonSheet(compact) {
                    FocusWorkedExample(compact: compact)
                }
            default:
                closingLesson(compact: compact)
            }

            if let message = app.message {
                Text(message).font(.yardBody(.caption))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .arcadePanel()
            }
        }
        .id(page)
        .transition(lessonTransition)
    }

    private func lessonHeading(compact: Bool) -> some View {
        let lesson = lessons[page]
        return VStack(alignment: .leading, spacing: 6) {
            Text(lesson.title)
                .font(.yardDisplay(compact ? .title : .largeTitle))
                .accessibilityAddTraits(.isHeader)
            Text(lesson.instructions)
                .font(.yardBody(compact ? .callout : .body))
                .lineSpacing(2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, compact ? 14 : 18)
        .padding(.vertical, compact ? 9 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .arcadePanel()
    }

    private func lessonSheet<Content: View>(_ compact: Bool, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(compact ? 12 : 16)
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
                                  sound: false, usesGoldArtwork: true) {
            if isLastPage { finish() } else { changePage(page + 1) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .disabled(finished)
        .padding(.top, 6)
    }

    private func closingLesson(compact: Bool) -> some View {
        lessonSheet(compact) {
            VStack(alignment: .leading, spacing: 12) {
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

                VStack(alignment: .leading, spacing: 8) {
                    Label("Campaign · 30 levels", systemImage: "building.2.fill")
                    Label("Practice · Choose a rule and learn at your own pace", systemImage: "slider.horizontal.3")
                    Label("Endless · Unlocks after Level 6", systemImage: "lock.fill")
                }
                .font(.yardBody(.callout))
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func changePage(_ next: Int) {
        guard !finished, scenePhase == .active, lessons.indices.contains(next), next != page else { return }
        pageDirection = next > page ? 1 : -1
        AudioFeedback.shared.play(.uiTap)
        withAnimation(reduceMotion ? .linear(duration: 0.12) : .easeInOut(duration: 0.32)) { page = next }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        AudioFeedback.shared.play(.uiTap)
        if replay { onComplete(); return }
        app.finishRivetStep(.welcome)
        Task {
            await app.finishOnboarding()
            if app.archive.onboardingCompleted { onComplete() }
            else { finished = false }
        }
    }
}
