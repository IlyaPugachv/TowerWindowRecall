import SwiftUI
import UIKit

/// Tutorial answers live only in this view. They never reach the progress store.
struct OnboardingView: View {
    var app: GameAppModel
    var replay = false
    var onComplete: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var copyScale: CGFloat = 1
    @State private var page = 0
    @State private var pageDirection: CGFloat = 1
    @State private var phase: TutorialPhase = .ready
    @State private var answer: [Int] = []
    @State private var signal: Int?
    @State private var step = 0
    @State private var generation = UUID()
    @State private var studyTask: Task<Void, Never>?
    @State private var finished = false
    @State private var finalStability = 3

    private enum TutorialPhase { case ready, preparing, study, answer, result }
    private let titles = ["Build a tower worth remembering", "Remember the windows", "Follow the light", "Choose the right signals", "Keep your tower standing"]
    private let descriptions = ["Restore window signals and raise your own skyline.", "Watch the gold windows. When they fade, tap the same places.", "Repeat the windows in the order they light up.", "Remember gold circles. Leave blue diamonds unmarked.", "You have three chances per level. Each exact match builds a floor."]
    private var targets: [Int] { page == 1 ? [3, 11] : [1, 9] }
    private var expected: [Int] { page == 2 ? [0, 4, 8] : targets }
    private var success: Bool { page == 2 ? answer == expected : Set(answer) == Set(expected) }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 760 || typeSize.isAccessibilitySize
            VStack(spacing: compact ? 4 : 10) {
                pageNavigation
                lessonContent(compact: compact)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .highPriorityGesture(pageSwipe)
                pageActions
            }
            .padding(.horizontal, compact ? 18 : 24)
            .padding(.top, 4)
            .padding(.bottom, 8)
        }
        .background {
            SceneBackground(district: 1, paused: phase == .study || phase == .answer, motionSpeed: 1.35)
        }
        .foregroundStyle(Palette.navy)
        .rivetTour(step: !replay && page == 0 && !finished ? .welcome : nil,
                   app: app, message: "I’m Rivet, your site guide. Tap Next to try your first window pattern.")
        .onDisappear { cancelDemo() }
        .onChange(of: scenePhase) { _, value in
            if value != .active {
                cancelDemo()
                phase = .ready
                answer = []
                signal = nil
            }
        }
    }

    private var pageNavigation: some View {
        HStack(spacing: 12) {
            if page == 0 {
                Color.clear.frame(width: 70, height: 44).accessibilityHidden(true)
            } else {
                Button { changePage(page - 1) } label: {
                    Label("Back", systemImage: "chevron.left")
                        .frame(minWidth: 70, minHeight: 44)
                        .background(Palette.cream, in: Capsule())
                        .contentShape(Capsule())
                }
            }
            Spacer(minLength: 0)
            Text("\(page + 1) / 5")
                .font(.system(size: 14, weight: .heavy, design: .rounded).monospacedDigit())
                .padding(.horizontal, 15).padding(.vertical, 7)
                .background(Palette.cream, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.8), lineWidth: 1.5))
                .accessibilityLabel("Introduction, page \(page + 1) of 5")
            Spacer(minLength: 0)
            Button { finish() } label: {
                Text(replay ? "Close" : "Skip")
                    .frame(minWidth: 70, minHeight: 44)
                    .background(Palette.cream, in: Capsule())
                    .contentShape(Capsule())
            }
        }
        .font(.system(size: 16, weight: .bold, design: .rounded))
        .buttonStyle(.plain)
        .foregroundStyle(Palette.navy)
        .tint(Palette.navy)
    }

    @ViewBuilder private func lessonContent(compact: Bool) -> some View {
        VStack(spacing: compact ? 8 : 14) {
            if page == 0 {
                introductionHeading(compact: compact)
                OnboardingHeroArtwork(asset: "wr_onboarding_build", animate: scenePhase == .active && !reduceMotion)
                    .frame(maxHeight: .infinity)
                HStack(spacing: 8) {
                    introductionBadge("Look", symbol: "eye.fill")
                    introductionBadge("Recall", symbol: "sparkles")
                    introductionBadge("Build", symbol: "building.2.fill")
                }
                Text(descriptions[0])
                    .font(copyFont(compact ? 16 : 18, weight: .semibold))
                    .foregroundStyle(Palette.navy)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(Palette.cream, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Palette.gold, lineWidth: 1.5))
            } else if page == 1 {
                recallHeading(compact: compact)
                recallLesson(compact: compact)
            } else if page == 2 {
                sequenceLesson(compact: compact)
            } else if page == 3 {
                focusLesson(compact: compact)
            } else {
                introductionHeading(compact: compact)
                closingLesson(compact: compact)
            }
            if let message = app.message {
                Text(message).font(.system(size: 12, weight: .medium))
                    .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.85)
            }
        }
        .id(page)
        .transition(lessonTransition)
    }

    private func introductionHeading(compact: Bool) -> some View {
        VStack(spacing: 9) {
            Text(page == 0 ? "A SKYLINE BUILT BY YOU" : "ONE FLOOR AT A TIME")
                .font(.system(size: compact ? 11 : 12, weight: .black, design: .rounded))
                .tracking(1.7)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(Palette.gold, in: Capsule())
                .shadow(color: Palette.clay.opacity(0.18), radius: 0, y: 3)
            Text(titles[page])
                .font(.system(size: compact ? 32 : 39, weight: .black, design: .rounded))
                .multilineTextAlignment(.center)
                .lineLimit(3).minimumScaleFactor(0.8)
                .shadow(color: .white.opacity(0.9), radius: 0, y: 2)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func lessonTitle(compact: Bool) -> some View {
        Text(titles[page])
            .font(.system(size: compact ? 26 : 31, weight: .black, design: .rounded))
            .lineLimit(2).minimumScaleFactor(0.85)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func lessonInstruction(compact: Bool) -> some View {
        if phase != .result {
            Text(descriptions[page])
                .font(copyFont(compact ? 14 : 16, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func recallHeading(compact: Bool) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                lessonTitle(compact: compact)
                lessonInstruction(compact: compact)
            }
            Image("wr_onboarding_recall").resizable().scaledToFit()
                .frame(width: compact ? 68 : 82, height: compact ? 80 : 96)
                .shadow(color: Palette.blue.opacity(0.35), radius: 8, y: 5)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Palette.navy)
        .padding(.horizontal, compact ? 12 : 14)
        .padding(.vertical, compact ? 10 : 12)
        .background(Palette.cream, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Palette.gold, lineWidth: 1.5))
    }

    private func introductionBadge(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(Palette.cream.opacity(0.92), in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.85), lineWidth: 1.5))
    }

    private func copyFont(_ base: CGFloat, weight: Font.Weight = .medium) -> Font {
        // Bounded scaling keeps the fixed five-page lesson usable without scrolling.
        .system(size: min(19, base * copyScale), weight: weight, design: .rounded)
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
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                ForEach(0..<5, id: \.self) { index in
                    Capsule().fill(index == page ? Palette.gold : Palette.navy.opacity(0.22))
                        .frame(width: index == page ? 28 : 8, height: 7)
                        .overlay(Capsule().strokeBorder(index == page ? .white.opacity(0.8) : .clear, lineWidth: 1))
                }
            }.accessibilityHidden(true)
            Button {
                if page == 4 { finish() }
                else { changePage(page + 1) }
            } label: {
                Group {
                    if page == 4 {
                        Label("Start Building", systemImage: "arrow.right")
                    } else {
                        Text("Next")
                    }
                }
                    .font(.headline)
                    .padding(.horizontal, 22)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .contentShape([.interaction, .accessibility], Rectangle())
            }
            .buttonStyle(OnboardingAdvanceButtonStyle(rivetStep: page == 0 && !replay ? .welcome : nil))
            .accessibilityLabel(page == 4 ? "Start Building" : "Next")
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .disabled(finished)
        }
        .padding(.top, (1...3).contains(page) ? 0 : 8)
    }

    private func recallLesson(compact: Bool) -> some View {
        VStack(spacing: compact ? 7 : 10) {
            if phase == .ready {
                HStack {
                    Label("\(targets.count) windows", systemImage: "square.grid.3x3.fill")
                    Spacer()
                    Label("4 seconds", systemImage: "timer")
                }
                .font(copyFont(compact ? 14 : 16, weight: .bold))
            }
            tutorialGrid(compact: compact)
            if phase != .ready { demoStatus(compact: compact) }
            tutorialActions
        }
        .padding(compact ? 12 : 16)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(LinearGradient(colors: [.white, Palette.cream], startPoint: .top, endPoint: .bottom))
                .shadow(color: Palette.navy.opacity(0.15), radius: 0, y: 5)
                .shadow(color: Palette.blue.opacity(0.2), radius: 18, y: 10)
        }
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.95), lineWidth: 2))
    }

    private func sequenceLesson(compact: Bool) -> some View {
        VStack(spacing: compact ? 8 : 12) {
            lessonTitle(compact: compact)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18).padding(.vertical, 8)
                .background(Palette.cream, in: RoundedRectangle(cornerRadius: 16))

            if phase == .ready {
                SequenceRoutePreview(compact: compact)
            } else {
                tutorialGrid(compact: compact)
            }
            VStack(spacing: compact ? 6 : 9) {
                switch phase {
                case .ready:
                    lessonInstruction(compact: compact).multilineTextAlignment(.center)
                case .preparing, .study:
                    demoStatus(compact: compact).frame(minHeight: 44)
                case .answer:
                    SequenceAnswerStrip(entered: answer, grid: tutorialPattern.grid, length: expected.count)
                        .frame(minHeight: 44)
                case .result:
                    demoStatus(compact: compact)
                }
                tutorialActions
            }
            .padding(compact ? 10 : 14)
            .frame(maxWidth: .infinity)
            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 18))
        }
        .foregroundStyle(Palette.navy)
    }

    private func focusLesson(compact: Bool) -> some View {
        let inset: CGFloat = compact ? 16 : 22
        let sheet = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return VStack(alignment: .leading, spacing: compact ? 14 : 20) {
            focusHeading(compact: compact)
            if phase == .ready {
                FocusWorkedExample(compact: compact)
                Divider()
                HStack(spacing: 12) {
                    Label("4 seconds to study", systemImage: "timer")
                        .font(copyFont(14, weight: .semibold))
                    Spacer(minLength: 0)
                    focusPracticeButton("Try It")
                }
            } else {
                tutorialGrid(compact: compact)
                    .frame(maxHeight: compact ? 252 : 302)
                VStack(spacing: compact ? 6 : 10) {
                    demoStatus(compact: compact)
                    if phase == .result {
                        tutorialReview
                        focusPracticeButton("Try Again")
                    } else {
                        tutorialActions
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Palette.navy)
        .background {
            sheet.fill(Palette.cream)
                .shadow(color: Palette.navy.opacity(0.16), radius: 8, y: 4)
        }
        .overlay { sheet.strokeBorder(.white.opacity(0.85), lineWidth: 1.5) }
    }

    private func focusHeading(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack(spacing: 12) {
                Text(titles[page])
                    .font(.system(size: min(32, (compact ? 25 : 29) * copyScale),
                                  weight: .heavy, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                if phase == .ready && !typeSize.isAccessibilitySize {
                    Image(decorative: "wr_onboarding_focus")
                        .resizable().scaledToFill()
                        .frame(width: compact ? 56 : 68, height: compact ? 52 : 64)
                        .clipped()
                        .accessibilityHidden(true)
                }
            }
            if phase == .ready { lessonInstruction(compact: compact) }
        }
    }

    private func focusPracticeButton(_ title: String) -> some View {
        Button(action: beginDemo) {
            Label(title, systemImage: "play.fill")
                .font(.headline)
                .padding(.horizontal, 4)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: 12))
        .controlSize(.large)
        .tint(Palette.navy)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(Text(title))
    }

    private func demoStatus(compact: Bool) -> some View {
        HStack(spacing: 7) {
            Image(systemName: tutorialStatusSymbol).accessibilityHidden(true)
            Text(tutorialStatus)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.updatesFrequently)
        }
        .font(copyFont(compact ? 14 : 16, weight: .bold))
    }

    private var tutorialStatusSymbol: String {
        switch phase {
        case .ready: "hand.tap.fill"
        case .preparing: "sparkles"
        case .study: "eye.fill"
        case .answer: "hand.point.up.left.fill"
        case .result: success ? "checkmark.seal.fill" : "arrow.counterclockwise"
        }
    }

    @ViewBuilder private var tutorialActions: some View {
        if phase == .ready || phase == .result {
            if phase == .result { tutorialReview }
            ConstructionButton(phase == .ready ? "Try It" : "Try Again", secondary: true, sound: false) { beginDemo() }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        } else if phase == .answer {
            tutorialAnswerActions
        } else {
            Text("Look closely. Your turn is next.")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .frame(height: 52)
        }
    }

    private var tutorialAnswerActions: some View {
        HStack {
            if page == 2 {
                Button("Undo") {
                    guard !answer.isEmpty else { return }
                    answer.removeLast()
                    AudioFeedback.shared.play(.unmark)
                }
                .frame(minWidth: 44, minHeight: 44).disabled(answer.isEmpty)
            }
            Button("Clear") {
                answer = []
                AudioFeedback.shared.play(.unmark)
            }
            .frame(minWidth: 44, minHeight: 44).disabled(answer.isEmpty)
            ConstructionButton("Check", sound: false) {
                guard phase == .answer else { return }
                if page == 2 {
                    guard answer.count == expected.count else { return }
                    step = expected.indices.first { expected[$0] != answer[$0] } ?? 0
                }
                AudioFeedback.shared.play(.check)
                phase = .result
                AudioFeedback.shared.setObserving(false)
                AudioFeedback.shared.impact(success: success)
            }.disabled(page == 2 && answer.count != expected.count)
        }
        .font(.system(size: 14, weight: .semibold, design: .rounded))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var tutorialStatus: String {
        switch phase {
        case .ready: "Try a practice pattern"
        case .preparing: "Preparing…"
        case .study:
            switch page {
            case 2: "Step \(step + 1) of 3"
            case 3: "Watch for the gold circles"
            default: "Watch the gold windows"
            }
        case .answer:
            switch page {
            case 1: "Marked \(answer.count) · Tap again to unmark"
            case 2: "\(answer.count) of 3 steps · Undo to edit"
            default: "Selected \(answer.count) · Targets 2"
            }
        case .result: success ? "Exact Match" : "Keep going — review your answer"
        }
    }

    private var tutorialPattern: Pattern {
        Pattern(rule: page == 2 ? .sequence : page == 3 ? .focus : .recall,
                grid: .small, targetCells: page == 2 ? [] : targets,
                sequence: page == 2 ? expected : [], distractorCells: page == 3 ? [4, 8] : [],
                revealMs: page == 2 ? 0 : 4000, pulseOnMs: page == 2 ? 600 : 0,
                pulseGapMs: page == 2 ? 200 : 0)
    }

    private var tutorialPresentation: FacadePresentation {
        if phase == .study || (phase == .result && page == 2) { return .study }
        if phase == .result { return .review }
        return phase == .answer ? .answer : .neutral
    }

    private var tutorialTapAction: ((Int) -> Void)? {
        guard phase == .answer else { return nil }
        return { cell in selectCell(cell) }
    }

    private func tutorialGrid(compact: Bool) -> some View {
        let reviewingStep = phase == .result && page == 2
        let light = reviewingStep ? expected[step] : (phase == .study ? signal : nil)
        return FacadeBoard(pattern: tutorialPattern, selected: answer,
                           presentation: tutorialPresentation, highlighted: light,
                           signalNumber: page == 2 && light != nil ? step + 1 : nil,
                           onTap: tutorialTapAction)
            .frame(minHeight: compact ? 218 : 244, maxHeight: .infinity)
            // The decorative facade extends six points beyond the board.
            .padding(.vertical, 6)
    }

    private func selectCell(_ cell: Int) {
        guard phase == .answer else { return }
        if page == 2 {
            guard answer.count < expected.count else { return }
            answer.append(cell)
            AudioFeedback.shared.play(.mark)
            UIAccessibility.post(notification: .announcement, argument: "Step \(answer.count), \(tutorialPattern.grid.coordinate(cell))")
        } else if let index = answer.firstIndex(of: cell) {
            answer.remove(at: index)
            AudioFeedback.shared.play(.unmark)
        } else {
            answer.append(cell)
            AudioFeedback.shared.play(.mark)
        }
        AudioFeedback.shared.selection()
    }

    @ViewBuilder private var tutorialReview: some View {
        if page == 2 {
            Picker("Review a step", selection: $step) {
                ForEach(expected.indices, id: \.self) { index in
                    Text("Step \(index + 1)").tag(index)
                }
            }
            .pickerStyle(.segmented)
            sequenceReviewRow(step)
        } else {
            windowReview
        }
    }

    private func sequenceReviewRow(_ index: Int) -> some View {
        let entered: Int? = answer.indices.contains(index) ? answer[index] : nil
        let actualCoordinate = entered.map { tutorialPattern.grid.shortCoordinate($0) } ?? "—"
        let expectedCoordinate = tutorialPattern.grid.shortCoordinate(expected[index])
        let description = "Step \(index + 1): expected \(expectedCoordinate); yours \(actualCoordinate)"
        let symbol = entered == expected[index] ? "checkmark.circle.fill" : "xmark.circle"
        return Label(description, systemImage: symbol)
            .font(.system(size: min(15, 12 * copyScale), design: .rounded))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var windowReview: some View {
        let missed = expected.filter { !answer.contains($0) }
        let extra = answer.filter { !expected.contains($0) }
        let correctCount = Set(answer).intersection(expected).count
        return VStack(spacing: 4) {
            Text("Correct \(correctCount) · Missed \(missed.count) · Extra \(extra.count)")
                .font(.system(size: min(16, 13 * copyScale), weight: .bold, design: .rounded))
            if missed.count + extra.count <= 3 {
                ForEach(missed, id: \.self) { cell in
                    Text("− Missed: \(tutorialPattern.grid.coordinate(cell))")
                        .font(.system(size: min(14, 11 * copyScale)))
                }
                ForEach(extra, id: \.self) { cell in
                    Text(extraWindowDescription(cell)).font(.system(size: min(14, 11 * copyScale)))
                }
            } else {
                // The board marks every missed/extra window. Group coordinates so even
                // selecting all 12 windows keeps the complete review on one screen.
                if !missed.isEmpty {
                    Text("− Missed: " + missed.map { tutorialPattern.grid.shortCoordinate($0) }.joined(separator: ", "))
                        .font(.system(size: min(14, 11 * copyScale))).fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(missed.map { "Missed: " + tutorialPattern.grid.coordinate($0) }.joined(separator: ". "))
                }
                if !extra.isEmpty {
                    Text("× Extra: " + extra.map { tutorialPattern.grid.shortCoordinate($0) }.joined(separator: ", "))
                        .font(.system(size: min(14, 11 * copyScale))).fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(extra.map { extraWindowDescription($0) }.joined(separator: ". "))
                }
            }
        }
        .multilineTextAlignment(.center)
    }

    private func extraWindowDescription(_ cell: Int) -> String {
        let suffix = page == 3 && [4, 8].contains(cell) ? " · Distractor" : ""
        return "× Extra: \(tutorialPattern.grid.coordinate(cell))\(suffix)"
    }

    private func closingLesson(compact: Bool) -> some View {
        VStack(spacing: compact ? 10 : 16) {
            GeometryReader { space in
                // Fit the two floors and their foundation into the space left by the lesson.
                let width: CGFloat = 225
                let height: CGFloat = 133
                let scale = min(1.3, min(space.size.width / width, space.size.height / height))
                TowerIllustration(floors: 2, showCrane: false)
                    .frame(width: width, height: height)
                    .scaleEffect(scale)
                    .frame(width: space.size.width, height: space.size.height)
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .layoutPriority(-1)

            VStack(spacing: 9) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Stability").accessibilityHidden(true)
                        StabilityMeter(value: finalStability).frame(height: 24)
                    }
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Stars").accessibilityHidden(true)
                        StarsView(count: finalStability)
                    }
                }
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                Text("Three chances per level. A mistake uses one segment. Your next exact answer can still build a floor.")
                    .font(copyFont(compact ? 13 : 15))
                    .fixedSize(horizontal: false, vertical: true)
                Button("Show me") {
                    withAnimation(reduceMotion ? .linear(duration: 0.1) : .spring(response: 0.4, dampingFraction: 0.65)) {
                        finalStability = finalStability == 3 ? 2 : 3
                    }
                    AudioFeedback.shared.play(.uiTap)
                }
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Palette.gold.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 5) {
                    Label("Campaign · 30 handcrafted levels", systemImage: "building.2.fill")
                    Label("Practice · Your own pace", systemImage: "slider.horizontal.3")
                    Label("Endless · Complete Level 6 to unlock", systemImage: "lock.fill")
                }
                .font(copyFont(compact ? 12 : 14, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(compact ? 14 : 18)
            .fixedSize(horizontal: false, vertical: true)
            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 23))
            .overlay(RoundedRectangle(cornerRadius: 23).strokeBorder(.white.opacity(0.95), lineWidth: 2))
            .shadow(color: Palette.blue.opacity(0.2), radius: 16, y: 7)
        }
    }

    private func changePage(_ next: Int) {
        guard !finished, scenePhase == .active, titles.indices.contains(next), next != page else { return }
        if !replay && page == 0 { app.finishRivetStep(.welcome) }
        pageDirection = next > page ? 1 : -1
        cancelDemo()
        answer = []; signal = nil; step = 0; phase = .ready
        AudioFeedback.shared.play(.uiTap)
        withAnimation(reduceMotion ? .linear(duration: 0.12) : .easeInOut(duration: 0.32)) { page = next }
    }

    private func beginDemo() {
        cancelDemo()
        answer = []; step = 0; signal = nil
        let token = generation
        AudioFeedback.shared.setObserving(true)
        AudioFeedback.shared.play(.roundStart)
        phase = .preparing
        let sequence = page == 2
        studyTask = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(260)) } catch { return }
            guard !Task.isCancelled, generation == token else { return }
            phase = .study
            signal = page == 2 ? expected.first : nil
            await Task.yield()
            let clock = ContinuousClock()
            let start = clock.now
            if sequence {
                for index in 0..<3 {
                    guard !Task.isCancelled, generation == token else { return }
                    step = index; signal = expected[index]
                    do { try await clock.sleep(until: start.advanced(by: .milliseconds(index * 800 + 600))) } catch { return }
                    guard generation == token else { return }
                    signal = nil
                    if index < 2 {
                        do { try await clock.sleep(until: start.advanced(by: .milliseconds((index + 1) * 800))) } catch { return }
                    }
                }
            } else {
                do { try await clock.sleep(until: start.advanced(by: .seconds(4))) } catch { return }
            }
            guard !Task.isCancelled, generation == token else { return }
            signal = nil; phase = .answer
            AudioFeedback.shared.play(.recallReady)
            UIAccessibility.post(notification: .announcement, argument: "Your turn. Pattern hidden.")
        }
    }

    private func cancelDemo() {
        studyTask?.cancel(); studyTask = nil; generation = UUID()
        AudioFeedback.shared.stopEffects()
        AudioFeedback.shared.setObserving(false)
    }

    private func finish() {
        guard !finished else { return }
        if !replay && page == 0 { app.finishRivetStep(.welcome) }
        cancelDemo()
        finished = true
        AudioFeedback.shared.play(.uiTap)
        if replay { onComplete(); return }
        Task {
            await app.finishOnboarding()
            if app.archive.onboardingCompleted { onComplete() }
            else { finished = false }
        }
    }
}

private struct OnboardingAdvanceButtonStyle: ButtonStyle {
    let rivetStep: RivetStep?
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let artwork = Image(decorative: "wr_onboarding_button")
            .resizable(capInsets: EdgeInsets(top: 0, leading: 25, bottom: 0, trailing: 25), resizingMode: .stretch)
        return configuration.label
            .foregroundStyle(Palette.navy)
            .background {
                artwork.allowsHitTesting(false).accessibilityHidden(true)
            }
            .rivetTarget(rivetStep) { artwork }
            .brightness(configuration.isPressed ? -0.07 : 0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.55)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }

}

/// Original cutout artwork carries the scene; light and small suspended stars add
/// depth without hiding lesson copy or moving any interactive targets.
private struct OnboardingHeroArtwork: View {
    let asset: String
    let animate: Bool

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate)) { timeline in
                let time = animate ? timeline.date.timeIntervalSinceReferenceDate : 0
                let float = animate ? sin(time * .pi / 2.8) : 0
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Palette.cream, Palette.gold.opacity(0.56), Palette.gold.opacity(0)],
                                             center: .center, startRadius: 0, endRadius: max(1, side * 0.55)))
                        .frame(width: side * 1.12, height: side * 1.12)
                    Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1.5)
                        .frame(width: side * 0.83, height: side * 0.83)
                    Image(asset).resizable().scaledToFit()
                        .frame(width: min(proxy.size.width, side * 1.14), height: side * 0.94)
                        .rotationEffect(.degrees(float * 1.2))
                        .offset(y: float * 5)
                        .shadow(color: Palette.blue.opacity(0.28), radius: 15, y: 14)
                    Image("wr_ui_star").resizable().scaledToFit()
                        .frame(width: side * 0.12, height: side * 0.12)
                        .rotationEffect(.degrees(-14 + float * 8))
                        .offset(x: -side * 0.38, y: -side * 0.23 + float * 4)
                    Image("wr_ui_star").resizable().scaledToFit()
                        .frame(width: side * 0.09, height: side * 0.09)
                        .rotationEffect(.degrees(18 - float * 8))
                        .offset(x: side * 0.37, y: side * 0.15 - float * 5)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
