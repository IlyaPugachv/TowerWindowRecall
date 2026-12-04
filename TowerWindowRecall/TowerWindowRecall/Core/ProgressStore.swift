import Foundation

/// The sole owner of the saved document. No caller performs read/modify/write outside this actor.
actor ProgressStore {
    enum StoreError: LocalizedError {
        case newerVersion, invalidArchive, unavailable, staleRound
        var errorDescription: String? {
            switch self {
            case .newerVersion: "This save was created by a newer version of the app."
            case .invalidArchive: "Your saved progress could not be loaded."
            case .unavailable: "Local storage is unavailable."
            case .staleRound: "This round is no longer active."
            }
        }
    }
    private var archive: AppArchive?
    private let fileURL: URL
    init(fileURL: URL? = nil) {
        if let fileURL { self.fileURL = fileURL }
        else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).appendingPathComponent("Library/Application Support")
            self.fileURL = base.appendingPathComponent("TowerWindowRecall", isDirectory: true).appendingPathComponent("TowerRecallArchive.json")
        }
    }
    func load() throws -> AppArchive {
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            let initial = AppArchive()
            try persist(initial)
            archive = initial
            return initial
        }
        let data = try Data(contentsOf: fileURL)
        struct Header: Decodable { let schemaVersion: Int }
        let decoder = JSONDecoder()
        let header = try decoder.decode(Header.self, from: data)
        guard header.schemaVersion <= 1 else { throw StoreError.newerVersion }
        guard header.schemaVersion == 1 else { throw StoreError.invalidArchive }
        let loaded = try decoder.decode(AppArchive.self, from: data)
        try validate(loaded)
        archive = loaded
        return loaded
    }
    func reset() throws -> AppArchive {
        var initial = AppArchive()
        initial.revision = (archive?.revision ?? 0) + 1
        try persist(initial)
        archive = initial
        return initial
    }
    func update(_ mutation: @Sendable (inout AppArchive) throws -> Void) throws -> AppArchive {
        guard var candidate = archive else { throw StoreError.unavailable }
        try mutation(&candidate)
        candidate.revision += 1
        try persist(candidate)
        archive = candidate
        return candidate
    }
    func saveDraft(_ draft: RoundDraft, starting: Bool = false) throws -> AppArchive {
        try update { archive in
            guard !archive.appliedRoundIDs.contains(draft.roundID) else { return }
            if let current = archive.activeRoundDraft {
                if current.roundID == draft.roundID {
                    guard draft.revision >= current.revision else { return }
                } else if !starting { return }
            } else if !starting { return }
            archive.activeRoundDraft = draft
            if starting {
                archive.pendingResultPresentation = nil
                if draft.mode == .daily {
                    guard let daily = draft.daily, !archive.hasCompletedBlueprint(day: daily.day, sourceID: daily.sourceID) else {
                        throw StoreError.staleRound
                    }
                }
                if draft.mode == .endless, var run = archive.endlessRun {
                    guard run.runID == draft.runID && run.status == .active else { throw StoreError.staleRound }
                    run.lastPatterns[draft.pattern.configurationKey] = draft.pattern
                    archive.endlessRun = run
                } else if draft.mode == .practice {
                    archive.practiceLastPatterns[draft.pattern.configurationKey] = draft.pattern
                }
            }
        }
    }
    func apply(_ staged: AttemptResult, practiceStreak: Int) throws -> AppArchive {
        guard let current = archive else { throw StoreError.unavailable }
        if current.appliedRoundIDs.contains(staged.roundID) {
            // Return the committed archive. A retry never charges a second segment.
            return current
        }
        guard current.activeRoundDraft?.roundID == staged.roundID else { throw StoreError.staleRound }
        return try update { archive in
            var result = staged
            switch staged.mode {
            case .campaign:
                guard let levelID = staged.levelID, var build = archive.activeCampaignBuilds[levelID],
                      build.buildID == staged.buildID, build.status == .active else { throw StoreError.staleRound }
                var progress = archive.campaignProgress[levelID] ?? CampaignLevelProgress(levelID: levelID)
                progress.totalCheckedAttempts += 1
                if staged.success {
                    result.firstCompletion = progress.bestStars == 0
                    result.starsAwarded = build.stability
                    progress.bestStars = max(progress.bestStars, build.stability)
                    if progress.completedAt == nil { progress.completedAt = staged.date }
                    build.status = .completed
                    if result.firstCompletion, let number = Int(levelID.dropFirst()), number % 6 == 0 {
                        result.completedDistrictID = String(format: "D%02d", number / 6)
                    }
                } else {
                    build.stability = max(0, build.stability - 1)
                    if build.stability == 0 { build.status = .collapsed }
                }
                build.lastAppliedRoundID = staged.roundID
                result.remainingStability = build.stability
                result.bestStars = progress.bestStars
                archive.activeCampaignBuilds[levelID] = build
                archive.campaignProgress[levelID] = progress
                result.height = archive.floors
                build.lastResult = result
                archive.activeCampaignBuilds[levelID] = build
            case .endless:
                guard var run = archive.endlessRun, run.runID == staged.runID, run.status == .active else { throw StoreError.staleRound }
                run.checkedAttempts += 1
                if staged.success {
                    run.height += 1
                    run.currentStreak += 1
                    run.bestStreak = max(run.bestStreak, run.currentStreak)
                    result.newRecord = run.height > archive.endlessRecords.bestHeight
                    archive.endlessRecords.bestHeight = max(archive.endlessRecords.bestHeight, run.height)
                    archive.endlessRecords.bestStreak = max(archive.endlessRecords.bestStreak, run.bestStreak)
                } else {
                    run.stability = max(0, run.stability - 1)
                    run.currentStreak = 0
                }
                run.nextRule = staged.rule.next
                run.lastAppliedRoundID = staged.roundID
                if run.stability == 0 {
                    run.status = .collapsed
                    archive.runSummaries.append(Self.summary(run, endedAt: staged.date, reason: "Collapsed"))
                    archive.runSummaries = Array(archive.runSummaries.suffix(100))
                }
                result.remainingStability = run.stability
                result.height = run.height
                result.streak = run.currentStreak
                run.lastResult = result
                archive.endlessRun = run
            case .practice:
                result.streak = staged.success ? practiceStreak + 1 : 0
            case .daily:
                guard let daily = staged.daily, daily == archive.activeRoundDraft?.daily,
                      !archive.hasCompletedBlueprint(day: daily.day, sourceID: daily.sourceID) else { throw StoreError.staleRound }
                if staged.success {
                    var completed = archive.completedBlueprints ?? [:]
                    completed[daily.day] = daily.sourceID
                    archive.completedBlueprints = completed
                }
            }
            archive.appliedRoundIDs.insert(staged.roundID)
            archive.attempts.append(result)
            archive.attempts = Array(archive.attempts.suffix(900))
            archive.activeRoundDraft = nil
            archive.pendingResultPresentation = result
            archive.lastHistoryRule = staged.rule
        }
    }
    static func summary(_ run: EndlessRun, endedAt: Date, reason: String) -> RunSummary {
        RunSummary(id: run.runID, startedAt: run.startedAt, endedAt: endedAt, height: run.height,
                   bestStreak: run.bestStreak, checkedAttempts: run.checkedAttempts, reason: reason)
    }
    private func persist(_ candidate: AppArchive) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(candidate)
        // Foundation writes a sibling temporary file and atomically replaces the destination.
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private func validate(_ saved: AppArchive) throws {
        guard saved.attempts.count <= 900, saved.runSummaries.count <= 100,
              saved.campaignProgress.count <= 30, saved.activeCampaignBuilds.count <= 30,
              saved.endlessRecords.bestHeight >= 0, saved.endlessRecords.bestStreak >= 0 else { throw StoreError.invalidArchive }
        let levelIDs = Set((1...30).map { String(format: "L%02d", $0) })
        for (id, progress) in saved.campaignProgress {
            guard levelIDs.contains(id), progress.levelID == id, (0...3).contains(progress.bestStars), progress.totalCheckedAttempts >= 0 else { throw StoreError.invalidArchive }
        }
        var foundUnfinishedLevel = false
        for number in 1...30 {
            let id = String(format: "L%02d", number)
            if saved.bestStars(for: id) == 0 { foundUnfinishedLevel = true }
            else if foundUnfinishedLevel { throw StoreError.invalidArchive }
        }
        let historyIDs = saved.attempts.map(\.roundID)
        guard Set(historyIDs).count == historyIDs.count,
              Set(historyIDs).isSubset(of: saved.appliedRoundIDs) else { throw StoreError.invalidArchive }
        if let pending = saved.pendingResultPresentation,
           !saved.appliedRoundIDs.contains(pending.roundID) { throw StoreError.invalidArchive }
        for (id, build) in saved.activeCampaignBuilds {
            guard levelIDs.contains(id), build.levelID == id, (0...3).contains(build.stability),
                  (build.status == .collapsed) == (build.stability == 0) else { throw StoreError.invalidArchive }
            if build.status == .completed && saved.bestStars(for: id) == 0 { throw StoreError.invalidArchive }
            if let result = build.lastResult {
                guard result.buildID == build.buildID, result.levelID == id,
                      result.roundID == build.lastAppliedRoundID,
                      saved.appliedRoundIDs.contains(result.roundID) else { throw StoreError.invalidArchive }
                try PatternGenerator.validate(result.pattern)
            }
        }
        for result in saved.attempts + [saved.pendingResultPresentation].compactMap({ $0 }) {
            guard result.accuracy.isFinite && (0...100).contains(result.accuracy) else { throw StoreError.invalidArchive }
            guard (result.mode == .daily) == (result.daily != nil) else { throw StoreError.invalidArchive }
            if let daily = result.daily, result.success, saved.completedBlueprints?[daily.day] != daily.sourceID {
                throw StoreError.invalidArchive
            }
            try PatternGenerator.validate(result.pattern)
        }
        if let draft = saved.activeRoundDraft {
            try PatternGenerator.validate(draft.pattern)
            guard (draft.mode == .daily) == (draft.daily != nil) else { throw StoreError.invalidArchive }
            if let daily = draft.daily, saved.hasCompletedBlueprint(day: daily.day, sourceID: daily.sourceID) {
                throw StoreError.invalidArchive
            }
            guard draft.mode == .practice || !draft.pattern.guided else { throw StoreError.invalidArchive }
            if draft.mode == .campaign {
                guard let levelID = draft.levelID,
                      saved.activeCampaignBuilds[levelID]?.buildID == draft.buildID else { throw StoreError.invalidArchive }
            }
            if draft.mode == .endless && saved.endlessRun?.runID != draft.runID { throw StoreError.invalidArchive }
            guard (Array(draft.answer.selectedCells) + draft.answer.sequence).allSatisfy({ (0..<draft.pattern.grid.cellCount).contains($0) }),
                  draft.answer.sequence.count <= draft.pattern.sequence.count else { throw StoreError.invalidArchive }
        }
        if let run = saved.endlessRun {
            guard run.height >= 0, run.currentStreak >= 0, run.bestStreak >= run.currentStreak,
                  run.checkedAttempts >= run.height, (0...3).contains(run.stability),
                  (run.status == .collapsed) == (run.stability == 0) else { throw StoreError.invalidArchive }
            if let result = run.lastResult {
                guard result.runID == run.runID, result.roundID == run.lastAppliedRoundID,
                      saved.appliedRoundIDs.contains(result.roundID) else { throw StoreError.invalidArchive }
                try PatternGenerator.validate(result.pattern)
            }
            for pattern in run.lastPatterns.values { try PatternGenerator.validate(pattern) }
        }
        for (key, configuration) in saved.practiceConfigurations {
            var clamped = configuration
            clamped.clamp()
            guard key == configuration.rule.rawValue && clamped == configuration else { throw StoreError.invalidArchive }
        }
    }
}
