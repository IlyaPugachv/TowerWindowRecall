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
    private let art = ["wr_onboarding_build", "wr_onboarding_recall", "wr_onboarding_sequence", "wr_onboarding_focus"]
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
                OnboardingHeroArtwork(asset: art[0], animate: scenePhase == .active && !reduceMotion)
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
            } else if page == 4 {
                introductionHeading(compact: compact)
                closingLesson(compact: compact)
            } else {
                tutorialHeading(compact: compact)
                tutorial(compact: compact)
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

    private func tutorialHeading(compact: Bool) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(titles[page])
                    .font(.system(size: compact ? 26 : 31, weight: .black, design: .rounded))
                    .lineLimit(2).minimumScaleFactor(0.85)
                    .accessibilityAddTraits(.isHeader)
                if phase != .result {
                    Text(descriptions[page])
                        .font(copyFont(compact ? 14 : 16, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Image(art[page]).resizable().scaledToFit()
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

    private func tutorial(compact: Bool) -> some View {
        VStack(spacing: compact ? 7 : 10) {
            HStack(spacing: 7) {
                Image(systemName: tutorialStatusSymbol).foregroundStyle(Palette.blue)
                Text(tutorialStatus)
                    .font(.system(size: compact ? 15 : 17, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            tutorialGrid(compact: compact)
            if page == 2 && phase != .result { tutorialSequenceTape }
            tutorialActions
            if page == 3 && phase == .ready {
                HStack(spacing: 14) {
                    Label {
                        Text("Remember")
                    } icon: {
                        Circle().fill(Palette.gold).frame(width: 11, height: 11)
                            .overlay(Circle().strokeBorder(Palette.navy, lineWidth: 1))
                    }
                    Label("Leave unmarked", systemImage: "diamond.fill").foregroundStyle(Palette.blue)
                }
                .font(.system(size: 11, weight: .bold))
                .accessibilityLabel("Remember gold circles. Leave blue diamonds unmarked.")
            }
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

    private var tutorialStatusSymbol: String {
        switch phase {
        case .ready: "hand.tap.fill"
        case .preparing: "sparkles"
        case .study: "eye.fill"
        case .answer: "hand.point.up.left.fill"
        case .result: success ? "checkmark.seal.fill" : "arrow.counterclockwise"
        }
    }

    private var tutorialSequenceTape: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                HStack(spacing: 4) {
                    Text("\(index + 1)").fontWeight(.black)
                    Text(answer.indices.contains(index) ? tutorialPattern.grid.shortCoordinate(answer[index]) : "—")
                }
                .font(.system(size: 11, design: .rounded).monospacedDigit())
                .frame(maxWidth: .infinity, minHeight: 24)
                .background(answer.indices.contains(index) ? Palette.gold.opacity(0.6) : Palette.navy.opacity(0.06), in: Capsule())
                .accessibilityLabel(answer.indices.contains(index) ? "Step \(index + 1), \(tutorialPattern.grid.coordinate(answer[index]))" : "Step \(index + 1), empty")
            }
        }
    }

    @ViewBuilder private var tutorialActions: some View {
        if phase == .ready || phase == .result {
            if phase == .result { tutorialReview }
            ConstructionButton(phase == .ready ? "Try It" : "Try Again", secondary: true, sound: false) { beginDemo() }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        } else if phase == .answer {
            tutorialAnswerActions
            if page == 2 {
                Text(answer.count == 3 ? "Sequence full. Undo to change." : "Enter 3 steps to check.")
                    .font(.system(size: 11, weight: .medium))
            }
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
                AudioFeedback.shared.play(.check)
                phase = .result
                AudioFeedback.shared.setObserving(false)
                AudioFeedback.shared.impact(success: success)
            }.disabled(page == 2 && answer.count != 3)
        }
        .font(.system(size: 14, weight: .semibold, design: .rounded))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var tutorialStatus: String {
        switch phase {
        case .ready: "Try a practice pattern"
        case .preparing: "Preparing…"
        case .study: page == 2 ? "Step \(step + 1) of 3" : "Watch the gold windows"
        case .answer: page == 2 ? "Repeat the sequence" : "Selected \(answer.count) · Targets 2"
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
        if phase == .study { return .study }
        if phase == .result && page != 2 { return .review }
        return phase == .answer ? .answer : .neutral
    }

    private var tutorialTapAction: ((Int) -> Void)? {
        guard phase == .answer else { return nil }
        return { cell in selectCell(cell) }
    }

    private func tutorialGrid(compact: Bool) -> some View {
        FacadeBoard(pattern: tutorialPattern, selected: answer,
                    presentation: tutorialPresentation,
                    highlighted: phase == .study ? signal : nil,
                    onTap: tutorialTapAction)
            .frame(minHeight: compact ? 218 : 244, maxHeight: .infinity)
            // The decorative facade extends six points beyond the board.
            .padding(.vertical, 6)
    }

    private func selectCell(_ cell: Int) {
        guard phase == .answer else { return }
        if page == 2 {
            guard answer.count < 3 else { return }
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
            ForEach(0..<3, id: \.self) { index in
                sequenceReviewRow(index)
            }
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
            OnboardingHeroArtwork(asset: "wr_onboarding_build", animate: scenePhase == .active && !reduceMotion)
                .frame(maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    HStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { index in
                            Image("wr_ui_star").resizable().scaledToFit().frame(width: 34, height: 34)
                                .opacity(index < finalStability ? 1 : 0.25)
                                .scaleEffect(index < finalStability ? 1 : 0.85)
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 8)
                    .background(Palette.navy, in: Capsule())
                    .accessibilityHidden(true)
                }
            VStack(spacing: 9) {
                HStack {
                    Text("Stability").font(.system(size: 18, weight: .heavy, design: .rounded))
                    Spacer()
                    StabilityMeter(value: finalStability)
                }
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
