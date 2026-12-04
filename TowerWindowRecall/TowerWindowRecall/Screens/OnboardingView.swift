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
                if typeSize.isAccessibilitySize || proxy.size.height < 630 {
                    ScrollView {
                        lessonContent(compact: compact)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .simultaneousGesture(pageSwipe)
                } else {
                    lessonContent(compact: compact)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .contentShape(Rectangle())
                        .highPriorityGesture(pageSwipe)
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
                Text("\(page + 1) / \(titles.count)")
                    .font(.yardDisplay(.headline).monospacedDigit())
                    .foregroundStyle(Palette.gold)
                    .accessibilityLabel("Introduction, page \(page + 1) of \(titles.count)")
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
                ForEach(titles.indices, id: \.self) { index in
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
                    .frame(height: typeSize.isAccessibilitySize ? 174 : nil)
                    .frame(minHeight: 150, maxHeight: .infinity)
                    .clipped()
                    .padding(.bottom, 4)
            case 1:
                recallLesson(compact: compact)
            case 2:
                sequenceLesson(compact: compact)
            case 3:
                focusLesson(compact: compact)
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
        let showsInstruction = page == 0 || (page == 1 && phase != .result)
            || ((page == 2 || page == 3) && phase == .ready)
        return VStack(alignment: .leading, spacing: 5) {
            Text(titles[page])
                .font(.yardDisplay(compact ? .title : .largeTitle))
                .foregroundStyle(Palette.navy)
                .accessibilityAddTraits(.isHeader)
            if showsInstruction {
                Text(descriptions[page])
                    .font(.yardBody(compact ? .callout : .body))
                    .lineSpacing(2)
            }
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
        ConstructionButton(page == titles.count - 1 ? "Start Building" : "Next",
                           systemImage: page == titles.count - 1 ? "building.2.fill" : nil,
                           sound: false, rivetStep: page == 0 && !replay ? .welcome : nil,
                           usesGoldArtwork: true) {
            if page == titles.count - 1 { finish() } else { changePage(page + 1) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .disabled(finished)
        .padding(.top, 6)
    }

    private func recallLesson(compact: Bool) -> some View {
        lessonSheet(compact) {
            VStack(spacing: compact ? 7 : 10) {
                if phase == .ready {
                    HStack {
                        Label("\(targets.count) windows", systemImage: "square.grid.3x3")
                        Spacer(minLength: 12)
                        Label("4 seconds", systemImage: "timer")
                    }
                    .font(.yardBody(.subheadline))
                }
                tutorialGrid(compact: compact)
                if phase != .ready { demoStatus(compact: compact) }
                tutorialActions
            }
        }
    }

    private func sequenceLesson(compact: Bool) -> some View {
        lessonSheet(compact) {
            VStack(spacing: compact ? 7 : 10) {
                if phase == .ready {
                    SequenceRoutePreview(compact: compact)
                        .frame(minHeight: compact ? 202 : 235)
                } else {
                    tutorialGrid(compact: compact)
                }
                switch phase {
                case .ready:
                    EmptyView()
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
        }
    }

    private func focusLesson(compact: Bool) -> some View {
        lessonSheet(compact) {
            VStack(spacing: compact ? 8 : 12) {
                if phase == .ready {
                    FocusWorkedExample(compact: compact)
                    Label("4 seconds to study", systemImage: "timer")
                        .font(.yardBody(.subheadline))
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    tutorialGrid(compact: compact)
                        .frame(maxHeight: compact ? 252 : 302)
                    demoStatus(compact: compact)
                }
                tutorialActions
            }
        }
    }

    private func demoStatus(compact: Bool) -> some View {
        HStack(spacing: 7) {
            Image(systemName: tutorialStatusSymbol).accessibilityHidden(true)
            Text(tutorialStatus)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.updatesFrequently)
        }
        .font(.yardBody(compact ? .subheadline : .headline).weight(.semibold))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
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
                .font(.yardBody(.caption).weight(.semibold))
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
        .font(.yardBody(.subheadline).weight(.semibold))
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
            YardInlinePicker("Review a step", choices: Array(expected.indices), selection: $step) { index in
                "Step \(index + 1)"
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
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
            .font(.yardBody(.footnote))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var windowReview: some View {
        let missed = expected.filter { !answer.contains($0) }
        let extra = answer.filter { !expected.contains($0) }
        let correctCount = Set(answer).intersection(expected).count
        return VStack(spacing: 4) {
            Text("Correct \(correctCount) · Missed \(missed.count) · Extra \(extra.count)")
                .font(.yardBody(.subheadline).weight(.semibold))
            if missed.count + extra.count <= 3 {
                ForEach(missed, id: \.self) { cell in
                    Text("− Missed: \(tutorialPattern.grid.coordinate(cell))")
                        .font(.yardBody(.caption))
                }
                ForEach(extra, id: \.self) { cell in
                    Text(extraWindowDescription(cell)).font(.yardBody(.caption))
                }
            } else {
                // The board marks every missed/extra window. Group coordinates so even
                // selecting all 12 windows keeps the complete review on one screen.
                if !missed.isEmpty {
                    Text("− Missed: " + missed.map { tutorialPattern.grid.shortCoordinate($0) }.joined(separator: ", "))
                        .font(.yardBody(.caption)).fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(missed.map { "Missed: " + tutorialPattern.grid.coordinate($0) }.joined(separator: ". "))
                }
                if !extra.isEmpty {
                    Text("× Extra: " + extra.map { tutorialPattern.grid.shortCoordinate($0) }.joined(separator: ", "))
                        .font(.yardBody(.caption)).fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(extra.map { extraWindowDescription($0) }.joined(separator: ". "))
                }
            }
        }
        .multilineTextAlignment(.center)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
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
            .frame(height: typeSize.isAccessibilitySize ? 110 : nil)
            .frame(minHeight: 60)
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .layoutPriority(-1)

            lessonSheet(compact) {
                VStack(alignment: .leading, spacing: compact ? 10 : 14) {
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
                    .font(.yardBody(.headline))
                    Text("Three chances per level. A mistake uses one segment. Your next exact answer can still build a floor.")
                        .font(.yardBody(.body))
                        .lineSpacing(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    ConstructionButton("Show me", systemImage: "play.fill", secondary: true, sound: false) {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.65)) {
                            finalStability = finalStability == 3 ? 2 : 3
                        }
                        AudioFeedback.shared.play(.uiTap)
                    }
                    VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                        Label("Campaign · 30 handcrafted levels", systemImage: "building.2.fill")
                        Label("Practice · Your own pace", systemImage: "slider.horizontal.3")
                        Label("Endless · Complete Level 6 to unlock", systemImage: "lock.fill")
                    }
                    .font(.yardBody(.callout))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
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
