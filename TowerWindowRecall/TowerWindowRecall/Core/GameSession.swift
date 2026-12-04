import Foundation
import Observation
import UIKit

@MainActor @Observable
final class GameSession {
    let mode: GameMode
    let levelID: String?
    let daily: DailyBlueprintInfo?
    private(set) var pattern: Pattern
    private(set) var answer = PlayerAnswer()
    private(set) var phase: RoundPhase = .ready
    private(set) var resumeCountdown: Int?
    private(set) var result: AttemptResult?
    private(set) var message: String?
    private(set) var visibleCells: Set<Int> = []
    private(set) var distractorCells: Set<Int> = []
    private(set) var studyStep = 0
    private(set) var studyProgress: Double = 0
    private(set) var latestTappedCell: Int?
    private(set) var guidedAnnouncementInProgress = false
    private(set) var guidedAnnouncementNeedsRetry = false
    let practiceConfiguration: PracticeConfiguration?
    var onFeedback: ((String) -> Void)?
    @ObservationIgnored private unowned let app: GameAppModel
    @ObservationIgnored private var roundID = UUID()
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var feedbackTask: Task<Void, Never>?
    @ObservationIgnored private var flashTask: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var studyBegan = false
    @ObservationIgnored private var pausedPhase: RoundPhase = .ready
    @ObservationIgnored private var resumeTask: Task<Void, Never>?
    @ObservationIgnored private var requiresFreshPattern = false
    @ObservationIgnored private var announcementObserver: NSObjectProtocol?
    @ObservationIgnored private var voiceOverObserver: NSObjectProtocol?
    @ObservationIgnored private var guidedAnnouncementToken = UUID()
    @ObservationIgnored private var guidedAnnouncementTask: Task<Void, Never>?
    @ObservationIgnored private var saveInFlight = false
    @ObservationIgnored private var pendingVictoryPresentationID: UUID?

    init(app: GameAppModel, mode: GameMode, levelID: String? = nil, pattern: Pattern,
         practiceConfiguration: PracticeConfiguration? = nil, daily: DailyBlueprintInfo? = nil) {
        self.app = app
        self.mode = mode
        self.levelID = levelID
        self.daily = daily
        self.pattern = pattern
        self.practiceConfiguration = practiceConfiguration
    }
    convenience init(app: GameAppModel, draft: RoundDraft) {
        self.init(app: app, mode: draft.mode, levelID: draft.levelID, pattern: draft.pattern,
                  practiceConfiguration: draft.practiceConfiguration, daily: draft.daily)
        roundID = draft.roundID
        answer = draft.answer
        revision = draft.revision
        phase = draft.phase
        if mode == .practice, let config = draft.practiceConfiguration {
            app.restorePracticeSession(config, streak: draft.practiceStreak)
        }
    }
    convenience init(app: GameAppModel, result: AttemptResult) {
        var config: PracticeConfiguration?
        if result.mode == .practice {
            var value = app.archive.practice(for: result.rule)
            value.grid = result.pattern.grid
            value.targetCount = max(1, result.pattern.targetCells.count)
            value.sequenceLength = max(2, result.pattern.sequence.count)
            value.distractorCount = max(1, result.pattern.distractorCells.count)
            value.revealMs = result.rule == .sequence ? 4000 : result.pattern.revealMs
            value.guided = result.pattern.guided
            value.tempo = SequenceTempo.allCases.first { $0.pulseOnMs == result.pattern.pulseOnMs && $0.pulseGapMs == result.pattern.pulseGapMs } ?? .normal
            config = value
        }
        self.init(app: app, mode: result.mode, levelID: result.levelID, pattern: result.pattern,
                  practiceConfiguration: config, daily: result.daily)
        self.result = result
        roundID = result.roundID
        answer = result.answer
        phase = .result
        if mode == .practice, let config { app.restorePracticeSession(config, streak: result.streak) }
    }

    var stability: Int? {
        if phase == .result { return result?.remainingStability }
        switch mode {
        case .campaign: return levelID.flatMap { app.archive.activeCampaignBuilds[$0]?.stability }
        case .endless: return app.archive.endlessRun?.stability
        case .practice, .daily: return nil
        }
    }
    var canCheck: Bool { phase == .recalling && (pattern.rule != .sequence || answer.sequence.count == pattern.sequence.count) }
    var canEdit: Bool { phase == .recalling }
    var canUndo: Bool { canEdit && !answer.isEmpty }
    var isGuided: Bool { pattern.guided }
    var hasUnsubmittedAnswer: Bool { phase == .recalling || (phase == .paused && pausedPhase == .recalling) }
    var sequenceFull: Bool { pattern.rule == .sequence && answer.sequence.count == pattern.sequence.count }
    var title: String { daily?.title ?? levelID.flatMap { app.catalog?.level($0)?.title } ?? mode.title }
    var districtNumber: Int { pattern.difficultyBand }
    var selectedCount: Int { answer.count(for: pattern.rule) }

    func hasPendingVictoryPresentation(for roundID: UUID) -> Bool {
        pendingVictoryPresentationID == roundID
    }

    /// Only a result committed by this live session can claim the victory entrance.
    func consumeVictoryPresentation(for roundID: UUID) -> Bool {
        guard phase == .result, let result, result.success,
              result.roundID == roundID, hasPendingVictoryPresentation(for: roundID) else { return false }
        pendingVictoryPresentationID = nil
        return true
    }

    private func emit(_ event: String) {
        guard app.isActive else { return }
        if let onFeedback { onFeedback(event) } else { app.onFeedback?(event) }
    }
    private func draft(phase: RoundPhase? = nil) -> RoundDraft {
        RoundDraft(roundID: roundID, mode: mode, levelID: levelID,
                   buildID: levelID.flatMap { app.archive.activeCampaignBuilds[$0]?.buildID },
                   runID: mode == .endless ? app.archive.endlessRun?.runID : nil,
                   phase: phase ?? self.phase, pattern: pattern, answer: answer,
                   practiceConfiguration: practiceConfiguration, revision: revision, practiceStreak: app.practiceStreak,
                   daily: daily)
    }
    private func persistAnswer() {
        revision += 1
        app.enqueueDraft(draft(phase: .recalling))
    }

    func start() {
        guard phase == .ready, app.isActive else { return }
        if mode == .campaign, let levelID, app.archive.activeCampaignBuilds[levelID]?.status != .active { return }
        if mode == .endless, app.archive.endlessRun?.status != .active { return }
        phase = .preparing
        message = nil
        result = nil
        pendingVictoryPresentationID = nil
        answer = PlayerAnswer()
        roundID = UUID()
        revision = 0
        studyBegan = false
        studyStep = 0
        studyProgress = 0
        let token = UUID()
        generation = token
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            do {
                if self.requiresFreshPattern {
                    self.pattern = try self.freshPattern()
                    self.requiresFreshPattern = false
                }
                await self.app.flushWrites()
                guard self.generation == token && self.phase == .preparing else { return }
                let saved = try await self.app.store.saveDraft(self.draft(phase: .preparing), starting: true)
                self.app.adopt(saved)
                guard self.generation == token && self.phase == .preparing else { return }
                self.emit("music_study")
                self.emit("wr_sfx_round_start")
                try await Task.sleep(for: .milliseconds(260))
                guard self.generation == token && self.phase == .preparing && self.app.isActive else { return }
                self.phase = .studying
                self.showInitialSignals()
                // The SwiftUI board calls studyDidBecomeVisible after this state has entered its view tree.
            } catch is CancellationError {
                return
            } catch {
                guard self.generation == token else { return }
                self.phase = .ready
                self.message = "This round could not be started. Try again."
                self.emit("haptic_error")
            }
        }
    }

    private func showInitialSignals() {
        if pattern.rule == .sequence {
            visibleCells = Set(pattern.sequence.prefix(1))
            distractorCells = []
        } else {
            visibleCells = Set(pattern.targetCells)
            distractorCells = Set(pattern.distractorCells)
        }
    }

    func studyDidBecomeVisible() {
        guard phase == .studying, !studyBegan, app.isActive else { return }
        studyBegan = true
        if pattern.guided {
            if pattern.rule == .sequence { announceGuidedSignal() }
            else { announce("Study the visible signals. Choose Hide Pattern when ready.") }
            return
        }
        let token = generation
        let clock = ContinuousClock()
        let started = clock.now
        let end = started.advanced(by: .milliseconds(pattern.durationMs))
        announce(pattern.rule == .sequence ? "Watch the light sequence." : "Remember the windows.")
        task = Task { [weak self] in
            guard let self else { return }
            do {
                while clock.now < end {
                    guard self.generation == token && self.phase == .studying && self.app.isActive else { return }
                    let now = clock.now
                    let elapsed = started.duration(to: now)
                    let milliseconds = Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15
                    self.studyProgress = min(1, milliseconds / Double(self.pattern.durationMs))
                    var wake = min(end, now.advanced(by: .milliseconds(33)))
                    if self.pattern.rule == .sequence {
                        let cycle = self.pattern.pulseOnMs + self.pattern.pulseGapMs
                        let step = min(self.pattern.sequence.count - 1, Int(milliseconds) / cycle)
                        self.studyStep = step
                        let within = Int(milliseconds) % cycle
                        self.visibleCells = within < self.pattern.pulseOnMs ? [self.pattern.sequence[step]] : []
                        let nextEdge = step * cycle + (within < self.pattern.pulseOnMs ? self.pattern.pulseOnMs : cycle)
                        wake = min(wake, started.advanced(by: .milliseconds(nextEdge)))
                    }
                    // Refresh the progress bar at 30 Hz, with exact deadlines for signal edges.
                    try await clock.sleep(until: wake)
                }
                guard self.generation == token && self.phase == .studying else { return }
                self.beginRecall()
            } catch { /* Cancellation hides signals synchronously in pause/cancel. */ }
        }
    }

    func hidePattern() {
        guard phase == .studying && pattern.guided && pattern.rule != .sequence else { return }
        beginRecall()
    }
    func nextGuidedSignal() {
        guard phase == .studying && pattern.guided && pattern.rule == .sequence,
              !guidedAnnouncementInProgress && !guidedAnnouncementNeedsRetry else { return }
        if studyStep + 1 < pattern.sequence.count {
            studyStep += 1
            visibleCells = [pattern.sequence[studyStep]]
            announceGuidedSignal()
        } else { beginRecall() }
    }
    func repeatGuidedSignal() {
        guard phase == .studying && pattern.guided && pattern.rule == .sequence,
              guidedAnnouncementNeedsRetry && !guidedAnnouncementInProgress else { return }
        announceGuidedSignal()
    }
    private func announceGuidedSignal() {
        guard phase == .studying && pattern.guided && pattern.rule == .sequence && app.isActive else { return }
        guard UIAccessibility.isVoiceOverRunning else {
            guidedAnnouncementInProgress = false
            guidedAnnouncementNeedsRetry = false
            return
        }
        guidedAnnouncementInProgress = true
        // Keep the retry control and its explanation in the accessibility tree
        // so starting speech does not invalidate VoiceOver's focused element.
        guidedAnnouncementTask?.cancel()
        if let announcementObserver { NotificationCenter.default.removeObserver(announcementObserver) }
        announcementObserver = nil
        let token = UUID()
        guidedAnnouncementToken = token
        let roundGeneration = generation
        let announcedStep = studyStep
        let announcement = "Step \(studyStep + 1) of \(pattern.sequence.count). \(pattern.grid.coordinate(pattern.sequence[studyStep]))."
        if voiceOverObserver == nil {
            voiceOverObserver = NotificationCenter.default.addObserver(forName: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.generation == roundGeneration, self.phase == .studying,
                          !UIAccessibility.isVoiceOverRunning else { return }
                    self.guidedAnnouncementTask?.cancel()
                    self.guidedAnnouncementTask = nil
                    self.guidedAnnouncementToken = UUID()
                    if let observer = self.announcementObserver { NotificationCenter.default.removeObserver(observer) }
                    self.announcementObserver = nil
                    self.guidedAnnouncementInProgress = false
                    self.guidedAnnouncementNeedsRetry = false
                }
            }
        }
        guidedAnnouncementTask = Task { [weak self] in
            // Let SwiftUI publish the signal, disabled controls and button-release
            // animation before queueing speech behind the current VoiceOver focus.
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            guard let self, self.generation == roundGeneration,
                  self.guidedAnnouncementToken == token, self.phase == .studying,
                  self.studyStep == announcedStep, self.app.isActive,
                  UIAccessibility.isVoiceOverRunning else { return }
            self.guidedAnnouncementTask = nil
            self.postGuidedAnnouncement(announcement, token: token, roundGeneration: roundGeneration, step: announcedStep)
        }
    }
    private func postGuidedAnnouncement(_ announcement: String, token: UUID, roundGeneration: UUID, step: Int) {
        announcementObserver = NotificationCenter.default.addObserver(forName: UIAccessibility.announcementDidFinishNotification, object: nil, queue: .main) { [weak self] notification in
            let value = notification.userInfo?[UIAccessibility.announcementStringValueUserInfoKey]
            guard let completed = (value as? String) ?? (value as? NSAttributedString)?.string,
                  completed == announcement else { return }
            let succeeded = notification.userInfo?[UIAccessibility.announcementWasSuccessfulUserInfoKey] as? Bool ?? false
            Task { @MainActor [weak self] in
                guard let self, self.generation == roundGeneration,
                      self.guidedAnnouncementToken == token, self.phase == .studying,
                      self.studyStep == step else { return }
                if let observer = self.announcementObserver { NotificationCenter.default.removeObserver(observer) }
                self.announcementObserver = nil
                self.guidedAnnouncementTask?.cancel()
                self.guidedAnnouncementTask = nil
                self.guidedAnnouncementInProgress = false
                self.guidedAnnouncementNeedsRetry = !succeeded && UIAccessibility.isVoiceOverRunning
            }
        }
        // VoiceOver can drop a queued announcement during a focus change without a completion.
        // Offer replay in that case, while still accepting a slow reader's eventual completion.
        guidedAnnouncementTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(18)) } catch { return }
            guard let self, self.guidedAnnouncementToken == token, self.generation == roundGeneration,
                  self.phase == .studying, self.studyStep == step else { return }
            self.guidedAnnouncementInProgress = false
            self.guidedAnnouncementNeedsRetry = UIAccessibility.isVoiceOverRunning
            self.guidedAnnouncementTask = nil
        }
        announce(announcement, queued: true)
    }
    private func beginRecall() {
        visibleCells = []
        distractorCells = []
        studyProgress = 1
        clearAnnouncement()
        phase = .recalling
        persistAnswer()
        emit("music_recall")
        emit("wr_sfx_recall_ready")
        announce("Pattern hidden. Enter your answer.")
    }

    func mark(_ index: Int) {
        guard phase == .recalling, (0..<pattern.grid.cellCount).contains(index) else { return }
        if pattern.rule == .sequence {
            guard answer.sequence.count < pattern.sequence.count else {
                message = "Sequence full. Undo to change."
                emit("haptic_warning")
                announce(message!)
                return
            }
            answer.sequence.append(index)
            latestTappedCell = index
            flashTask?.cancel()
            flashTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(110))
                guard !Task.isCancelled else { return }
                self?.latestTappedCell = nil
            }
            emit("wr_sfx_mark")
            announce("Step \(answer.sequence.count), \(pattern.grid.coordinate(index)). \(answer.sequence.count) of \(pattern.sequence.count) entered.")
        } else if answer.selectedCells.contains(index) {
            answer.selectedCells.remove(index)
            emit("wr_sfx_unmark")
        } else {
            answer.selectedCells.insert(index)
            emit("wr_sfx_mark")
        }
        emit("haptic_light")
        message = sequenceFull ? "Sequence full. Undo to change." : nil
        persistAnswer()
    }
    func undo() {
        guard phase == .recalling && pattern.rule == .sequence && !answer.sequence.isEmpty else { return }
        answer.sequence.removeLast()
        message = nil
        emit("wr_sfx_unmark")
        emit("haptic_light")
        persistAnswer()
    }
    func clear() {
        guard phase == .recalling && !answer.isEmpty else { return }
        answer = PlayerAnswer()
        message = nil
        emit("wr_sfx_unmark")
        emit("haptic_light")
        persistAnswer()
    }

    func check() {
        guard canCheck else { return }
        // Lock editing before evaluating or scheduling any asynchronous work.
        phase = .evaluating
        emit("wr_sfx_check")
        clearAnnouncement()
        result = AttemptEvaluator.evaluate(draft(), date: Date(), contentVersion: app.archive.contentVersion)
        saveResult()
    }
    func retrySaving() {
        guard phase == .saveFailed && result != nil else { return }
        saveResult()
    }
    private func saveResult() {
        guard let staged = result, !saveInFlight else { return }
        saveInFlight = true
        pendingVictoryPresentationID = nil
        phase = .saving
        let presentationGeneration = generation
        task = Task { [weak self] in
            guard let self else { return }
            defer { self.saveInFlight = false }
            await self.app.flushWrites()
            do {
                let committed = try await self.app.store.apply(staged, practiceStreak: self.app.practiceStreak)
                self.app.adopt(committed)
                guard let result = committed.pendingResultPresentation?.roundID == staged.roundID ? committed.pendingResultPresentation : committed.attempts.last(where: { $0.roundID == staged.roundID }) else {
                    self.message = "This result was already saved."
                    self.phase = .result
                    return
                }
                self.result = result
                self.pendingVictoryPresentationID = result.success && self.generation == presentationGeneration && !Task.isCancelled
                    ? result.roundID : nil
                self.phase = .result
                self.message = nil
                if self.mode == .practice { self.app.setPracticeStreak(result.streak) }
                self.playResultFeedback(result)
                self.announce(result.title)
            } catch {
                self.phase = .saveFailed
                self.message = "Result could not be saved."
                self.emit("haptic_error")
            }
        }
    }
    private func playResultFeedback(_ result: AttemptResult) {
        guard app.isActive else { return }
        emit("music_menu")
        if result.collapsed {
            emit("wr_sfx_collapse")
            emit("haptic_error")
        } else if !result.success {
            if mode != .daily { emit("wr_sfx_stability_crack") }
            emit("haptic_warning")
        } else {
            emit("haptic_success")
            let buildsFloor = result.firstCompletion || mode == .endless
            feedbackTask?.cancel()
            feedbackTask = Task { [weak self] in
                guard let self, !Task.isCancelled, self.app.isActive, self.phase == .result else { return }
                if buildsFloor {
                    self.emit("wr_sfx_crane_lift")
                    try? await Task.sleep(for: .milliseconds(430))
                    guard !Task.isCancelled, self.app.isActive, self.phase == .result else { return }
                    self.emit("wr_sfx_floor_settle")
                    self.emit("haptic_settle")
                    try? await Task.sleep(for: .milliseconds(200))
                }
                guard !Task.isCancelled, self.app.isActive, self.phase == .result else { return }
                if result.completedDistrictID != nil { self.emit("wr_sfx_district_complete") }
                else if result.newRecord { self.emit("wr_sfx_new_record") }
            }
        }
    }

    func pause(interruption: Bool = false) {
        cancelResumeCountdown()
        guard phase != .result && phase != .saveFailed && phase != .saving && phase != .evaluating else {
            if interruption { feedbackTask?.cancel(); clearAnnouncement() }
            return
        }
        guard phase != .paused else { return }
        let previous = phase
        generation = UUID()
        task?.cancel()
        flashTask?.cancel()
        visibleCells = []
        distractorCells = []
        latestTappedCell = nil
        clearAnnouncement()
        if previous == .studying || previous == .preparing {
            pausedPhase = .ready
            requiresFreshPattern = mode == .endless || mode == .practice
            answer = PlayerAnswer()
            message = "Pattern interrupted. Start again when ready."
        } else {
            pausedPhase = previous == .recalling ? .recalling : .ready
            if previous == .recalling { persistAnswer() }
        }
        // The scene mask covers the board while inactive. Interrupted study returns
        // to Ready without an extra Resume step; a saved answer still requires Resume.
        // A manual pause always keeps its explicit pause menu.
        phase = interruption && pausedPhase == .ready ? .ready : .paused
        emit("stop_effects")
        emit(phase == .paused ? "music_pause" : "music_menu")
        if phase == .paused { announce("Paused. The pattern is hidden.") }
    }
    func resume() {
        guard phase == .paused, app.isActive, resumeCountdown == nil else { return }
        resumeCountdown = 2
        announce("Resuming in two seconds.")
        resumeTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled, self.app.isActive, self.phase == .paused else { return }
                self.resumeCountdown = 1
                try await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, self.app.isActive, self.phase == .paused else { return }
                self.resumeCountdown = nil
                self.resumeTask = nil
                self.phase = self.pausedPhase
                self.emit(self.phase == .recalling ? "music_recall" : "music_menu")
                if self.phase == .recalling { self.announce("Resume your answer. The pattern stays hidden.") }
            } catch { return }
        }
    }

    func cancelResumeCountdown() {
        resumeTask?.cancel()
        resumeTask = nil
        resumeCountdown = nil
    }
    func restoreAnswer() {
        phase = .recalling
        visibleCells = []
        distractorCells = []
    }
    func restoreInterruptedStudy() {
        answer = PlayerAnswer()
        phase = .ready
        requiresFreshPattern = mode == .endless || mode == .practice
        message = "Pattern interrupted. Start again when ready."
    }
    private func freshPattern() throws -> Pattern {
        switch mode {
        case .campaign, .daily: return pattern
        case .practice:
            guard let config = practiceConfiguration else { throw CatalogError.invalid("Practice configuration missing") }
            return try PatternGenerator.practice(config, previous: pattern)
        case .endless:
            guard let catalog = app.catalog, let run = app.archive.endlessRun else { throw ProgressStore.StoreError.staleRound }
            return try PatternGenerator.endless(rule: pattern.rule, band: catalog.endless.bands[run.difficultyBand - 1], previous: pattern)
        }
    }
    func continueRound() async {
        guard phase == .result, let result else { return }
        switch mode {
        case .campaign:
            guard let levelID else { return }
            await app.startCampaign(levelID, newCycle: result.success || result.collapsed)
        case .endless:
            await app.startEndless(newRun: result.collapsed)
        case .practice:
            if let config = practiceConfiguration { await app.startPractice(config) }
        case .daily:
            if !result.success, let daily {
                await app.startDaily(DailyBlueprint(day: daily.day, title: daily.title, pattern: pattern,
                                                    sourceID: daily.sourceID))
            }
        }
    }
    func cancel() {
        pendingVictoryPresentationID = nil
        cancelResumeCountdown()
        generation = UUID()
        // A committed-result transaction is allowed to finish; navigation guards prevent leaving Saving.
        if !saveInFlight { task?.cancel() }
        feedbackTask?.cancel()
        flashTask?.cancel()
        visibleCells = []; distractorCells = []
        clearAnnouncement()
        emit("stop_effects")
    }
    private func announce(_ text: String, queued: Bool = false) {
        guard UIAccessibility.isVoiceOverRunning && app.isActive else { return }
        let announcement = NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: queued])
        UIAccessibility.post(notification: .announcement, argument: announcement)
    }
    private func clearAnnouncement() {
        guidedAnnouncementTask?.cancel()
        guidedAnnouncementTask = nil
        if let announcementObserver { NotificationCenter.default.removeObserver(announcementObserver) }
        announcementObserver = nil
        if let voiceOverObserver { NotificationCenter.default.removeObserver(voiceOverObserver) }
        voiceOverObserver = nil
        guidedAnnouncementToken = UUID()
        guidedAnnouncementInProgress = false
        guidedAnnouncementNeedsRetry = false
        if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .announcement, argument: "") }
    }
}
