import SwiftUI
import UIKit

/// Tutorial answers live only in this view. They never reach the progress store.
struct OnboardingView: View {
    var app: GameAppModel
    var replay = false
    var onComplete: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var page = 0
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
        VStack(spacing: 0) {
            HStack {
                if page > 0 {
                    Button("Back", systemImage: "chevron.left") { changePage(page - 1) }
                        .frame(minHeight: 44)
                }
                Spacer()
                Text("\(page + 1) / 5").font(.subheadline.monospacedDigit().weight(.semibold))
                Spacer()
                Button(replay ? "Close" : "Skip") { finish() }.frame(minHeight: 44)
            }
            .padding(.horizontal, 20)
            .foregroundStyle(Palette.navy)

            ScrollView {
                VStack(spacing: 16) {
                    Text(titles[page]).font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    Text(descriptions[page]).multilineTextAlignment(.center)
                    if page < 4 {
                        Image(art[page]).resizable().scaledToFit()
                            .frame(maxWidth: 350).frame(height: page == 0 ? 270 : 94)
                            .accessibilityHidden(true)
                    }
                    if (1...3).contains(page) { tutorial }
                    if page == 4 { closingLesson }
                    if let message = app.message { Text(message).font(.footnote) }
                }
                .padding(20)
                .id(page)
                .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            }
            .scrollIndicators(.hidden)

            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    ForEach(0..<5, id: \.self) { index in
                        Capsule().fill(index == page ? Palette.navy : Palette.navy.opacity(0.25))
                            .frame(width: index == page ? 24 : 8, height: 8)
                    }
                }.accessibilityHidden(true)
                ConstructionButton(page == 4 ? "Start Building" : "Next", systemImage: "arrow.right", sound: false) {
                    page == 4 ? finish() : changePage(page + 1)
                }.disabled(finished)
            }
            .padding(.horizontal, 20).padding(.bottom, 12).padding(.top, 8)
        }
        .background { SceneBackground(district: 1) }
        .foregroundStyle(Palette.navy)
        .onDisappear { cancelDemo() }

        .onChange(of: scenePhase) { _, value in
            if value != .active { cancelDemo(); phase = .ready; answer = []; signal = nil }
        }
    }

    private var tutorial: some View {
        ConstructionPanel {
            VStack(spacing: 12) {
                Text(tutorialStatus).font(.headline).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.updatesFrequently)
                tutorialGrid
                if page == 2 && !answer.isEmpty {
                    ScrollViewReader { reader in
                        ScrollView(.horizontal) {
                            HStack {
                                ForEach(Array(answer.enumerated()), id: \.offset) { index, cell in
                                    Text("\(index + 1) · R\(cell / 3 + 1) C\(cell % 3 + 1)")
                                        .font(.caption.monospacedDigit()).padding(8)
                                        .background(Palette.navy.opacity(0.08), in: Capsule())
                                        .id(index)
                                }
                            }
                        }
                        .onChange(of: answer.count) { _, count in
                            if count > 0 { reader.scrollTo(count - 1, anchor: .trailing) }
                        }
                    }
                }
                if phase == .ready || phase == .result {
                    if phase == .result { tutorialReview }
                    ConstructionButton(phase == .ready ? "Try It" : "Try Again", secondary: true, sound: false) { beginDemo() }
                } else if phase == .answer {
                    HStack {
                        if page == 2 {
                            Button("Undo") { if !answer.isEmpty { answer.removeLast(); AudioFeedback.shared.play(.unmark) } }
                                .frame(minWidth: 44, minHeight: 44).disabled(answer.isEmpty)
                        }
                        Button("Clear") { answer = []; AudioFeedback.shared.play(.unmark) }
                            .frame(minWidth: 44, minHeight: 44).disabled(answer.isEmpty)
                        ConstructionButton("Check", sound: false) {
                            AudioFeedback.shared.play(.check)
                            phase = .result
                            AudioFeedback.shared.setObserving(false)
                            AudioFeedback.shared.impact(success: success)
                        }.disabled(page == 2 && answer.count != 3)
                    }
                    if page == 2 {
                        Text(answer.count == 3 ? "Sequence full. Undo to change." : "Enter 3 steps to check.")
                            .font(.caption)
                    }
                }
                if page == 3 && phase == .ready {
                    Text("Example: choosing R1 C2 and R2 C2 misses the gold circle at R4 C1 and adds a blue distractor at R2 C2.")
                        .font(.caption).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var tutorialStatus: String {
        switch phase {
        case .ready: "Try a practice pattern"
        case .preparing: "Preparing…"
        case .study: page == 2 ? "Step \(step + 1) of 3" : "Watch the gold windows"
        case .answer: page == 2 ? "Repeat the sequence" : "Selected \(answer.count) · Targets 2"
        case .result: success ? "Exact Match" : "Try Again — every attempt helps"
        }
    }

    private var tutorialPattern: Pattern {
        Pattern(rule: page == 2 ? .sequence : page == 3 ? .focus : .recall,
                grid: .small, targetCells: page == 2 ? [] : targets,
                sequence: page == 2 ? expected : [], distractorCells: page == 3 ? [4, 8] : [],
                revealMs: page == 2 ? 0 : 4000, pulseOnMs: page == 2 ? 600 : 0,
                pulseGapMs: page == 2 ? 200 : 0)
    }

    private var tutorialGrid: some View {
        FacadeBoard(pattern: tutorialPattern, selected: answer,
                    presentation: phase == .study ? .study : phase == .result && page != 2 ? .review : phase == .answer ? .answer : .neutral,
                    highlighted: phase == .study ? signal : nil,
                    onTap: phase == .answer ? selectCell : nil)
            .frame(height: 228)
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
                let entered = answer.indices.contains(index) ? answer[index] : -1
                Label("Step \(index + 1): expected R\(expected[index] / 3 + 1) C\(expected[index] % 3 + 1); yours \(entered >= 0 ? "R\(entered / 3 + 1) C\(entered % 3 + 1)" : "—")", systemImage: entered == expected[index] ? "checkmark.circle.fill" : "xmark.circle")
                    .font(.caption).frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            let missed = expected.filter { !answer.contains($0) }
            let extra = answer.filter { !expected.contains($0) }
            Text("Correct \(Set(answer).intersection(expected).count) · Missed \(missed.count) · Extra \(extra.count)")
                .font(.subheadline.bold())
            ForEach(missed, id: \.self) { cell in Text("− Missed: Row \(cell / 3 + 1), Column \(cell % 3 + 1)").font(.caption) }
            ForEach(extra, id: \.self) { cell in
                Text("× Extra: Row \(cell / 3 + 1), Column \(cell % 3 + 1)\(page == 3 && [4, 8].contains(cell) ? " · Distractor" : "")").font(.caption)
            }
        }
    }

    private var closingLesson: some View {
        VStack(spacing: 18) {
            TowerIllustration(floors: finalStability == 3 ? 0 : 1, district: 1)
                .frame(height: 190).accessibilityHidden(true)
            ConstructionPanel {
                VStack(alignment: .leading, spacing: 16) {
                    HStack { Text("Stability").font(.headline); Spacer(); StabilityMeter(value: finalStability) }
                    Text("A mistake uses one segment. Your next exact answer can still build a floor.")
                    Button("Show me") {
                        withAnimation(reduceMotion ? .linear(duration: 0.1) : .easeInOut(duration: 0.32)) { finalStability = finalStability == 3 ? 2 : 3 }
                        AudioFeedback.shared.play(.uiTap)
                    }.frame(minHeight: 44)
                    Label("Campaign · 30 handcrafted levels", systemImage: "building.2.fill")
                    Label("Practice · Your own pace", systemImage: "slider.horizontal.3")
                    Label("Endless · Complete Level 6 to unlock", systemImage: "lock.fill")
                }
            }
        }
    }

    private func changePage(_ next: Int) {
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
