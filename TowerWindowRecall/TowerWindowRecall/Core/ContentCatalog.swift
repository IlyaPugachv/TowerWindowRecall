import Foundation

struct ContentCatalog: Decodable, Sendable {
    struct Coordinates: Decodable, Sendable {
        let indexBase: Int
        let rowOrigin: String
        let columnOrder: String
        let indexFormula: String
    }
    struct Campaign: Decodable, Sendable {
        let defaultStability: Int
        let starAward: String
        let stageOrder: [String]
    }
    struct EndlessBand: Decodable, Sendable {
        let difficultyBand: Int
        let grid: FacadeSize
        let recallTargetCount: Int
        let sequenceLength: Int
        let focusTargetCount: Int
        let distractorCount: Int
    }
    struct Endless: Decodable, Sendable {
        let rules: [MemoryRule]
        let unlockAfterLevelID: String
        let stability: Int
        let successfulFloorsPerBand: Int
        let maxBand: Int
        let bands: [EndlessBand]
    }
    struct Practice: Decodable, Sendable {
        struct Bound: Decodable, Sendable {
            let min: Int
            let maxCap: Int
            let reservedCells: Int?
            let reserveTargetCount: Bool?
        }
        struct Recall: Decodable, Sendable { let targetCount: Bound }
        struct Sequence: Decodable, Sendable { let length: Bound }
        struct Focus: Decodable, Sendable { let targetCount: Bound; let distractorCount: Bound }
        struct Tempo: Decodable, Sendable { let id: String; let title: String; let pulseOnMs: Int; let pulseGapMs: Int }
        let gridOptions: [FacadeSize]
        let revealDurationsMs: [Int]
        let sequenceTempos: [Tempo]
        let recall: Recall
        let sequence: Sequence
        let focus: Focus
    }
    let schemaVersion: Int
    let contentVersion: String
    let coordinateSystem: Coordinates
    let campaign: Campaign
    let districts: [DistrictDefinition]
    let levels: [LevelDefinition]
    let endless: Endless
    let practice: Practice

    func level(_ id: String) -> LevelDefinition? { levels.first { $0.id == id } }
    func district(_ id: String) -> DistrictDefinition? { districts.first { $0.id == id } }
    func nextLevel(after id: String) -> LevelDefinition? {
        guard let index = campaign.stageOrder.firstIndex(of: id), index + 1 < campaign.stageOrder.count else { return nil }
        return level(campaign.stageOrder[index + 1])
    }
    static func load(bundle: Bundle = .main) throws -> ContentCatalog {
        guard let url = bundle.url(forResource: "content", withExtension: "json") else { throw CatalogError.invalid("Missing content.json") }
        let catalog = try JSONDecoder().decode(ContentCatalog.self, from: Data(contentsOf: url))
        try catalog.validate()
        return catalog
    }
    func validate() throws {
        func require(_ value: Bool, _ detail: String) throws { if !value { throw CatalogError.invalid(detail) } }
        let ids = (1...30).map { String(format: "L%02d", $0) }
        let districtIDs = (1...5).map { String(format: "D%02d", $0) }
        let grids: [FacadeSize] = [.small, .small, .medium, .medium, .tall]
        let recallCounts = [[2,3], [4,5], [5,6], [7,8], [9,10]]
        let sequenceCounts = [[2,3], [3,4], [4,5], [5,6], [6,7]]
        let focusCounts = [[2,3], [3,4], [4,5], [5,6], [6,7]]
        let order: [MemoryRule] = [.recall, .recall, .sequence, .sequence, .focus, .focus]
        try require(schemaVersion == 1 && contentVersion == "1.0.0", "Unsupported content version")
        try require(coordinateSystem.indexBase == 0 && coordinateSystem.rowOrigin == "bottom" && coordinateSystem.columnOrder == "leftToRight" && coordinateSystem.indexFormula == "row * columns + column", "Coordinate system")
        try require(campaign.stageOrder == ids && campaign.defaultStability == 3 && campaign.starAward == "remainingStability", "Campaign order or awards")
        try require(levels.count == 30 && Set(levels.map(\.id)) == Set(ids), "Level IDs")
        try require(Set(levels.map(\.title)).count == 30 && levels.allSatisfy { !$0.title.isEmpty && $0.title.count <= 32 && $0.title.unicodeScalars.allSatisfy { $0.value < 128 } }, "Level titles")
        try require(districts.map(\.id) == districtIDs, "District IDs")
        let titles = ["Canal Yard", "Brick Quarter", "Copper Heights", "Glass Harbor", "Skyline Crown"]
        for (index, district) in districts.enumerated() {
            try require(district.title == titles[index] && district.grid == grids[index], "District geometry")
            try require(district.levelIDs == Array(ids[(index * 6)..<(index * 6 + 6)]), "District levels")
            try require(district.facadeAssetID == String(format: "wr_facade_%02d", index + 1)
                        && district.backgroundID == DistrictDefinition.backgroundAssetID(for: index + 1), "District assets")
            for (position, id) in district.levelIDs.enumerated() {
                guard let level = level(id) else { throw CatalogError.invalid("Missing level \(id)") }
                try require(level.districtID == district.id && level.difficultyBand == index + 1 && level.grid == district.grid && level.rule == order[position], "Level mapping \(id)")
                try PatternGenerator.validate(level.pattern, uniqueSequence: index < 2)
                switch level.rule {
                case .recall:
                    try require(level.targetCells.count == recallCounts[index][position % 2] && level.revealMs == 4000 && level.pulseOnMs == 0 && level.pulseGapMs == 0, "Recall counts or timing \(id)")
                case .sequence:
                    try require(level.sequence.count == sequenceCounts[index][position % 2] && level.revealMs == 0 && level.pulseOnMs == 600 && level.pulseGapMs == 200, "Sequence counts or timing \(id)")
                case .focus:
                    try require(level.targetCells.count == focusCounts[index][position % 2] && level.distractorCells.count == index + 2 && level.revealMs == 4000 && level.pulseOnMs == 0 && level.pulseGapMs == 0, "Focus counts or timing \(id)")
                }
            }
        }
        try require(endless.rules == [.recall, .sequence, .focus] && endless.unlockAfterLevelID == "L06" && endless.stability == 3 && endless.successfulFloorsPerBand == 6 && endless.maxBand == 5 && endless.bands.count == 5, "Endless configuration")
        for (index, band) in endless.bands.enumerated() {
            try require(band.difficultyBand == index + 1 && band.grid == grids[index] && band.recallTargetCount == recallCounts[index][1] && band.sequenceLength == sequenceCounts[index][1] && band.focusTargetCount == focusCounts[index][1] && band.distractorCount == index + 2, "Endless band")
        }
        try require(practice.gridOptions == FacadeSize.all && practice.revealDurationsMs == [3000,4000,6000,8000], "Practice geometry or timing")
        try require(practice.sequenceTempos.count == 3, "Practice tempos")
        for (index, tempo) in practice.sequenceTempos.enumerated() {
            let expected = SequenceTempo.allCases[index]
            try require(tempo.id == expected.rawValue && tempo.title == expected.title && tempo.pulseOnMs == expected.pulseOnMs && tempo.pulseGapMs == expected.pulseGapMs, "Practice tempo")
        }
        try require(practice.recall.targetCount.min == 1 && practice.recall.targetCount.maxCap == 16 && practice.recall.targetCount.reservedCells == 1, "Recall bounds")
        try require(practice.sequence.length.min == 2 && practice.sequence.length.maxCap == 12, "Sequence bounds")
        try require(practice.focus.targetCount.min == 1 && practice.focus.targetCount.maxCap == 10 && practice.focus.targetCount.reservedCells == 2, "Focus target bounds")
        try require(practice.focus.distractorCount.min == 1 && practice.focus.distractorCount.maxCap == 8 && practice.focus.distractorCount.reserveTargetCount == true, "Focus distractor bounds")
        for grid in practice.gridOptions {
            try require(min(practice.recall.targetCount.maxCap, grid.cellCount - (practice.recall.targetCount.reservedCells ?? 0)) >= practice.recall.targetCount.min, "Empty Recall range")
            let targetMaximum = min(practice.focus.targetCount.maxCap, grid.cellCount - (practice.focus.targetCount.reservedCells ?? 0))
            try require(targetMaximum >= practice.focus.targetCount.min && min(practice.focus.distractorCount.maxCap, grid.cellCount - targetMaximum) >= practice.focus.distractorCount.min, "Empty Focus range")
        }
    }
}

enum CatalogError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { switch self { case .invalid(let detail): "Game content could not be loaded. \(detail)" } }
}
