import SwiftUI
import UIKit

struct GameplayView: View {
    let app: GameAppModel
    let session: GameSession
    let onNavigate: (AppRoute) -> Void
    @State private var showHelp = false
    @State private var confirmLeave = false
    @State private var leaveForGuided = false
    @State private var requestedGuidedPractice = false
    @State private var lastTapped: Int?
    @State private var flashTask: Task<Void, Never>?
    @State private var frozenBoardHeight: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var pattern: Pattern { session.pattern }
    private var recalling: Bool { session.phase == .recalling }
    private var studying: Bool { session.phase == .studying }
    private var inputCount: Int { session.answer.count(for: pattern.rule) }
    var body: some View {
        ZStack {
            SceneBackground(district: pattern.difficultyBand)
            if let result = session.result, session.phase == .result || session.phase == .saveFailed {
                GameResultView(app: app, session: session, result: result, onNavigate: onNavigate)
            } else {
                GeometryReader { proxy in
                    let compact = proxy.size.height < 670
                    VStack(spacing: compact ? 5 : 12) {
                        header.frame(height: 44)
                        stageHeader.frame(height: compact ? 56 : 64)
                        FacadeBoard(pattern: pattern,
                                    selected: Array(session.answer.selectedCells),
                                    presentation: studying ? .study : recalling ? .answer : .neutral,
                                    highlighted: studying ? session.visibleCells.first : lastTapped,
                                    onTap: recalling ? { mark($0) } : nil)
                            .frame(height: frozenBoardHeight ?? max(CGFloat(pattern.grid.rows * 48 + 26), min(CGFloat(pattern.grid.rows * 62 + 30), proxy.size.height - (compact ? 244 : 280))))
                            .onAppear {
                                frozenBoardHeight = max(CGFloat(pattern.grid.rows * 48 + 26), min(CGFloat(pattern.grid.rows * 62 + 30), proxy.size.height - (compact ? 244 : 280)))
                            }
                        if pattern.rule == .sequence {
                            if recalling { sequenceTape.frame(height: 40) }
                            else { Color.clear.frame(height: 40).accessibilityHidden(true) }
                        }
                        Spacer(minLength: 0)
                        if !compact, let message = session.message, message != "Sequence full. Undo to change." {
                            Text(message).font(.caption).foregroundStyle(Palette.navy).multilineTextAlignment(.center)
                                .padding(6).frame(maxWidth: .infinity).background(Palette.cream, in: RoundedRectangle(cornerRadius: 8))
                        }
                        controls
                    }.padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: 430, maxHeight: .infinity).frame(maxWidth: .infinity)
                }
                .accessibilityHidden(session.phase == .paused)
                if session.phase == .paused { pausePanel }
            }
        }
        .task(id: session.phase) {
            if session.phase == .studying {
                await Task.yield()
                session.studyDidBecomeVisible()
            }
        }
        .sheet(isPresented: $showHelp, onDismiss: {
            guard requestedGuidedPractice else { return }
            requestedGuidedPractice = false
            if session.hasUnsubmittedAnswer {
                leaveForGuided = true
                confirmLeave = true
            } else { openGuidedPractice() }
        }) {
            HowToPlayView {
                requestedGuidedPractice = true
                showHelp = false
            }
        }
        .confirmationDialog("Leave this round?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave", role: .destructive) { if leaveForGuided { openGuidedPractice() } else { leave() } }
            Button("Cancel", role: .cancel) { leaveForGuided = false }
        } message: { Text("Your submitted results are saved. This answer will be discarded.") }
        .onChange(of: session.phase) { _, phase in
            if phase != .recalling { flashTask?.cancel(); lastTapped = nil }

        }
        .onDisappear { flashTask?.cancel() }
    }
    private var header: some View {
        HStack(spacing: 10) {
            Button { session.pause(); AudioFeedback.shared.play(.uiTap) } label: {
                Image(systemName: "pause.fill").font(.headline).frame(width: 44, height: 44).background(Palette.cream, in: Circle())
            }.buttonStyle(.plain).accessibilityLabel("Pause")
                .disabled(session.phase == .saving || session.phase == .evaluating)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.mode.title).font(.caption.bold()).lineLimit(1)
                Text(session.levelID.map { "\($0) · \(pattern.rule.shortTitle)" } ?? pattern.rule.shortTitle).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            if let stability = session.stability { StabilityMeter(value: stability).padding(6).background(Palette.navy, in: Capsule()) }
            else { Image(systemName: pattern.rule.symbol).font(.title2) }
        }.foregroundStyle(Palette.navy).frame(minHeight: 44)
    }
    private var stageHeader: some View {
        VStack(spacing: 6) {
            HStack {
                Text(stageTitle).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                if studying && !pattern.guided {
                    if pattern.rule == .sequence { Text("Step \(session.studyStep + 1) of \(pattern.signalCount)").font(.subheadline.monospacedDigit()) }
                    else { Text("\(max(0, Double(pattern.revealMs) / 1000 * (1 - session.studyProgress)), specifier: "%.1f")s").monospacedDigit() }
                }
                if recalling { Text(pattern.rule == .sequence ? "\(inputCount)/\(pattern.signalCount) steps" : "Selected \(inputCount) · Targets \(pattern.signalCount)").font(.caption.monospacedDigit()) }
            }
            if studying && !pattern.guided { ProgressView(value: session.studyProgress).tint(Palette.blue).accessibilityHidden(true) }
            else if session.phase == .ready { Text(pattern.rule == .focus ? "Remember gold circles" : pattern.rule.instruction).font(.caption).frame(maxWidth: .infinity, alignment: .leading) }
            else if recalling && pattern.rule == .sequence {
                Text(inputCount == pattern.signalCount ? "Sequence full. Undo to change." : "Enter \(pattern.signalCount) steps to check.").font(.caption).frame(maxWidth: .infinity, alignment: .leading)
            }
        }.lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Palette.navy).padding(10).frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.cream, in: RoundedRectangle(cornerRadius: 12))
    }
    private var stageTitle: String {
        switch session.phase {
        case .ready: return session.message ?? "Ready to build?"
        case .preparing: return "Preparing…"
        case .studying: return pattern.guided ? "Guided Study" : "Watch closely"
        case .recalling: return "Your turn"
        case .saving, .evaluating: return "Saving your answer…"
        default: return "Paused"
        }
    }
    private var sequenceTape: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(session.answer.sequence.enumerated()), id: \.offset) { index, cell in
                        Text("\(index + 1) · \(pattern.grid.shortCoordinate(cell))").font(.caption.bold()).monospacedDigit()
                            .padding(8).background(Palette.cream, in: Capsule()).foregroundStyle(Palette.navy).id(index)
                            .accessibilityLabel("Step \(index + 1), \(pattern.grid.coordinate(cell))")
                    }
                }
            }.onChange(of: session.answer.sequence.count) { _, count in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.1)) { reader.scrollTo(count - 1, anchor: .trailing) }
            }
        }
    }
    @ViewBuilder private var controls: some View {
        switch session.phase {
        case .ready:
            ConstructionButton(session.message?.contains("could not be started") == true ? "Try Again" : "Start", systemImage: "play.fill", sound: false) { session.start() }
        case .studying where pattern.guided:
            ConstructionButton(pattern.rule == .sequence ? (session.studyStep + 1 >= pattern.sequence.count ? "Start Recall" : "Next Signal") : "Hide Pattern", sound: false) {
                if pattern.rule == .sequence { session.nextGuidedSignal() } else { session.hidePattern() }
            }.disabled(session.guidedAnnouncementInProgress)
        case .recalling:
            HStack(spacing: 8) {
                if pattern.rule == .sequence {
                    editButton("Undo", symbol: "arrow.uturn.backward") { session.undo() }
                }
                editButton("Clear", symbol: "eraser") { session.clear() }
                ConstructionButton("Check", systemImage: "checkmark", sound: false) { session.check() }
                    .disabled(pattern.rule == .sequence && inputCount != pattern.signalCount)
            }
        default:
            ConstructionButton("Please wait", secondary: true) {}.disabled(true)
        }
    }
    private func editButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) { Image(systemName: symbol); Text(title).font(.caption2.bold()) }
                .frame(width: 48, height: 52).foregroundStyle(Palette.cream).background(Palette.navy, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain).disabled(session.answer.isEmpty).opacity(session.answer.isEmpty ? 0.55 : 1)
    }
    private var pausePanel: some View {
        ZStack {
            Palette.navy.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    Image("wr_tower_emblem").resizable().scaledToFit().frame(width: 208, height: 98)
                    Text("Site Paused").font(.largeTitle.bold()).foregroundStyle(Palette.cream)
                    if let message = session.message { Text(message).foregroundStyle(Palette.cream).multilineTextAlignment(.center) }
                    ConstructionButton("Resume", systemImage: "play.fill") { session.resume() }
                    ConstructionButton("How to Play", secondary: true) { showHelp = true }
                    ConstructionPanel {
                        VStack(spacing: 14) {
                            settingToggle("Sound Effects", setting: .soundEffects, value: app.archive.settings.soundEffects)
                            settingToggle("Music", setting: .music, value: app.archive.settings.music)
                            settingToggle("Haptics", setting: .haptics, value: app.archive.settings.haptics)
                        }
                    }
                    ConstructionButton(session.mode == .campaign ? "Back to Map" : "Home", secondary: true) {
                        if session.hasUnsubmittedAnswer { confirmLeave = true } else { leave() }
                    }
                    if session.hasUnsubmittedAnswer {
                        ConstructionButton("Discard Answer", secondary: true) { confirmLeave = true }
                    }
                }.padding(24)
            }
        }
    }
    private func settingToggle(_ title: String, setting: GameAppModel.SettingKey, value: Bool) -> some View {
        Toggle(title, isOn: Binding(get: { value }, set: { enabled in
            var next = app.archive.settings
            switch setting {
            case .soundEffects: next.soundEffects = enabled
            case .music: next.music = enabled
            case .haptics: next.haptics = enabled
            }
            AudioFeedback.shared.configure(next)
            Task {
                await app.updateSetting(setting, enabled: enabled)
                AudioFeedback.shared.configure(app.archive.settings)
            }
        })).tint(Palette.blue)
    }
    private func mark(_ index: Int) {
        let count = session.answer.sequence.count
        session.mark(index)
        if pattern.rule == .sequence, session.answer.sequence.count > count {
            lastTapped = index
            flashTask?.cancel()
            flashTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(90))
                guard !Task.isCancelled else { return }
                lastTapped = nil
            }
        }
    }
    private func openGuidedPractice() {
        Task {
            var config = app.archive.practice(for: .recall)
            config.guided = true
            await app.savePracticeConfiguration(config)
            app.practiceSetupRule = .recall
            await app.leaveSession()
            onNavigate(.practice)
        }
    }
    private func leave() { Task { await app.leaveSession(); onNavigate(session.mode == .campaign ? .map : .home) } }
}
