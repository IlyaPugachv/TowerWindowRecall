import SwiftUI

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
    @State private var pauseCardEntered = false
    @State private var frozenBoardHeight: CGFloat?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var sequenceTextSize: CGFloat = 12
    private var pattern: Pattern { session.pattern }
    private var recalling: Bool { session.phase == .recalling }
    private var studying: Bool { session.phase == .studying }
    private var inputCount: Int { session.answer.count(for: pattern.rule) }
    private var rivetStep: RivetStep? {
        guard scenePhase == .active, app.isActive, !app.isNavigating, !showHelp, !confirmLeave else { return nil }
        switch session.phase {
        case .ready: return .roundReady
        case .recalling where session.answer.isEmpty: return .recall
        default: return nil
        }
    }
    private var rivetMessage: String {
        if recalling {
            switch pattern.rule {
            case .sequence: return "Tap the windows in the order you remember. Then tap Check."
            case .recall: return "Tap the windows you remember. Change any mark before you tap Check."
            case .focus: return "Mark only the gold circles you remember. Then tap Check."
            }
        }
        if startTitle == "Try Again" { return "Tap Try Again when you're ready to watch the pattern." }
        return "Tap Start when you're ready. " + pattern.rule.instruction
    }
    private var startTitle: String {
        session.message?.contains("could not be started") == true ? "Try Again" : "Start"
    }

    var body: some View {
        ZStack {
            SceneBackground(district: pattern.difficultyBand, animated: false)
            if let result = session.result, session.phase == .result || session.phase == .saveFailed {
                GameResultView(app: app, session: session, result: result, onNavigate: onNavigate)
            } else {
                GeometryReader { proxy in
                    if typeSize.isAccessibilitySize { accessibleGameLayout }
                    else { standardGameLayout(size: proxy.size) }
                }
                .rivetTour(step: rivetStep, app: app, message: rivetMessage)
                .opacity(session.phase == .paused ? 0 : 1)
                .allowsHitTesting(session.phase != .paused)
                .accessibilityHidden(session.phase == .paused)
                if session.phase == .paused { pausePanel.transition(.identity) }
            }
        }
        .font(.yardBody(.body))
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

    private var accessibleGameLayout: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 12) {
                        roundBriefing(compact: false)
                        facade(height: CGFloat(pattern.grid.rows * 48 + 26)).id("live-facade")
                        if pattern.rule == .sequence {
                            if recalling { sequenceTape.frame(height: sequenceTapeHeight) }
                            else { Color.clear.frame(height: sequenceTapeHeight).accessibilityHidden(true) }
                        }
                        sessionNotice
                    }.padding(.horizontal, 16).padding(.vertical, 8)
                        .frame(maxWidth: 430).frame(maxWidth: .infinity)
                }
                .rivetClipsTargets()
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: session.phase) { _, phase in
                    if phase == .studying || phase == .recalling {
                        // Keep the entire timed pattern in view after a long Ready instruction.
                        reader.scrollTo("live-facade", anchor: .top)
                    }
                }
            }
            controls
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(maxWidth: 430).frame(maxWidth: .infinity)
                .background(Palette.cream)
        }
    }

    private func standardGameLayout(size: CGSize) -> some View {
        let compact = size.height < 670
        let boardHeight = max(CGFloat(pattern.grid.rows * 48 + 26), min(CGFloat(pattern.grid.rows * 62 + 30), size.height - (compact ? 244 : 280)))
        return VStack(spacing: compact ? 5 : 12) {
            roundBriefing(compact: compact)
            facade(height: frozenBoardHeight ?? boardHeight)
                .onAppear { frozenBoardHeight = boardHeight }
            if pattern.rule == .sequence {
                if recalling { sequenceTape.frame(height: 40) }
                else { Color.clear.frame(height: 40).accessibilityHidden(true) }
            }
            Spacer(minLength: 0)
            if !compact { sessionNotice }
            controls
        }.padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: 430, maxHeight: .infinity).frame(maxWidth: .infinity)
    }

    private func facade(height: CGFloat) -> some View {
        FacadeBoard(pattern: pattern,
                    selected: Array(session.answer.selectedCells),
                    presentation: studying ? .study : recalling ? .answer : .neutral,
                    highlighted: studying ? session.visibleCells.first : lastTapped,
                    onTap: recalling ? { mark($0) } : nil)
            .frame(height: height)
    }

    @ViewBuilder private var sessionNotice: some View {
        if let message = session.message, message != "Sequence full. Undo to change.", message != stageTitle {
            Text(message).font(.yardBody(.caption)).foregroundStyle(Palette.navy).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(6).frame(maxWidth: .infinity).background(Palette.cream, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private func roundBriefing(compact: Bool) -> some View {
        VStack(spacing: 0) {
            header
            stageHeader
                .frame(height: typeSize.isAccessibilitySize ? nil : compact ? 56 : 64)
        }
        .padding(.horizontal, 12).padding(.vertical, 3)
        .arcadePanel()
    }

    private var header: some View {
        HStack(alignment: typeSize.isAccessibilitySize ? .top : .center, spacing: 10) {
            Button { session.pause(); AudioFeedback.shared.play(.uiTap) } label: {
                Image(systemName: "pause.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Palette.navy)
                    .frame(width: 34, height: 34)
                    .background(Palette.gold, in: Circle())
                    .overlay { Circle().strokeBorder(Palette.navy, lineWidth: 2) }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Pause")
                .accessibilityHint("Pause this round and open game options")
                .disabled(session.phase == .saving || session.phase == .evaluating)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.mode == .daily ? "\(session.mode.title) · \(session.title)" : session.mode.title)
                    .font(.yardBody(.caption).bold())
                Text(session.levelID.map { "\($0) · \(pattern.rule.shortTitle)" } ?? pattern.rule.shortTitle).font(.yardDisplay(.title3))
                if typeSize.isAccessibilitySize, let stability = session.stability {
                    StabilityMeter(value: stability).padding(6).background(Palette.navy, in: Capsule())
                }
            }
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.7)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize {
                if let stability = session.stability { StabilityMeter(value: stability).padding(6).background(Palette.navy, in: Capsule()) }
                else { Image(systemName: pattern.rule.symbol).font(.title3).foregroundStyle(Palette.inkBlue).accessibilityHidden(true) }
            }
        }.foregroundStyle(Palette.navy).frame(minHeight: 44)
            .padding(.trailing, 8).padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.blue.opacity(0.35)).frame(height: 1) }
    }
    private var stageHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            if session.guidedAnnouncementNeedsRetry {
                Text("Announcement interrupted. Repeat the signal to continue.")
                    .font(.yardBody(.caption).weight(.semibold)).lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                if typeSize.isAccessibilitySize {
                    Text(stageTitle).font(.yardDisplay(.title3))
                    stageStatus
                } else {
                    HStack {
                        Text(stageTitle).font(.yardDisplay(.title3)).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer()
                        stageStatus
                    }
                }
                if studying && !pattern.guided { ProgressView(value: session.studyProgress).tint(Palette.blue).accessibilityHidden(true) }
                else if session.phase == .ready { Text(pattern.rule == .focus ? "Remember gold circles" : pattern.rule.instruction).font(.yardBody(.caption)).frame(maxWidth: .infinity, alignment: .leading) }
                else if recalling && pattern.rule == .sequence {
                    Text(inputCount == pattern.signalCount ? "Sequence full. Undo to change." : "Enter \(pattern.signalCount) steps to check.").font(.yardBody(.caption)).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }.lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.7)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(Palette.navy).padding(.horizontal, 4).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private var stageStatus: some View {
        if studying && !pattern.guided {
            if pattern.rule == .sequence { Text("Step \(session.studyStep + 1) of \(pattern.signalCount)").font(.yardBody(.subheadline).monospacedDigit()) }
            else { Text("\(max(0, Double(pattern.revealMs) / 1000 * (1 - session.studyProgress)), specifier: "%.1f")s").monospacedDigit() }
        }
        if recalling {
            Text(pattern.rule == .sequence ? "\(inputCount)/\(pattern.signalCount) steps" : "Selected \(inputCount) · Targets \(pattern.signalCount)")
                .font(.yardBody(.caption).monospacedDigit())
                .contentTransition(reduceMotion ? .identity : .numericText())
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: inputCount)
        }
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
                        Text("\(index + 1) · \(pattern.grid.shortCoordinate(cell))").font(.system(size: sequenceTextSize, weight: .bold)).monospacedDigit()
                            .fixedSize(horizontal: true, vertical: true)
                            .padding(.horizontal, 9).padding(.vertical, 6)
                            .foregroundStyle(Palette.navy)
                            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 8))
                            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.navy, lineWidth: 1.5) }
                            .id(index)
                            .accessibilityLabel("Step \(index + 1), \(pattern.grid.coordinate(cell))")
                            .transition(.opacity.combined(with: .offset(x: 5)))
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: inputCount)
            }.onChange(of: session.answer.sequence.count) { _, count in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.1)) { reader.scrollTo(count - 1, anchor: .trailing) }
            }
        }
    }
    private var sequenceTapeHeight: CGFloat { max(40, sequenceTextSize * 1.4 + 16) }
    @ViewBuilder private var controls: some View {
        switch session.phase {
        case .ready:
            ConstructionButton(startTitle, systemImage: "play.fill", sound: false, rivetStep: .roundReady) {
                session.start()
                if session.phase == .preparing { app.finishRivetStep(.roundReady) }
            }
        case .studying where pattern.guided:
            if typeSize.isAccessibilitySize { VStack(spacing: 8) { guidedControls } }
            else { HStack(spacing: 8) { guidedControls } }
        case .recalling:
            HStack(spacing: 8) {
                if pattern.rule == .sequence {
                    editButton("Undo", symbol: "arrow.uturn.backward") { session.undo() }
                }
                editButton("Clear", symbol: "eraser") { session.clear() }
                ConstructionButton("Check", systemImage: typeSize.isAccessibilitySize ? nil : "checkmark", sound: false) {
                    if session.canCheck && session.answer.isEmpty { app.finishRivetStep(.recall) }
                    session.check()
                }
                .disabled(pattern.rule == .sequence && inputCount != pattern.signalCount)
            }
        default:
            ConstructionButton("Please wait", secondary: true) {}.disabled(true)
        }
    }
    @ViewBuilder private var guidedControls: some View {
        if pattern.rule == .sequence && session.guidedAnnouncementNeedsRetry {
            ConstructionButton("Repeat Signal", secondary: true, sound: false) { session.repeatGuidedSignal() }
                .disabled(session.guidedAnnouncementInProgress)
        }
        ConstructionButton(pattern.rule == .sequence ? (session.studyStep + 1 >= pattern.sequence.count ? "Start Recall" : "Next Signal") : "Hide Pattern", sound: false) {
            if pattern.rule == .sequence { session.nextGuidedSignal() } else { session.hidePattern() }
        }.disabled(session.guidedAnnouncementInProgress || session.guidedAnnouncementNeedsRetry)
    }
    private func editButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 23, weight: .semibold))
                if !typeSize.isAccessibilitySize { Text(title).font(.yardBody(.caption2).bold()) }
            }
            .frame(width: typeSize.isAccessibilitySize ? 56 : 48, height: typeSize.isAccessibilitySize ? 56 : 52)
        }
        .buttonStyle(ConstructionButtonStyle(secondary: true, rivetStep: nil))
        .accessibilityLabel(title)
        .accessibilityHint(title == "Undo" ? "Remove the last selected step" : "Remove all selections")
        .disabled(session.answer.isEmpty)
    }
    private var pausePanel: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 670
            let inset: CGFloat = compact ? 16 : 22
            let panel = RoundedRectangle(cornerRadius: 18, style: .continuous)
            ScrollView {
                VStack(spacing: 0) {
                    pauseHeading(compact: compact, inset: inset)
                    VStack(spacing: compact ? 12 : 16) {
                        if let message = session.message {
                            Text(message)
                                .font(.yardBody(.subheadline))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        pauseSettings
                        ConstructionButton("Resume", systemImage: "play.fill") { session.resume() }
                        pauseLinks
                        if session.hasUnsubmittedAnswer {
                            Button(role: .destructive) {
                                AudioFeedback.shared.play(.uiTap)
                                confirmLeave = true
                            } label: {
                                Text("Discard Answer")
                                    .font(.yardBody(.subheadline).weight(.semibold))
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                        }
                    }
                    .padding(inset)
                    .background(Palette.cream)
                }
                .foregroundStyle(Palette.navy)
                .clipShape(panel)
                .arcadePanel()
                .offset(y: pauseCardEntered || reduceMotion ? 0 : 10)
                .onAppear {
                    withAnimation(reduceMotion || scenePhase != .active ? nil : .easeOut(duration: 0.22)) {
                        pauseCardEntered = true
                    }
                }
                .onDisappear { pauseCardEntered = false }
                .frame(maxWidth: 410)
                .padding(.horizontal, compact ? 16 : 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Palette.navy.opacity(0.50).ignoresSafeArea())
    }

    private func pauseHeading(compact: Bool, inset: CGFloat) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Site Paused")
                    .font(.yardDisplay(.largeTitle))
                    .foregroundStyle(Palette.navy)
                    .accessibilityAddTraits(.isHeader)
                Text("\(session.mode.title) · \(pattern.rule.shortTitle)")
                    .font(.yardBody(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.inkBlue)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize {
                Image(decorative: "wr_onboarding_build")
                    .resizable().scaledToFit()
                    .frame(width: compact ? 68 : 82, height: compact ? 68 : 82)
            }
        }
        .padding(.horizontal, inset)
        .padding(.vertical, compact ? 14 : 18)
        .background(Palette.cream)
        .overlay(alignment: .bottom) {
            Capsule().fill(Palette.gold).frame(height: 3).padding(.horizontal, inset)
        }
    }

    private var pauseSettings: some View {
        VStack(spacing: 0) {
            settingToggle("Sound Effects", symbol: "speaker.wave.2.fill", setting: .soundEffects, value: app.archive.settings.soundEffects)
            Divider().padding(.leading, 32)
            settingToggle("Music", symbol: "music.note", setting: .music, value: app.archive.settings.music)
            Divider().padding(.leading, 32)
            settingToggle("Haptics", symbol: "hand.tap.fill", setting: .haptics, value: app.archive.settings.haptics)
        }
    }

    private var pauseLinks: some View {
        let stack = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 12))
        return stack {
            pauseLink("How to Play", symbol: "questionmark.circle") { showHelp = true }
            pauseLink(session.mode == .campaign ? "Back to Map" : "Home",
                      symbol: session.mode == .campaign ? "map" : "house") {
                if session.hasUnsubmittedAnswer { confirmLeave = true } else { leave() }
            }
        }
    }

    private func pauseLink(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            AudioFeedback.shared.play(.uiTap)
            action()
        } label: {
            Label(title, systemImage: symbol)
                .font(.yardBody(.subheadline).weight(.semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func settingToggle(_ title: String, symbol: String, setting: GameAppModel.SettingKey, value: Bool) -> some View {
        Toggle(isOn: Binding(get: { value }, set: { enabled in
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
        })) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .frame(width: 22)
                    .foregroundStyle(Palette.inkBlue)
                    .accessibilityHidden(true)
                Text(title).font(.yardBody(.body).weight(.medium))
            }
        }
        .tint(Palette.blue)
        .frame(minHeight: 48)
    }
    private func mark(_ index: Int) {
        let count = inputCount
        session.mark(index)
        if count == 0 && inputCount > 0 { app.finishRivetStep(.recall) }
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
