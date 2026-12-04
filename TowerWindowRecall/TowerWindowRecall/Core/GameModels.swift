import Foundation

// Coordinates are bottom-up. Decoration must never change this mapping.
enum MemoryRule: String, Codable, CaseIterable, Identifiable, Sendable {
    case recall, sequence, focus
    var id: String { rawValue }
    var title: String {
        switch self { case .recall: "Window Recall"; case .sequence: "Light Sequence"; case .focus: "Signal Focus" }
    }
    var shortTitle: String { rawValue.capitalized }
    var symbol: String {
        switch self { case .recall: "square.grid.3x3.fill"; case .sequence: "point.topleft.down.to.point.bottomright.curvepath"; case .focus: "scope" }
    }
    var instruction: String {
        switch self {
        case .recall: "Watch the gold windows. When they fade, tap the same places."
        case .sequence: "Repeat the windows in the order they light up."
        case .focus: "Remember gold circles. Leave blue diamonds unmarked."
        }
    }
    var next: MemoryRule { switch self { case .recall: .sequence; case .sequence: .focus; case .focus: .recall } }
}

enum GameMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case campaign, endless, practice, daily
    var id: String { rawValue }
    var title: String {
        switch self {
        case .campaign: "Campaign"
        case .endless: "Endless Tower"
        case .practice: "Practice"
        case .daily: "Daily Blueprint"
        }
    }
}

struct FacadeSize: Codable, Hashable, Identifiable, Sendable {
    var columns: Int
    var rows: Int
    var id: String { "\(columns)x\(rows)" }
    var cellCount: Int { columns * rows }
    var title: String { "\(columns) × \(rows)" }
    static let small = FacadeSize(columns: 3, rows: 4)
    static let medium = FacadeSize(columns: 4, rows: 5)
    static let tall = FacadeSize(columns: 4, rows: 6)
    static let all: [FacadeSize] = [.small, .medium, .tall]
    func coordinate(_ cell: Int) -> String { "Row \(cell / columns + 1), Column \(cell % columns + 1)" }
    func shortCoordinate(_ cell: Int) -> String { "R\(cell / columns + 1) C\(cell % columns + 1)" }
}

struct Pattern: Codable, Hashable, Sendable {
    var rule: MemoryRule
    var grid: FacadeSize
    var targetCells: [Int] = []
    var sequence: [Int] = []
    var distractorCells: [Int] = []
    var revealMs: Int = 4000
    var pulseOnMs: Int = 0
    var pulseGapMs: Int = 0
    var guided: Bool = false
    var difficultyBand: Int = 1
    var signalCount: Int { rule == .sequence ? sequence.count : targetCells.count }
    var durationMs: Int { rule == .sequence ? sequence.count * pulseOnMs + max(0, sequence.count - 1) * pulseGapMs : revealMs }
    var timingTitle: String {
        if guided { return "Guided Study" }
        if rule == .sequence { return "\(pulseOnMs)/\(pulseGapMs) ms" }
        return "\(revealMs / 1000) seconds"
    }
    var configurationKey: String { "\(rule.rawValue)-\(grid.id)-\(difficultyBand)-\(signalCount)-\(distractorCells.count)-\(revealMs)-\(pulseOnMs)-\(pulseGapMs)-\(guided)" }
    func sameSignals(as other: Pattern) -> Bool {
        rule == other.rule && grid == other.grid && targetCells.sorted() == other.targetCells.sorted() && sequence == other.sequence && distractorCells.sorted() == other.distractorCells.sorted()
    }
}

struct PlayerAnswer: Codable, Equatable, Sendable {
    var selectedCells: Set<Int> = []
    var sequence: [Int] = []
    var isEmpty: Bool { selectedCells.isEmpty && sequence.isEmpty }
    func count(for rule: MemoryRule) -> Int { rule == .sequence ? sequence.count : selectedCells.count }
}

struct LevelDefinition: Codable, Identifiable, Sendable {
    let id: String
    let title: String
    let districtID: String
    let difficultyBand: Int
    let rule: MemoryRule
    let grid: FacadeSize
    let targetCells: [Int]
    let sequence: [Int]
    let distractorCells: [Int]
    let revealMs: Int
    let pulseOnMs: Int
    let pulseGapMs: Int
    let authorNote: String
    var number: Int { Int(id.dropFirst()) ?? 1 }
    var pattern: Pattern {
        Pattern(rule: rule, grid: grid, targetCells: targetCells, sequence: sequence, distractorCells: distractorCells, revealMs: revealMs, pulseOnMs: pulseOnMs, pulseGapMs: pulseGapMs, difficultyBand: difficultyBand)
    }
}

struct DistrictDefinition: Codable, Identifiable, Sendable {
    let id: String
    let title: String
    let grid: FacadeSize
    let levelIDs: [String]
    let facadeAssetID: String
    let backgroundID: String
    var number: Int { Int(id.dropFirst()) ?? 1 }

    static func backgroundAssetID(for number: Int) -> String {
        number == 1 ? "wr_tower_city" : String(format: "wr_background_%02d", number)
    }
}

enum SequenceTempo: String, Codable, CaseIterable, Identifiable, Sendable {
    case slow, normal, fast
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var pulseOnMs: Int { switch self { case .slow: 900; case .normal: 600; case .fast: 400 } }
    var pulseGapMs: Int { switch self { case .slow: 300; case .normal: 200; case .fast: 150 } }
}

struct PracticeConfiguration: Codable, Hashable, Sendable {
    var rule: MemoryRule = .recall
    var grid: FacadeSize = .small
    var targetCount: Int = 2
    var sequenceLength: Int = 3
    var distractorCount: Int = 2
    var revealMs: Int = 4000
    var tempo: SequenceTempo = .normal
    var guided: Bool = false
    var targetRange: ClosedRange<Int> { 1...max(1, min(rule == .focus ? 10 : 16, grid.cellCount - (rule == .focus ? 2 : 1))) }
    var distractorRange: ClosedRange<Int> { 1...max(1, min(8, grid.cellCount - targetCount)) }
    mutating func clamp() {
        if !FacadeSize.all.contains(grid) { grid = .small }
        targetCount = min(max(targetRange.lowerBound, targetCount), targetRange.upperBound)
        distractorCount = min(max(distractorRange.lowerBound, distractorCount), distractorRange.upperBound)
        sequenceLength = min(12, max(2, sequenceLength))
        if ![3000, 4000, 6000, 8000].contains(revealMs) { revealMs = 4000 }
    }
    static func defaults(for rule: MemoryRule) -> PracticeConfiguration { PracticeConfiguration(rule: rule) }
}

struct GameSettings: Codable, Equatable, Sendable {
    var soundEffects = true
    var music = true
    var haptics = true
    var rivetHints = true

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        soundEffects = try values.decode(Bool.self, forKey: .soundEffects)
        music = try values.decode(Bool.self, forKey: .music)
        haptics = try values.decode(Bool.self, forKey: .haptics)
        rivetHints = try values.decodeIfPresent(Bool.self, forKey: .rivetHints) ?? true
    }
}

enum BuildStatus: String, Codable, Sendable { case active, completed, collapsed }
struct CampaignBuild: Codable, Sendable {
    var buildID = UUID()
    var levelID: String
    var stability = 3
    var status: BuildStatus = .active
    var lastAppliedRoundID: UUID?
    var lastResult: AttemptResult?
}
struct CampaignLevelProgress: Codable, Sendable {
    var levelID: String
    var bestStars = 0
    var completedAt: Date?
    var totalCheckedAttempts = 0
}
struct EndlessRun: Codable, Sendable {
    var runID = UUID()
    var startedAt = Date()
    var height = 0
    var stability = 3
    var currentStreak = 0
    var bestStreak = 0
    var checkedAttempts = 0
    var nextRule: MemoryRule = .recall
    var status: BuildStatus = .active
    var lastAppliedRoundID: UUID?
    var lastResult: AttemptResult?
    var lastPatterns: [String: Pattern] = [:]
    var difficultyBand: Int { min(5, 1 + height / 6) }
}
struct EndlessRecords: Codable, Sendable { var bestHeight = 0; var bestStreak = 0 }
struct RunSummary: Codable, Identifiable, Sendable {
    var id: UUID
    var startedAt: Date
    var endedAt: Date
    var height: Int
    var bestStreak: Int
    var checkedAttempts: Int
    var reason: String
}

enum RoundPhase: String, Codable, Sendable {
    case ready, preparing, studying, recalling, paused, evaluating, saving, saveFailed, result
}
struct DailyBlueprintInfo: Codable, Equatable, Sendable {
    let day: String
    let title: String
    let sourceID: String
}
struct RoundDraft: Codable, Sendable {
    var roundID: UUID
    var mode: GameMode
    var levelID: String?
    var buildID: UUID?
    var runID: UUID?
    var phase: RoundPhase
    var pattern: Pattern
    var answer: PlayerAnswer
    var practiceConfiguration: PracticeConfiguration?
    var revision: Int = 0
    var practiceStreak: Int = 0
    var daily: DailyBlueprintInfo?
}

struct AttemptResult: Codable, Identifiable, Sendable {
    var id: UUID { roundID }
    let roundID: UUID
    let buildID: UUID?
    let runID: UUID?
    let date: Date
    let mode: GameMode
    let levelID: String?
    let contentVersion: String
    let pattern: Pattern
    let answer: PlayerAnswer
    let success: Bool
    let accuracy: Double
    let correctCells: [Int]
    let missedCells: [Int]
    let extraCells: [Int]
    let correctSteps: Int
    var daily: DailyBlueprintInfo?
    var remainingStability: Int?
    var starsAwarded: Int = 0
    var bestStars: Int = 0
    var height: Int = 0
    var streak: Int = 0
    var firstCompletion = false
    var completedDistrictID: String?
    var newRecord = false
    var collapsed: Bool { remainingStability == 0 }
    var rule: MemoryRule { pattern.rule }
    var roundedAccuracy: Int { Int(accuracy.rounded()) }
    var title: String {
        if collapsed { return "Build Collapsed" }
        if success { return rule == .sequence ? "Sequence Matched" : "Exact Match" }
        return "Try Again"
    }
}

enum RivetStep: String, Codable, Hashable, CaseIterable, Sendable {
    case welcome, yard, roundReady, recall, result
}

struct AppArchive: Codable, Sendable {
    var schemaVersion = 1
    var contentVersion = "1.0.0"
    var revision: Int = 0
    var onboardingCompleted = false
    // Older archives lack this key and stay opted out. Only new archives start the tour.
    var remainingRivetSteps: Set<String>? = Set(RivetStep.allCases.map(\.rawValue))
    var settings = GameSettings()
    var campaignProgress: [String: CampaignLevelProgress] = [:]
    var districtPresentations: Set<String> = []
    var finalePresented = false
    var activeCampaignBuilds: [String: CampaignBuild] = [:]
    var endlessRun: EndlessRun?
    var endlessRecords = EndlessRecords()
    var attempts: [AttemptResult] = []
    var runSummaries: [RunSummary] = []
    var activeRoundDraft: RoundDraft?
    var pendingResultPresentation: AttemptResult?
    // Receipts outlive the bounded history, so trimming never permits reapplication.
    var appliedRoundIDs: Set<UUID> = []
    // Kept separately from the capped attempt history. Older archives have no daily entries.
    var completedBlueprints: [String: String]?
    var practiceConfigurations: [String: PracticeConfiguration] = [:]
    var practiceLastPatterns: [String: Pattern] = [:]
    var lastHistoryRule: MemoryRule = .recall
    var floors: Int { campaignProgress.values.filter { $0.bestStars > 0 }.count }
    var stars: Int { campaignProgress.values.reduce(0) { $0 + $1.bestStars } }
    var endlessUnlocked: Bool { (campaignProgress["L06"]?.bestStars ?? 0) > 0 }
    var currentLevelID: String { String(format: "L%02d", min(30, floors + 1)) }
    func hasCompletedBlueprint(day: String, sourceID: String) -> Bool {
        guard let completedBlueprints else { return false }
        return completedBlueprints[day] != nil || completedBlueprints.values.contains(sourceID)
    }
    func bestStars(for levelID: String) -> Int { campaignProgress[levelID]?.bestStars ?? 0 }
    func isUnlocked(_ levelID: String) -> Bool {
        guard let number = Int(levelID.dropFirst()), (1...30).contains(number) else { return false }
        return (1..<number).allSatisfy { bestStars(for: String(format: "L%02d", $0)) > 0 }
    }
    func practice(for rule: MemoryRule) -> PracticeConfiguration { practiceConfigurations[rule.rawValue] ?? .defaults(for: rule) }
    var improvementLevelID: String? { (1...30).map { String(format: "L%02d", $0) }.first { bestStars(for: $0) < 3 } }
}
