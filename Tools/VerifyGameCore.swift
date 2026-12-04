import Foundation

/// Host-only checks against production Foundation models and storage. No app save is accessed.
/// UIKit session timing, touch input, navigation, audio and lifecycle still require device verification.
@main
@MainActor
struct VerifyGameCore {
    static func main() async {
        guard CommandLine.arguments.count == 3 else {
            print("Usage: core-verification <content.json> <isolated-work-directory>")
            exit(2)
        }
        do {
            let suite = try CoreVerificationSuite(content: URL(fileURLWithPath: CommandLine.arguments[1]),
                                                  workspace: URL(fileURLWithPath: CommandLine.arguments[2]))
            await suite.run()
            exit(suite.failures == 0 ? 0 : 1)
        } catch { print("SETUP FAILED: \(error)"); exit(2) }
    }
}

@MainActor
final class CoreVerificationSuite {
    struct Failure: Error, CustomStringConvertible { let description: String }
    let catalog: ContentCatalog
    let sourceData: Data
    let root: URL
    private(set) var failures = 0
    private(set) var cases = 0
    private(set) var assertions = 0
    private(set) var generatedPatterns = 0
    private let date = Date(timeIntervalSince1970: 1_798_900_000)

    init(content: URL, workspace: URL) throws {
        sourceData = try Data(contentsOf: content)
        catalog = try JSONDecoder().decode(ContentCatalog.self, from: sourceData)
        root = workspace.appendingPathComponent("archives-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    func require(_ condition: @autoclosure () -> Bool, _ explanation: String) throws {
        assertions += 1
        if !condition() { throw Failure(description: explanation) }
    }
    func test(_ name: String, _ block: () async throws -> Void) async {
        cases += 1
        do { try await block(); print("PASS \(name)") }
        catch { failures += 1; print("FAIL \(name): \(error)") }
    }
    func expectFailure(_ description: String, _ block: () throws -> Void) throws {
        do { try block() } catch { assertions += 1; return }
        throw Failure(description: "Expected rejection: " + description)
    }
    func expectAsyncFailure(_ description: String, _ block: () async throws -> Void) async throws {
        do { try await block() } catch { assertions += 1; return }
        throw Failure(description: "Expected rejection: " + description)
    }
    func archiveURL(_ name: String) -> URL { root.appendingPathComponent(name).appendingPathComponent("TowerRecallArchive.json") }
    func draft(_ pattern: Pattern, answer: PlayerAnswer, mode: GameMode = .practice,
               build: CampaignBuild? = nil, run: EndlessRun? = nil) -> RoundDraft {
        RoundDraft(roundID: UUID(), mode: mode, levelID: build?.levelID, buildID: build?.buildID,
                   runID: run?.runID, phase: .recalling, pattern: pattern, answer: answer)
    }
    func exact(_ pattern: Pattern) -> PlayerAnswer {
        pattern.rule == .sequence ? PlayerAnswer(sequence: pattern.sequence) : PlayerAnswer(selectedCells: Set(pattern.targetCells))
    }
    func evaluate(_ pattern: Pattern, _ answer: PlayerAnswer) -> AttemptResult {
        AttemptEvaluator.evaluate(draft(pattern, answer: answer), date: date, contentVersion: catalog.contentVersion)
    }
    func commit(_ store: ProgressStore, _ draft: RoundDraft, streak: Int = 0) async throws -> AppArchive {
        _ = try await store.saveDraft(draft, starting: true)
        let staged = AttemptEvaluator.evaluate(draft, date: date, contentVersion: catalog.contentVersion)
        return try await store.apply(staged, practiceStreak: streak)
    }
    func mutateContent(_ change: (inout [String: Any]) -> Void) throws -> ContentCatalog {
        var object = try JSONSerialization.jsonObject(with: sourceData) as! [String: Any]
        change(&object)
        return try JSONDecoder().decode(ContentCatalog.self, from: JSONSerialization.data(withJSONObject: object))
    }
    func mutatedLevel(_ index: Int, _ change: (inout [String: Any]) -> Void) throws -> ContentCatalog {
        try mutateContent { document in
            var levels = document["levels"] as! [[String: Any]]
            change(&levels[index]); document["levels"] = levels
        }
    }

    func run() async {
        defer { try? FileManager.default.removeItem(at: root) }
        await contentChecks()
        await evaluationChecks()
        await generatorChecks()
        await campaignChecks()
        await endlessChecks()
        await persistenceChecks()
        print("SUMMARY cases=\(cases) assertions=\(assertions) generated_patterns=\(generatedPatterns) failures=\(failures)")
        print("Scope: production Foundation core on macOS; no UIKit lifecycle/UI/audio claim")
    }

    func contentChecks() async {
        await test("catalog / exact campaign invariants and all 30 correct answers") {
            try catalog.validate()
            try require(catalog.levels.count == 30, "30 levels")
            for level in catalog.levels {
                let result = evaluate(level.pattern, exact(level.pattern))
                try require(result.success && result.accuracy == 100, "Exact \(level.id)")
            }
            for rule in MemoryRule.allCases { try require(catalog.levels.filter { $0.rule == rule }.count == 10, "Ten \(rule)") }
        }
        await test("catalog / rejects unsupported schema and duplicate IDs") {
            try expectFailure("schema 99") { try mutateContent { $0["schemaVersion"] = 99 }.validate() }
            try expectFailure("duplicate ID") { try mutatedLevel(1) { $0["id"] = "L01" }.validate() }
        }
        await test("catalog / rejects invalid indices, targets, timing and rule") {
            try expectFailure("index") { try mutatedLevel(0) { $0["targetCells"] = [0, 12] }.validate() }
            try expectFailure("duplicate target") { try mutatedLevel(0) { $0["targetCells"] = [0, 0] }.validate() }
            try expectFailure("timing") { try mutatedLevel(0) { $0["revealMs"] = 3999 }.validate() }
            try expectFailure("unknown rule") { _ = try mutatedLevel(0) { $0["rule"] = "unknown" } }
        }
        await test("catalog / rejects focus overlap and forbidden sequence repeats") {
            try expectFailure("focus overlap") { try mutatedLevel(4) { $0["distractorCells"] = [0, 2] }.validate() }
            try expectFailure("adjacent sequence") { try mutatedLevel(2) { $0["sequence"] = [1, 1] }.validate() }
            try expectFailure("early nonadjacent repeat") { try mutatedLevel(3) { $0["sequence"] = [0, 5, 0] }.validate() }
        }
        await test("coordinates / lower-left origin and top-right endpoint") {
            try require(FacadeSize.small.coordinate(0) == "Row 1, Column 1", "Origin")
            try require(FacadeSize.small.coordinate(3) == "Row 2, Column 1", "Second row")
            try require(FacadeSize.small.coordinate(11) == "Row 4, Column 3", "Top right")
            try require(FacadeSize.tall.coordinate(23) == "Row 6, Column 4", "Tall top right")
        }
    }

    func evaluationChecks() async {
        let recall = Pattern(rule: .recall, grid: .small, targetCells: [0, 3, 11])
        let sequence = Pattern(rule: .sequence, grid: .small, sequence: [0, 4, 0], revealMs: 0, pulseOnMs: 600, pulseGapMs: 200)
        let focus = Pattern(rule: .focus, grid: .small, targetCells: [1, 9], distractorCells: [4, 8])
        await test("Recall / exact, missing and extra control examples") {
            let correct = evaluate(recall, PlayerAnswer(selectedCells: [0, 3, 11]))
            try require(correct.success && correct.correctCells.count == 3 && correct.missedCells.isEmpty && correct.extraCells.isEmpty, "Recall exact")
            let mixed = evaluate(recall, PlayerAnswer(selectedCells: [0, 3, 5]))
            try require(!mixed.success && mixed.correctCells == [0, 3] && mixed.missedCells == [11] && mixed.extraCells == [5] && mixed.accuracy == 50, "Recall Jaccard")
        }
        await test("Recall / empty and select-all submissions") {
            try require(evaluate(recall, PlayerAnswer()).accuracy == 0, "Empty answer")
            let all = evaluate(recall, PlayerAnswer(selectedCells: Set(0..<12)))
            try require(!all.success && all.accuracy == 25 && all.extraCells.count == 9, "Select all is 25%")
        }
        await test("Sequence / repeated positions, wrong order and no final gap") {
            let correct = evaluate(sequence, PlayerAnswer(sequence: [0, 4, 0]))
            let wrong = evaluate(sequence, PlayerAnswer(sequence: [0, 0, 4]))
            try require(correct.success && correct.correctSteps == 3, "Ordered repeated window")
            try require(!wrong.success && wrong.correctSteps == 1 && wrong.roundedAccuracy == 33, "Order matters")
            try require(sequence.durationMs == 2200, "No final 200 ms gap")
            try require(!evaluate(sequence, PlayerAnswer(sequence: [0, 4])).success, "Short arrays never match")
        }
        await test("Focus / distractors do not count as targets") {
            let mixed = evaluate(focus, PlayerAnswer(selectedCells: [1, 4]))
            try require(!mixed.success && mixed.correctCells == [1] && mixed.missedCells == [9] && mixed.extraCells == [4], "Distractor extra")
            try require(abs(mixed.accuracy - 100.0 / 3) < 0.000001 && mixed.roundedAccuracy == 33, "Unrounded accuracy retained")
            try require(evaluate(focus, PlayerAnswer(selectedCells: [1, 9])).accuracy == 100, "Unselected distractors outside denominator")
        }
        await test("snapshots / JSON preserves sequence duplicates, timing and Guided") {
            var guided = sequence; guided.guided = true
            let result = evaluate(guided, PlayerAnswer(sequence: [0, 0, 4]))
            let restored = try JSONDecoder().decode(AttemptResult.self, from: JSONEncoder().encode(result))
            try require(restored.pattern.sequence == [0, 4, 0] && restored.answer.sequence == [0, 0, 4], "Ordered arrays survive")
            try require(restored.pattern.guided && restored.pattern.pulseGapMs == 200 && restored.accuracy == result.accuracy, "Snapshot fields")
        }
    }

    func generatorChecks() async {
        for band in catalog.endless.bands {
            for rule in MemoryRule.allCases {
                await test("generator / Endless band \(band.difficultyBand) \(rule.rawValue), 100 consecutive patterns") {
                    var previous: Pattern?
                    for _ in 0..<100 {
                        let pattern = try PatternGenerator.endless(rule: rule, band: band, previous: previous)
                        generatedPatterns += 1
                        try PatternGenerator.validate(pattern, uniqueSequence: band.difficultyBand <= 2)
                        try require(pattern.grid == band.grid && pattern.difficultyBand == band.difficultyBand, "Band and grid")
                        try require(previous.map { !pattern.sameSignals(as: $0) } ?? true, "No immediate identical sample")
                        let expected = rule == .sequence ? band.sequenceLength : rule == .recall ? band.recallTargetCount : band.focusTargetCount
                        try require(pattern.signalCount == expected && !pattern.guided, "Exact count")
                        try require(rule == .sequence ? pattern.pulseOnMs == 600 && pattern.pulseGapMs == 200 : pattern.revealMs == 4000, "Stable timing")
                        if rule == .focus { try require(pattern.distractorCells.count == band.distractorCount, "Distractor count") }
                        previous = pattern
                    }
                }
            }
        }
        for grid in FacadeSize.all {
            for rule in MemoryRule.allCases {
                await test("generator / Practice \(grid.id) \(rule.rawValue), minima/maxima and Guided") {
                    var config = PracticeConfiguration(rule: rule, grid: grid)
                    for high in [false, true] {
                        config.targetCount = high ? config.targetRange.upperBound : 1
                        config.distractorCount = high ? config.distractorRange.upperBound : 1
                        config.sequenceLength = high ? 12 : 2
                        for guided in [false, true] {
                            config.guided = guided
                            for tempo in SequenceTempo.allCases {
                                config.tempo = tempo
                                for duration in [3000, 4000, 6000, 8000] {
                                    config.revealMs = duration
                                    let first = try PatternGenerator.practice(config, previous: nil)
                                    let second = try PatternGenerator.practice(config, previous: first)
                                    generatedPatterns += 2
                                    try PatternGenerator.validate(second)
                                    try require(!first.sameSignals(as: second), "Practice anti-repeat")
                                    try require(second.guided == guided && second.grid == grid, "Practice context")
                                    try require(rule == .sequence ? second.sequence.count == config.sequenceLength : second.targetCells.count == config.targetCount, "Practice count")
                                    if rule == .focus { try require(second.distractorCells.count == config.distractorCount, "Practice distractors") }
                                }
                            }
                        }
                    }
                }
            }
        }
        await test("Practice / clamp counts when grid becomes smaller") {
            var config = PracticeConfiguration(rule: .focus, grid: .tall, targetCount: 10, distractorCount: 8)
            config.grid = .small; config.clamp()
            try require(config.targetCount == 10 && config.distractorCount == 2, "Clamp distractors after targets")
            config.rule = .recall; config.targetCount = 99; config.revealMs = -1; config.clamp()
            try require(config.targetCount == 11 && config.revealMs == 4000, "Recall clamp")
            config.sequenceLength = 100; config.clamp()
            try require(config.sequenceLength == 12, "Sequence clamp")
        }
    }

    func campaignChecks() async {
        await test("campaign / three failures, collapse, reopen and explicit rebuild") {
            let url = archiveURL("collapse")
            let store = ProgressStore(fileURL: url)
            _ = try await store.load()
            let initial = CampaignBuild(levelID: "L01")
            _ = try await store.update { $0.activeCampaignBuilds["L01"] = initial }
            var saved = AppArchive()
            for expected in [2, 1, 0] {
                saved = try await commit(store, draft(catalog.levels[0].pattern, answer: PlayerAnswer(), mode: .campaign, build: initial))
                try require(saved.activeCampaignBuilds["L01"]?.stability == expected, "Exactly one stability segment per error")
            }
            let reloaded = try await ProgressStore(fileURL: url).load()
            try require(reloaded.activeCampaignBuilds["L01"]?.status == .collapsed && reloaded.floors == 0, "Collapsed stays collapsed")
            try require(reloaded.activeCampaignBuilds["L01"]?.lastResult?.collapsed == true, "Durable terminal snapshot")
            let rebuilt = CampaignBuild(levelID: "L01")
            try require(rebuilt.buildID != initial.buildID && rebuilt.stability == 3, "Explicit new build")
            _ = try await store.update { $0.activeCampaignBuilds["L01"] = rebuilt }
            saved = try await commit(store, draft(catalog.levels[0].pattern, answer: exact(catalog.levels[0].pattern), mode: .campaign, build: rebuilt))
            try require(saved.bestStars(for: "L01") == 3 && saved.floors == 1 && saved.isUnlocked("L02"), "Rebuild success")
        }
        await test("campaign / mistake, reopen, success awards two stars") {
            let url = archiveURL("two-stars"); let store = ProgressStore(fileURL: url)
            _ = try await store.load()
            let build = CampaignBuild(levelID: "L01")
            _ = try await store.update { $0.activeCampaignBuilds["L01"] = build }
            _ = try await commit(store, draft(catalog.levels[0].pattern, answer: PlayerAnswer(), mode: .campaign, build: build))
            let reopened = ProgressStore(fileURL: url)
            let loaded = try await reopened.load()
            try require(loaded.activeCampaignBuilds["L01"]?.stability == 2, "Stability survived disk reload")
            let saved = try await commit(reopened, draft(catalog.levels[0].pattern, answer: exact(catalog.levels[0].pattern), mode: .campaign, build: build))
            try require(saved.bestStars(for: "L01") == 2 && saved.campaignProgress["L01"]?.totalCheckedAttempts == 2, "Two stars and two checks")
        }
        await test("campaign / all 30 floors, 90 stars, unlock, rewards and replay maximum") {
            let url = archiveURL("whole-campaign"); let store = ProgressStore(fileURL: url)
            var saved = try await store.load()
            try require(saved.isUnlocked("L01") && !saved.isUnlocked("L02") && !saved.endlessUnlocked, "Initial gates")
            for level in catalog.levels {
                let build = CampaignBuild(levelID: level.id)
                _ = try await store.update { $0.activeCampaignBuilds[level.id] = build }
                saved = try await commit(store, draft(level.pattern, answer: exact(level.pattern), mode: .campaign, build: build))
                try require(saved.floors == level.number && saved.stars == level.number * 3, "Sequential floors/stars")
                try require(saved.endlessUnlocked == (level.number >= 6), "Endless unlock L06")
                try require(saved.pendingResultPresentation?.completedDistrictID == (level.number % 6 == 0 ? level.districtID : nil), "District award")
            }
            var replay = CampaignBuild(levelID: "L01"); replay.stability = 1
            let replaySnapshot = replay
            _ = try await store.update { $0.activeCampaignBuilds["L01"] = replaySnapshot }
            saved = try await commit(store, draft(catalog.levels[0].pattern, answer: exact(catalog.levels[0].pattern), mode: .campaign, build: replay))
            try require(saved.floors == 30 && saved.stars == 90 && saved.bestStars(for: "L01") == 3, "No duplicate floor or downgrade")
            try require(saved.pendingResultPresentation?.firstCompletion == false && saved.pendingResultPresentation?.starsAwarded == 1, "Replay cycle stars separate from best")
            let reloaded = try await ProgressStore(fileURL: url).load()
            try require(reloaded.floors == 30 && reloaded.stars == 90, "Finale progression durable")
        }
        await test("campaign / concurrent duplicate result commits exactly once") {
            let store = ProgressStore(fileURL: archiveURL("idempotency"))
            _ = try await store.load()
            let build = CampaignBuild(levelID: "L01")
            _ = try await store.update { $0.activeCampaignBuilds["L01"] = build }
            let input = draft(catalog.levels[0].pattern, answer: PlayerAnswer(), mode: .campaign, build: build)
            _ = try await store.saveDraft(input, starting: true)
            let staged = AttemptEvaluator.evaluate(input, date: date, contentVersion: catalog.contentVersion)
            async let first = store.apply(staged, practiceStreak: 0)
            async let second = store.apply(staged, practiceStreak: 0)
            let (one, two) = try await (first, second)
            try require(one.revision == two.revision && two.attempts.count == 1 && two.activeCampaignBuilds["L01"]?.stability == 2, "Duplicate check is idempotent")
        }
    }

    func endlessChecks() async {
        await test("Endless / rule rotation, height bands, streak and collapse") {
            let store = ProgressStore(fileURL: archiveURL("endless"))
            _ = try await store.load()
            let run = EndlessRun()
            var saved = try await store.update { $0.endlessRun = run }
            for height in 1...6 {
                let current = saved.endlessRun!
                let pattern = try PatternGenerator.endless(rule: current.nextRule, band: catalog.endless.bands[current.difficultyBand - 1], previous: nil)
                saved = try await commit(store, draft(pattern, answer: exact(pattern), mode: .endless, run: current))
                try require(saved.endlessRun?.height == height && saved.endlessRun?.stability == 3, "Success changes height only")
                try require(saved.endlessRun?.nextRule == pattern.rule.next, "Rotates after success")
                try require(saved.endlessRun?.difficultyBand == (height < 6 ? 1 : 2), "Band based on successful floors")
            }
            for remaining in [2, 1, 0] {
                let current = saved.endlessRun!
                let pattern = try PatternGenerator.endless(rule: current.nextRule, band: catalog.endless.bands[1], previous: nil)
                let wrong = pattern.rule == .sequence ? PlayerAnswer(sequence: pattern.sequence.map { ($0 + 1) % pattern.grid.cellCount }) : PlayerAnswer()
                saved = try await commit(store, draft(pattern, answer: wrong, mode: .endless, run: current))
                try require(saved.endlessRun?.height == 6 && saved.endlessRun?.stability == remaining && saved.endlessRun?.currentStreak == 0, "Failure preserves height and resets streak")
                try require(saved.endlessRun?.nextRule == pattern.rule.next, "Rotates after error")
            }
            try require(saved.endlessRun?.status == .collapsed && saved.runSummaries.count == 1, "Collapse summary once")
            try require(saved.endlessRecords.bestHeight == 6 && saved.endlessRecords.bestStreak == 6, "Lifetime records")
            try require(saved.runSummaries[0].checkedAttempts == 9 && saved.runSummaries[0].reason == "Collapsed", "Summary counts")
        }
        await test("Endless / maximum band and 100-summary retention") {
            var heightRun = EndlessRun(); heightRun.height = 600
            try require(heightRun.difficultyBand == 5, "Band caps at five")
            let store = ProgressStore(fileURL: archiveURL("run-retention"))
            _ = try await store.load()
            let summaries = (0..<100).map { index in RunSummary(id: UUID(), startedAt: date, endedAt: date, height: index, bestStreak: index, checkedAttempts: index + 3, reason: "Stopped") }
            var run = EndlessRun(); run.stability = 1
            let current = run
            _ = try await store.update { archive in archive.runSummaries = summaries; archive.endlessRun = current; archive.endlessRecords.bestHeight = 99 }
            let pattern = catalog.levels[0].pattern
            let saved = try await commit(store, draft(pattern, answer: PlayerAnswer(), mode: .endless, run: current))
            try require(saved.runSummaries.count == 100 && saved.runSummaries.first?.id == summaries[1].id && saved.runSummaries.last?.id == current.runID, "Oldest summary trimmed")
            try require(saved.endlessRecords.bestHeight == 99, "Trim does not reduce record")
        }
    }

    func persistenceChecks() async {
        await test("drafts / ordered input, revision ordering and stale-round rejection") {
            let url = archiveURL("draft"); let store = ProgressStore(fileURL: url)
            _ = try await store.load()
            let pattern = catalog.levels[14].pattern
            var input = draft(pattern, answer: PlayerAnswer(sequence: [0, 5, 0]))
            input.practiceConfiguration = PracticeConfiguration(rule: .sequence, grid: .medium, sequenceLength: 4)
            input.practiceStreak = 4
            _ = try await store.saveDraft(input, starting: true)
            let stale = input
            input.answer.sequence.append(18); input.revision = 2
            _ = try await store.saveDraft(input)
            let unchanged = try await store.saveDraft(stale)
            try require(unchanged.activeRoundDraft?.answer.sequence == [0, 5, 0, 18], "Old draft cannot overwrite newer")
            let loaded = try await ProgressStore(fileURL: url).load()
            try require(loaded.activeRoundDraft?.practiceStreak == 4 && loaded.activeRoundDraft?.answer.sequence == [0, 5, 0, 18], "Draft and streak survive reload")
            let alien = draft(pattern, answer: exact(pattern))
            let result = AttemptEvaluator.evaluate(alien, date: date, contentVersion: catalog.contentVersion)
            try await expectAsyncFailure("stale round") { _ = try await store.apply(result, practiceStreak: 0) }
        }
        await test("history / 900 attempts, durable terminal snapshot and lifetime receipt") {
            let url = archiveURL("history"); let store = ProgressStore(fileURL: url)
            _ = try await store.load()
            let build = CampaignBuild(levelID: "L01")
            _ = try await store.update { $0.activeCampaignBuilds["L01"] = build }
            let input = draft(catalog.levels[0].pattern, answer: exact(catalog.levels[0].pattern), mode: .campaign, build: build)
            var saved = try await commit(store, input)
            let original = saved.pendingResultPresentation!
            let seeded = (0..<900).map { _ in evaluate(catalog.levels[0].pattern, exact(catalog.levels[0].pattern)) }
            _ = try await store.update { archive in
                archive.attempts = seeded
                archive.appliedRoundIDs.formUnion(seeded.map(\.roundID))
                archive.pendingResultPresentation = nil
            }
            saved = try await commit(store, draft(catalog.levels[0].pattern, answer: exact(catalog.levels[0].pattern)), streak: 7)
            try require(saved.attempts.count == 900 && saved.attempts.first?.roundID == seeded[1].roundID, "Attempt cap drops oldest")
            try require(saved.activeCampaignBuilds["L01"]?.lastResult?.roundID == original.roundID && saved.floors == 1 && saved.stars == 3, "Durable completion independent of history")
            let replay = try await store.apply(original, practiceStreak: 0)
            try require(replay.revision == saved.revision && replay.attempts.count == 900 && replay.floors == 1, "Old receipt prevents reapplication after trimming")
            let reopened = try await ProgressStore(fileURL: url).load()
            try require(reopened.activeCampaignBuilds["L01"]?.lastResult?.roundID == original.roundID, "Last result survives disk reload")
        }
        await test("Practice / no campaign cost, Guided snapshot and streak resets on error") {
            let store = ProgressStore(fileURL: archiveURL("practice")); _ = try await store.load()
            var pattern = catalog.levels[0].pattern; pattern.guided = true
            var saved = try await commit(store, draft(pattern, answer: exact(pattern)), streak: 4)
            try require(saved.pendingResultPresentation?.streak == 5 && saved.pendingResultPresentation?.pattern.guided == true, "Guided success")
            try require(saved.floors == 0 && saved.stars == 0 && saved.activeCampaignBuilds.isEmpty, "Practice cannot build campaign")
            saved = try await commit(store, draft(pattern, answer: PlayerAnswer()), streak: 5)
            try require(saved.pendingResultPresentation?.streak == 0 && saved.pendingResultPresentation?.remainingStability == nil, "Practice mistake has no stability")
        }
        await test("settings / defaults, independent mutations and complete reset") {
            let url = archiveURL("settings"); let store = ProgressStore(fileURL: url)
            let initial = try await store.load()
            try require(initial.settings.soundEffects && initial.settings.music && initial.settings.haptics && initial.settings.rivetHints, "Defaults")
            async let a = store.update { $0.settings.music = false }
            async let b = store.update { $0.settings.soundEffects = false }
            _ = try await (a, b)
            var saved = try await ProgressStore(fileURL: url).load()
            try require(!saved.settings.music && !saved.settings.soundEffects && saved.settings.haptics && saved.settings.rivetHints, "Concurrent independent setting updates merge")
            _ = try await store.update { $0.onboardingCompleted = true; $0.districtPresentations.insert("D01"); $0.finalePresented = true }
            saved = try await store.reset()
            try require(!saved.onboardingCompleted && saved.districtPresentations.isEmpty && !saved.finalePresented && saved.settings == GameSettings() && saved.attempts.isEmpty, "One complete reset")
        }
        await test("storage / failed result write is retryable without consuming progress") {
            let url = archiveURL("write-failure"); let directory = url.deletingLastPathComponent()
            let store = ProgressStore(fileURL: url); _ = try await store.load()
            let build = CampaignBuild(levelID: "L01")
            _ = try await store.update { $0.activeCampaignBuilds["L01"] = build }
            let input = draft(catalog.levels[0].pattern, answer: PlayerAnswer(), mode: .campaign, build: build)
            _ = try await store.saveDraft(input, starting: true)
            let staged = AttemptEvaluator.evaluate(input, date: date, contentVersion: catalog.contentVersion)
            // Replace only our isolated test directory with a blocker. No app/user data is touched.
            try FileManager.default.removeItem(at: directory)
            try Data("blocker".utf8).write(to: directory)
            try await expectAsyncFailure("unwritable parent") { _ = try await store.apply(staged, practiceStreak: 0) }
            try FileManager.default.removeItem(at: directory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let saved = try await store.apply(staged, practiceStreak: 0)
            try require(saved.attempts.count == 1 && saved.activeCampaignBuilds["L01"]?.stability == 2, "Retry consumes only one segment")
            let repeated = try await store.apply(staged, practiceStreak: 0)
            try require(repeated.revision == saved.revision, "Retry after success no-op")
        }
        await test("storage / corrupt and newer archives are preserved until explicit reset") {
            for (name, data) in [("corrupt", Data("broken JSON".utf8)), ("future", Data("{\"schemaVersion\":999}".utf8))] {
                let url = archiveURL(name)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url)
                let store = ProgressStore(fileURL: url)
                try await expectAsyncFailure(name) { _ = try await store.load() }
                let stillThere = try Data(contentsOf: url)
                try require(stillThere == data, "Read failure must not delete or rewrite data")
                let reset = try await store.reset()
                try require(reset.floors == 0 && reset.schemaVersion == 1, "Explicit reset recovers")
            }
        }
        await test("storage / semantically corrupt campaign and negative draft index rejected") {
            let url = archiveURL("semantic-corruption")
            let store = ProgressStore(fileURL: url); _ = try await store.load()
            _ = try await store.update { $0.campaignProgress["L02"] = CampaignLevelProgress(levelID: "L02", bestStars: 3) }
            try await expectAsyncFailure("skipped campaign level") { _ = try await ProgressStore(fileURL: url).load() }
            _ = try await store.reset()
            let badDraft = draft(catalog.levels[0].pattern, answer: PlayerAnswer(selectedCells: [-1]))
            _ = try await store.saveDraft(badDraft, starting: true)
            try await expectAsyncFailure("out of bounds saved answer") { _ = try await ProgressStore(fileURL: url).load() }
        }
    }
}
