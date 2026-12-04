import SwiftUI

struct GameplayView: View {
    let app: GameAppModel
    let session: GameSession
    let onNavigate: (AppRoute) -> Void
    @State private var showHelp = false
    @State private var showResultReview = false
    @State private var requestedGuidedPractice = false
    @State private var pauseCardEntered = false
    @Environment(\.presentYardAlert) private var presentYardAlert
    @Environment(\.isYardAlertPresented) private var isYardAlertPresented
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var sequenceTextSize: CGFloat = 12
    private var pattern: Pattern { session.pattern }
    private var recalling: Bool { session.phase == .recalling }
    private var studying: Bool { session.phase == .studying }
    private var showingResult: Bool {
        session.result != nil && (session.phase == .result || session.phase == .saveFailed)
    }
    private var screenMotion: Animation? {
        reduceMotion || scenePhase != .active ? nil : .easeInOut(duration: 0.20)
    }
    private var inputCount: Int { session.answer.count(for: pattern.rule) }
    private var rivetStep: RivetStep? {
        guard scenePhase == .active, app.isActive, !app.isNavigating, !showHelp else { return nil }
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
            SceneBackground(district: pattern.difficultyBand,
                            animated: !studying && session.phase != .paused,
                            paused: showHelp || showResultReview || isYardAlertPresented,
                            motionSpeed: 0.35, showsYardMotion: true)
            // Only the round interface is replaced; the harbor keeps its position and animation clock.
            ZStack {
                roundContent
                    .id(ObjectIdentifier(session))
                    .transition(.opacity)
                    .allowsHitTesting(app.session === session)
                    .accessibilityHidden(app.session !== session)
            }
            .animation(screenMotion, value: ObjectIdentifier(session))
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
                confirmLeaving(forGuidedPractice: true)
            } else { openGuidedPractice() }
        }) {
            HowToPlayView {
                requestedGuidedPractice = true
                showHelp = false
            }
        }
        .onChange(of: ObjectIdentifier(session)) { _, _ in
            pauseCardEntered = false
            showHelp = false
            showResultReview = false
            requestedGuidedPractice = false
        }
        .onDisappear {
            session.cancelResumeCountdown()
        }
    }

    private var roundContent: some View {
        ZStack {
            if let result = session.result, showingResult {
                GameResultView(app: app, session: session, result: result, onNavigate: onNavigate,
                               review: $showResultReview)
                    .zIndex(1)
                    .transition(.opacity)
            } else {
                ZStack {
                    if session.phase == .paused {
                        if let seconds = session.resumeCountdown {
                            countdownOverlay(seconds: seconds)
                        } else {
                            pausePanel.transition(.identity)
                        }
                    } else {
                        GeometryReader { proxy in
                            if typeSize > .large || proxy.size.height < minimumLayoutHeight || showsSessionNotice {
                                accessibleGameLayout
                            } else { standardGameLayout(size: proxy.size) }
                        }
                        .rivetTour(step: rivetStep, app: app, message: rivetMessage)
                    }
                }
                .zIndex(0)
                .transition(.opacity)
            }
        }
        // Ready, study, recall and pause retain their immediate signal and privacy changes.
        .animation(reduceMotion || scenePhase != .active ? nil : .easeInOut(duration: 0.18),
                   value: showingResult)
    }

    private var accessibleGameLayout: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 12) {
                        roundBriefing(compact: false, flexible: true)
                        facade.frame(height: CGFloat(pattern.grid.rows * 56 + 70)).id("live-facade")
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
            actionDock
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(maxWidth: 430).frame(maxWidth: .infinity)
        }
    }

    private var minimumLayoutHeight: CGFloat {
        CGFloat(pattern.grid.rows * 44 + (pattern.grid.rows - 1) * 6 + 70 + 326)
    }

    private func standardGameLayout(size: CGSize) -> some View {
        let compact = size.height < 760
        return VStack(spacing: compact ? 10 : 14) {
            roundBriefing(compact: compact)
            facade.frame(maxWidth: .infinity, maxHeight: .infinity)
            actionDock
        }
        .padding(.horizontal, 20)
        .padding(.vertical, compact ? 8 : 10)
        .frame(maxWidth: 450, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
    }

    private var facade: some View {
        FacadeBoard(pattern: pattern,
                    selected: Array(session.answer.selectedCells),
                    presentation: studying ? .study : recalling ? .answer : .neutral,
                    highlighted: studying ? session.visibleCells.first : session.latestTappedCell,
                    signalNumber: studying && pattern.rule == .sequence ? session.studyStep + 1 : nil,
                    expanded: true,
                    onTap: recalling ? { mark($0) } : nil)
            // Screen crossfades must never fade a timed signal into or out of a window.
            .transaction { $0.animation = nil }
    }

    private var actionDock: some View {
        VStack(spacing: 8) {
            if pattern.rule == .sequence {
                if recalling {
                    sequenceTape.frame(height: sequenceTapeHeight)
                } else {
                    controlHint.frame(minHeight: sequenceTapeHeight)
                }
            } else {
                controlHint.frame(height: typeSize > .xLarge ? nil : max(22, sequenceTextSize * 1.5 + 4))
            }
            sessionNotice
            controls.frame(minHeight: 52)
        }
        .padding(12)
        .arcadePanel(radius: 18)
    }

    private var controlHint: some View {
        Label {
            Text(controlHintText).font(.yardBody(.caption))
        } icon: {
            Image(systemName: recalling ? "hand.tap.fill" : studying ? "eye.fill" : "square.grid.3x3.fill")
                .foregroundStyle(Palette.gold)
        }
        .foregroundStyle(Palette.cream)
        .multilineTextAlignment(.center)
        .lineLimit(typeSize > .xLarge ? nil : 1)
        .minimumScaleFactor(typeSize > .xLarge ? 1 : 0.8)
        .frame(maxWidth: .infinity)
    }

    private var controlHintText: String {
        if recalling { return "Tap again to unmark · Check to submit" }
        if studying {
            return pattern.guided ? "Advance when you’re ready" : "Your turn begins when the lights go out"
        }
        return "\(pattern.grid.title) facade · \(pattern.signalCount) signals"
    }

    private var showsSessionNotice: Bool {
        guard let message = session.message else { return false }
        return message != "Sequence full. Undo to change." && message != stageTitle
    }

    @ViewBuilder private var sessionNotice: some View {
        if showsSessionNotice, let message = session.message {
            Text(message).font(.yardBody(.caption)).foregroundStyle(Palette.cream).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(6).frame(maxWidth: .infinity).background(Palette.panel, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private func roundBriefing(compact: Bool, flexible: Bool = false) -> some View {
        VStack(spacing: compact ? 10 : 14) {
            header
                .padding(10)
                .arcadePanel(radius: 18)
            stageHeader
                .frame(height: flexible ? nil : compact ? 88 : 96)
                .arcadePanel(radius: 18)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Button { session.pause(); AudioFeedback.shared.buttonTap() } label: {
                Image(systemName: "pause.fill")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Palette.navy)
                    .frame(width: 44, height: 44)
                    .background(Palette.gold, in: RoundedRectangle(cornerRadius: 13))
                    .contentShape(Rectangle())
            }
            .buttonStyle(GameWindowPressStyle())
            .accessibilityLabel("Pause")
            .accessibilityHint("Pause this round and open game options")
            .disabled(session.phase == .saving || session.phase == .evaluating)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.mode == .daily ? session.title : session.mode.title)
                    .font(.yardBody(.caption).weight(.semibold))
                    .foregroundStyle(Palette.sky)
                Text(session.levelID.map { "\($0) · \(pattern.rule.shortTitle)" } ?? pattern.rule.shortTitle)
                    .font(.yardDisplay(.title2))
                if typeSize.isAccessibilitySize, let stability = session.stability {
                    StabilityMeter(value: stability).padding(.top, 5)
                }
            }
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.75)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize {
                if let stability = session.stability {
                    VStack(alignment: .trailing, spacing: 5) {
                        Text("STABILITY").font(.yardBody(.caption2).weight(.semibold))
                            .foregroundStyle(Palette.cream.opacity(0.8))
                        StabilityMeter(value: stability)
                    }
                } else {
                    Image(systemName: pattern.rule.symbol).font(.title2)
                        .foregroundStyle(Palette.gold).accessibilityHidden(true)
                }
            }
        }
        .foregroundStyle(Palette.cream)
        .frame(minHeight: 44)
    }

    private var stageHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            if session.guidedAnnouncementNeedsRetry {
                Text("Announcement interrupted. Repeat the signal to continue.")
                    .font(.yardBody(.caption).weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(stageTitle).font(.yardDisplay(.title3))
                            .foregroundStyle(recalling ? Palette.gold : Palette.cream)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                            .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.8)
                        RivetRoundCue(session: session)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    stageStatus
                }
                GeometryReader { track in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Palette.night)
                        Capsule().fill(studying ? Palette.sky : Palette.gold)
                            .frame(width: track.size.width * CGFloat(phaseProgress ?? 0))
                    }
                }
                .frame(height: 4)
                .opacity(phaseProgress == nil ? 0 : 1)
                .accessibilityHidden(true)
            }
        }
        .foregroundStyle(Palette.cream)
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private var stageStatus: some View {
        VStack(spacing: 0) {
            Text(stageValue).font(.yardDisplay(.title2)).monospacedDigit()
                .foregroundStyle(Palette.gold)
                .lineLimit(1).minimumScaleFactor(0.75)
                .contentTransition(reduceMotion || studying ? .identity : .numericText())
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: inputCount)
            Text(stageValueLabel).font(.yardBody(.caption2).weight(.semibold))
                .foregroundStyle(Palette.cream)
        }
        .frame(minWidth: 60)
        .padding(.horizontal, 5).padding(.vertical, 4)
        .background(Palette.night.opacity(0.65), in: RoundedRectangle(cornerRadius: 11))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(stageValue) \(stageValueLabel.lowercased())")
    }

    private var stageValue: String {
        if recalling { return "\(inputCount)/\(pattern.signalCount)" }
        if studying && pattern.rule == .sequence { return "\(session.studyStep + 1)/\(pattern.signalCount)" }
        if studying && !pattern.guided {
            return String(format: "%.1fs", max(0, Double(pattern.revealMs) / 1000 * (1 - session.studyProgress)))
        }
        return "\(pattern.signalCount)"
    }

    private var stageValueLabel: String {
        if recalling { return pattern.rule == .sequence ? "STEPS" : "SELECTED" }
        if studying && pattern.rule == .sequence { return "STEP" }
        return studying && !pattern.guided ? "LEFT" : "TARGETS"
    }

    private var phaseProgress: Double? {
        let total = Double(max(1, pattern.signalCount))
        if recalling { return min(1, Double(inputCount) / total) }
        guard studying else { return nil }
        if !pattern.guided { return 1 - session.studyProgress }
        return pattern.rule == .sequence ? min(1, Double(session.studyStep + 1) / total) : nil
    }
    private var stageTitle: String {
        switch session.phase {
        case .ready: return startTitle == "Try Again" ? "Try the round again" : "Ready to build?"
        case .preparing: return "Preparing…"
        case .studying: return pattern.guided ? "Guided Study" : "Watch closely"
        case .recalling: return "Your turn"
        case .evaluating: return "Checking your answer…"
        case .saving: return "Saving your answer…"
        default: return "Paused"
        }
    }
    private var sequenceTape: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if session.answer.sequence.isEmpty {
                        Text("Your sequence appears here").font(.yardBody(.caption))
                            .foregroundStyle(Palette.cream.opacity(0.8)).padding(.vertical, 8)
                    }
                    ForEach(Array(session.answer.sequence.enumerated()), id: \.offset) { index, cell in
                        Text("\(index + 1) · \(pattern.grid.shortCoordinate(cell))").font(.custom("Barlow-SemiBold", fixedSize: sequenceTextSize)).monospacedDigit()
                            .fixedSize(horizontal: true, vertical: true)
                            .padding(.horizontal, 9).padding(.vertical, 6)
                            .foregroundStyle(Palette.navy)
                            .background(Palette.gold, in: RoundedRectangle(cornerRadius: 8))
                            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.sky.opacity(0.55), lineWidth: 1.5) }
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
            ConstructionButton(startTitle, sound: false, rivetStep: .roundReady, usesGoldArtwork: true) {
                session.start()
                if session.phase == .preparing { app.finishRivetStep(.roundReady) }
            }
        case .studying where pattern.guided:
            if typeSize > .large {
                VStack(spacing: 8) { guidedControls }
            } else {
                HStack(spacing: 8) { guidedControls }
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        case .recalling:
            HStack(spacing: 8) {
                if pattern.rule == .sequence {
                    editButton("Undo", symbol: "arrow.uturn.backward") { session.undo() }
                }
                editButton("Clear", symbol: "eraser") { session.clear() }
                ConstructionButton("Check", sound: false, usesGoldArtwork: true) {
                    if session.canCheck && session.answer.isEmpty { app.finishRivetStep(.recall) }
                    session.check()
                }
                .disabled(!session.canCheck)
            }
            .lineLimit(1).minimumScaleFactor(0.75)
        case .studying:
            Label("Watch the windows", systemImage: "eye.fill")
                .font(.yardDisplay(.title3)).foregroundStyle(Palette.sky)
                .frame(maxWidth: .infinity, minHeight: 52)
        default:
            Label("Preparing your next move", systemImage: "hourglass")
                .font(.yardDisplay(.title3)).foregroundStyle(Palette.cream)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
    }
    @ViewBuilder private var guidedControls: some View {
        if pattern.rule == .sequence && session.guidedAnnouncementNeedsRetry {
            ConstructionButton("Repeat Signal", secondary: true, sound: false) { session.repeatGuidedSignal() }
                .disabled(session.guidedAnnouncementInProgress)
        }
        ConstructionButton(pattern.rule == .sequence ? (session.studyStep + 1 >= pattern.sequence.count ? "Start Recall" : "Next Signal") : "Hide Pattern", sound: false, usesGoldArtwork: true) {
            if pattern.rule == .sequence { session.nextGuidedSignal() } else { session.hidePattern() }
        }.disabled(session.guidedAnnouncementInProgress || session.guidedAnnouncementNeedsRetry)
    }
    private func editButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ViewThatFits(in: .horizontal) {
                Label(title, systemImage: symbol).fixedSize(horizontal: true, vertical: false)
                Text(title)
            }
            .font(.yardDisplay(.title3))
            .padding(.horizontal, 8)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(ConstructionButtonStyle(secondary: true, rivetStep: nil))
        .accessibilityLabel(title)
        .accessibilityHint(title == "Undo" ? "Remove the last selected step" : "Remove all selections")
        .disabled(session.answer.isEmpty)
    }
    private func countdownOverlay(seconds: Int) -> some View {
        VStack(spacing: 4) {
            Text("Get ready")
                .font(.yardBody(.headline))
                .foregroundStyle(Palette.cream)
            Text(verbatim: String(seconds))
                .font(.custom("BarlowCondensed-Bold", size: 72, relativeTo: .largeTitle))
                .monospacedDigit()
                .foregroundStyle(Palette.gold)
                .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: seconds)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 16)
        .arcadePanel(radius: 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.navy.opacity(0.50).ignoresSafeArea())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Resuming in \(seconds)")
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
                        ConstructionButton("Resume", usesGoldArtwork: true) { session.resume() }
                        pauseLinks
                        if session.hasUnsubmittedAnswer {
                            Button(role: .destructive) {
                                AudioFeedback.shared.buttonTap()
                                confirmLeaving()
                            } label: {
                                Text("Discard Answer")
                                    .font(.yardBody(.subheadline).weight(.semibold))
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                        }
                    }
                    .padding(inset)
                    .background(Palette.panel)
                }
                .foregroundStyle(Palette.cream)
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
        VStack(alignment: .leading, spacing: 5) {
            Text("Site Paused")
                .font(.yardDisplay(.largeTitle))
                .accessibilityAddTraits(.isHeader)
            Text("\(session.mode.title) · \(pattern.rule.shortTitle)")
                .font(.yardBody(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.sky)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, inset)
        .padding(.vertical, compact ? 14 : 18)
        .background(Palette.panelTop)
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
                if session.hasUnsubmittedAnswer { confirmLeaving() } else { leave() }
            }
        }
    }

    private func pauseLink(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            AudioFeedback.shared.buttonTap()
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
            case .rivetHints: next.rivetHints = enabled
            }
            AudioFeedback.shared.configure(next)
            AudioFeedback.shared.choiceChanged()
            Task {
                await app.updateSetting(setting, enabled: enabled)
                AudioFeedback.shared.configure(app.archive.settings)
            }
        })) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .frame(width: 22)
                    .foregroundStyle(Palette.sky)
                    .accessibilityHidden(true)
                Text(title).font(.yardBody(.body).weight(.medium))
            }
        }
        .tint(Palette.sky)
        .frame(minHeight: 48)
    }
    private func mark(_ index: Int) {
        let count = inputCount
        session.mark(index)
        if count == 0 && inputCount > 0 { app.finishRivetStep(.recall) }
    }
    private func confirmLeaving(forGuidedPractice: Bool = false) {
        presentYardAlert(YardAlert(title: "Leave this round?",
                                   message: "Your submitted results are saved. This answer will be discarded.",
                                   symbol: "exclamationmark.triangle.fill", confirmTitle: "Leave",
                                   cancelTitle: "Cancel", isDestructive: true) {
            if forGuidedPractice { openGuidedPractice() } else { leave() }
        })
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
