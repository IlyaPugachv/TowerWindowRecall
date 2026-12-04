import Foundation

/// Projects the published solution onto a facade. Tower coordinates and chess ranks
/// both start at the bottom, so a higher destination also lights a higher floor.
enum LichessBlueprint {
    private struct Response: Decodable {
        struct Puzzle: Decodable {
            let id: String
            let solution: [String]
        }
        let puzzle: Puzzle
    }

    static func make(from data: Data, on date: Date) throws -> DailyBlueprint {
        let puzzle = try JSONDecoder().decode(Response.self, from: data).puzzle
        guard (1...128).contains(puzzle.solution.count) else { throw CatalogError.invalid("Invalid daily puzzle") }

        let grid = FacadeSize.medium
        var departures: [Int] = []
        var arrivals: [Int] = []
        var route: [Int] = []
        for move in puzzle.solution {
            let bytes = Array(move.utf8)
            // UCI moves are two squares and an optional promotion (q, r, b or n).
            guard bytes.count == 4 || (bytes.count == 5 && "qrbn".utf8.contains(bytes[4])),
                  let from = window(file: bytes[0], rank: bytes[1], grid: grid),
                  let to = window(file: bytes[2], rank: bytes[3], grid: grid) else {
                throw CatalogError.invalid("Invalid daily move")
            }
            if !departures.contains(from) { departures.append(from) }
            if !arrivals.contains(to) { arrivals.append(to) }
            if route.last != from { route.append(from) }
            if route.last != to { route.append(to) }
        }

        // The ID selects a lesson type. Every playable coordinate comes from the
        // solution, including the distractors (departure windows in the focus lesson).
        let variant = puzzle.id.utf8.reduce(0) { ($0 + Int($1)) % 3 }
        let targets = Array(arrivals.prefix(5))
        let distractors = Array(departures.filter { !arrivals.contains($0) }.prefix(3))
        let pattern: Pattern
        let title: String
        if variant == 1, route.count >= 2 {
            let steps = Array(route.prefix(6))
            pattern = Pattern(rule: .sequence, grid: grid, sequence: steps,
                              revealMs: 0, pulseOnMs: 650, pulseGapMs: 250)
            title = "Crane Route · \(steps.count) signals"
        } else if variant == 2, !distractors.isEmpty {
            pattern = Pattern(rule: .focus, grid: grid, targetCells: targets, distractorCells: distractors)
            title = targets.count == 1 ? "Signal Watch · 1 target" : "Signal Watch · \(targets.count) targets"
        } else {
            pattern = Pattern(rule: .recall, grid: grid, targetCells: targets)
            title = targets.count == 1 ? "Night Shift · 1 window" : "Night Shift · \(targets.count) windows"
        }
        return DailyBlueprint(day: DailyBlueprint.dayKey(for: date), title: title,
                              pattern: pattern, sourceID: puzzle.id)
    }

    private static func window(file: UInt8, rank: UInt8, grid: FacadeSize) -> Int? {
        let files = UInt8(ascii: "a")...UInt8(ascii: "h")
        let ranks = UInt8(ascii: "1")...UInt8(ascii: "8")
        guard files.contains(file), ranks.contains(rank) else { return nil }
        let column = Int(file - files.lowerBound) * grid.columns / 8
        let row = Int(rank - ranks.lowerBound) * grid.rows / 8
        return row * grid.columns + column
    }
}
