import Foundation

struct PatternGenerator {
    static func practice(_ configuration: PracticeConfiguration, previous: Pattern?) throws -> Pattern {
        var config = configuration
        config.clamp()
        return try generate(rule: config.rule, grid: config.grid, targetCount: config.targetCount,
                            sequenceLength: config.sequenceLength, distractorCount: config.distractorCount,
                            revealMs: config.revealMs, pulseOnMs: config.tempo.pulseOnMs,
                            pulseGapMs: config.tempo.pulseGapMs, guided: config.guided,
                            difficultyBand: 1, uniqueSequence: false, previous: previous)
    }
    static func endless(rule: MemoryRule, band: ContentCatalog.EndlessBand, previous: Pattern?) throws -> Pattern {
        try generate(rule: rule, grid: band.grid, targetCount: rule == .focus ? band.focusTargetCount : band.recallTargetCount,
                     sequenceLength: band.sequenceLength, distractorCount: band.distractorCount,
                     revealMs: 4000, pulseOnMs: 600, pulseGapMs: 200, guided: false,
                     difficultyBand: band.difficultyBand, uniqueSequence: band.difficultyBand <= 2, previous: previous)
    }
    static func generate(rule: MemoryRule, grid: FacadeSize, targetCount: Int, sequenceLength: Int,
                         distractorCount: Int, revealMs: Int, pulseOnMs: Int, pulseGapMs: Int,
                         guided: Bool, difficultyBand: Int, uniqueSequence: Bool, previous: Pattern?) throws -> Pattern {
        guard FacadeSize.all.contains(grid), (1...16).contains(targetCount), (2...12).contains(sequenceLength),
              targetCount < grid.cellCount, distractorCount >= 1,
              rule != .focus || targetCount + distractorCount <= grid.cellCount,
              !uniqueSequence || sequenceLength <= grid.cellCount else { throw CatalogError.invalid("Invalid generator parameters") }
        func draw() -> Pattern {
            var pattern = Pattern(rule: rule, grid: grid, revealMs: rule == .sequence ? 0 : revealMs,
                                  pulseOnMs: rule == .sequence ? pulseOnMs : 0,
                                  pulseGapMs: rule == .sequence ? pulseGapMs : 0,
                                  guided: guided, difficultyBand: difficultyBand)
            if rule == .sequence {
                if uniqueSequence { pattern.sequence = Array((0..<grid.cellCount).shuffled().prefix(sequenceLength)) }
                else {
                    for _ in 0..<sequenceLength {
                        let allowed = (0..<grid.cellCount).filter { $0 != pattern.sequence.last }
                        pattern.sequence.append(allowed.randomElement()!)
                    }
                }
            } else {
                let shuffled = (0..<grid.cellCount).shuffled()
                // A shuffled ordered sample is a uniform subset and uniform partition into targets/distractors.
                pattern.targetCells = Array(shuffled.prefix(targetCount)).sorted()
                if rule == .focus { pattern.distractorCells = Array(shuffled.dropFirst(targetCount).prefix(distractorCount)).sorted() }
            }
            return pattern
        }
        var candidate = draw()
        for _ in 0..<16 {
            candidate = draw()
            if previous.map({ !candidate.sameSignals(as: $0) }) ?? true {
                try validate(candidate, uniqueSequence: uniqueSequence)
                return candidate
            }
        }
        // Bounded deterministic fallback. Only one legal index changes; never silently accept a repeat.
        if rule == .sequence {
            for position in candidate.sequence.indices {
                for replacement in 0..<grid.cellCount {
                    var changed = candidate
                    changed.sequence[position] = replacement
                    if (try? validate(changed, uniqueSequence: uniqueSequence)) != nil,
                       previous.map({ !changed.sameSignals(as: $0) }) ?? true { return changed }
                }
            }
        } else {
            for position in candidate.targetCells.indices {
                for replacement in 0..<grid.cellCount where !candidate.targetCells.contains(replacement) && !candidate.distractorCells.contains(replacement) {
                    var changed = candidate
                    changed.targetCells[position] = replacement
                    changed.targetCells.sort()
                    if (try? validate(changed, uniqueSequence: uniqueSequence)) != nil,
                       previous.map({ !changed.sameSignals(as: $0) }) ?? true { return changed }
                }
            }
            // Focus may fill the facade; exchanging a target and distractor is still a valid different partition.
            if rule == .focus, let target = candidate.targetCells.first, let distractor = candidate.distractorCells.first {
                candidate.targetCells[0] = distractor
                candidate.distractorCells[0] = target
                candidate.targetCells.sort(); candidate.distractorCells.sort()
                try validate(candidate, uniqueSequence: uniqueSequence)
                if previous.map({ !candidate.sameSignals(as: $0) }) ?? true { return candidate }
            }
        }
        throw CatalogError.invalid("No alternate pattern")
    }
    static func validate(_ pattern: Pattern, uniqueSequence: Bool = false) throws {
        func require(_ condition: Bool) throws { if !condition { throw CatalogError.invalid("Invalid pattern") } }
        try require(FacadeSize.all.contains(pattern.grid))
        try require((pattern.targetCells + pattern.sequence + pattern.distractorCells).allSatisfy { (0..<pattern.grid.cellCount).contains($0) })
        switch pattern.rule {
        case .sequence:
            try require(!pattern.sequence.isEmpty && pattern.targetCells.isEmpty && pattern.distractorCells.isEmpty && pattern.revealMs == 0 && pattern.pulseOnMs > 0 && pattern.pulseGapMs >= 0)
            try require(zip(pattern.sequence, pattern.sequence.dropFirst()).allSatisfy { $0 != $1 })
            if uniqueSequence { try require(Set(pattern.sequence).count == pattern.sequence.count) }
        case .recall, .focus:
            try require(!pattern.targetCells.isEmpty && pattern.sequence.isEmpty && pattern.revealMs > 0 && pattern.pulseOnMs == 0 && pattern.pulseGapMs == 0)
            try require(Set(pattern.targetCells).count == pattern.targetCells.count && Set(pattern.distractorCells).count == pattern.distractorCells.count)
            try require(Set(pattern.targetCells).isDisjoint(with: pattern.distractorCells))
            try require(pattern.rule == .focus ? !pattern.distractorCells.isEmpty : pattern.distractorCells.isEmpty)
        }
    }
}

struct AttemptEvaluator {
    // Evaluation has no storage, randomness, audio, animation, or clock side effects.
    static func evaluate(_ draft: RoundDraft, date: Date, contentVersion: String) -> AttemptResult {
        let pattern = draft.pattern
        let answer = draft.answer
        let targets = Set(pattern.targetCells)
        let correct = targets.intersection(answer.selectedCells).sorted()
        let missed = targets.subtracting(answer.selectedCells).sorted()
        let extra = answer.selectedCells.subtracting(targets).sorted()
        let steps = zip(pattern.sequence, answer.sequence).filter { $0 == $1 }.count
        let success: Bool
        let accuracy: Double
        if pattern.rule == .sequence {
            success = answer.sequence == pattern.sequence
            accuracy = pattern.sequence.isEmpty ? 0 : 100 * Double(steps) / Double(pattern.sequence.count)
        } else {
            success = targets == answer.selectedCells
            accuracy = 100 * Double(correct.count) / Double(max(1, targets.union(answer.selectedCells).count))
        }
        return AttemptResult(roundID: draft.roundID, buildID: draft.buildID, runID: draft.runID,
                             date: date, mode: draft.mode, levelID: draft.levelID, contentVersion: contentVersion,
                             pattern: pattern, answer: answer, success: success, accuracy: accuracy,
                             correctCells: correct, missedCells: missed, extraCells: extra, correctSteps: steps,
                             daily: draft.daily)
    }
}
