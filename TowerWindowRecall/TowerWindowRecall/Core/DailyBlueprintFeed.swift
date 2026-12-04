import Foundation
import Observation

struct DailyBlueprint: Codable, Hashable, Sendable {
    let day: String
    let title: String
    let pattern: Pattern
    let sourceID: String

    fileprivate static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        return formatter
    }()

    static func dayKey(for date: Date) -> String { formatter.string(from: date) }

    fileprivate static func date(forDay day: String) -> Date? {
        guard day.utf8.count == 10, let date = formatter.date(from: day), dayKey(for: date) == day else { return nil }
        return date
    }

    func validate() throws {
        guard Self.date(forDay: day) != nil, (1...72).contains(title.count),
              (1...32).contains(sourceID.utf8.count),
              sourceID.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) }),
              title == title.trimmingCharacters(in: .whitespacesAndNewlines),
              title.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil,
              !pattern.guided, (1...5).contains(pattern.difficultyBand),
              pattern.targetCells.count <= 16, pattern.distractorCells.count <= 8,
              pattern.sequence.count <= 12 else { throw DailyFeedError.invalidContent }
        if pattern.rule == .sequence {
            guard pattern.sequence.count >= 2, (200...2000).contains(pattern.pulseOnMs),
                  (0...1000).contains(pattern.pulseGapMs) else { throw DailyFeedError.invalidContent }
        } else {
            guard (1000...10_000).contains(pattern.revealMs) else { throw DailyFeedError.invalidContent }
        }
        try PatternGenerator.validate(pattern)
    }
}

private enum DailyFeedError: Error {
    case invalidContent, invalidResponse
    case rateLimited(until: Date)
}

private enum LichessDailyRequest {
    private static let endpoint = URL(string: "https://lichess.org/api/puzzle/daily")!
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 20
        return URLSession(configuration: configuration)
    }()

    static func download(on date: Date) async throws -> DailyBlueprint {
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.bytes(for: request)
        let limit = 512 * 1024
        guard let http = response as? HTTPURLResponse, http.url?.scheme?.lowercased() == "https" else {
            bytes.task.cancel()
            throw DailyFeedError.invalidResponse
        }
        if http.statusCode == 429 {
            bytes.task.cancel()
            throw DailyFeedError.rateLimited(until: retryDate(after: http))
        }
        guard http.statusCode == 200,
              http.expectedContentLength <= Int64(limit) else {
            bytes.task.cancel()
            throw DailyFeedError.invalidResponse
        }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else {
                bytes.task.cancel()
                throw DailyFeedError.invalidResponse
            }
            data.append(byte)
        }
        let fresh = try LichessBlueprint.make(from: data, on: date)
        try fresh.validate()
        return fresh
    }

    private static func retryDate(after response: HTTPURLResponse) -> Date {
        let now = Date()
        let earliestRetry = now.addingTimeInterval(60)
        guard let header = response.value(forHTTPHeaderField: "Retry-After") else { return earliestRetry }
        if let seconds = TimeInterval(header), seconds.isFinite {
            return max(earliestRetry, now.addingTimeInterval(seconds))
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = DailyBlueprint.calendar.timeZone
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return max(earliestRetry, formatter.date(from: header) ?? earliestRetry)
    }
}

@MainActor @Observable
final class DailyBlueprintFeed {
    enum State { case idle, loading, ready, waiting, unavailable }

    private struct Request {
        let id = UUID()
        let day: String
        let task: Task<DailyBlueprint, Error>
    }

    private static let cacheKey = "dailyBlueprint.lichess.v1"
    private static let retryKey = "dailyBlueprint.retryAfter"
    @ObservationIgnored private var retryAfter: Date?
    private var blueprint: DailyBlueprint?
    private(set) var state: State = .idle
    @ObservationIgnored private var request: Request?

    var current: DailyBlueprint? {
        guard let blueprint, blueprint.day == DailyBlueprint.dayKey(for: Date()) else { return nil }
        return blueprint
    }

    init() {
        retryAfter = UserDefaults.standard.object(forKey: Self.retryKey) as? Date
        if let data = UserDefaults.standard.data(forKey: Self.cacheKey),
           let cached = try? JSONDecoder().decode(DailyBlueprint.self, from: data),
           (try? cached.validate()) != nil {
            blueprint = cached
            if cached.day == DailyBlueprint.dayKey(for: Date()) { state = .ready }
        }
    }

    func refresh() async {
        if current != nil { return }
        let now = Date()
        if let retryAfter {
            if retryAfter > now {
                state = .waiting
                return
            }
            self.retryAfter = nil
            UserDefaults.standard.removeObject(forKey: Self.retryKey)
        }
        let day = DailyBlueprint.dayKey(for: now)
        let pending: Request
        if let request, request.day == day {
            pending = request
        } else {
            request?.task.cancel()
            let task = Task.detached(priority: .utility) { try await LichessDailyRequest.download(on: now) }
            pending = Request(day: day, task: task)
            request = pending
            state = .loading
        }
        let result = await pending.task.result
        guard request?.id == pending.id else { return }
        request = nil
        if case .failure(let error) = result, let feedError = error as? DailyFeedError,
           case .rateLimited(let until) = feedError {
            retryAfter = until
            UserDefaults.standard.set(until, forKey: Self.retryKey)
        }
        guard day == DailyBlueprint.dayKey(for: Date()) else {
            state = .idle
            return
        }
        switch result {
        case .success(let fresh):
            // The provider can publish its next puzzle after our UTC day has changed.
            guard fresh.day == day, blueprint?.sourceID != fresh.sourceID else {
                retryAfter = Date().addingTimeInterval(600)
                state = .waiting
                return
            }
            if let data = try? JSONEncoder().encode(fresh) {
                UserDefaults.standard.set(data, forKey: Self.cacheKey)
            }
            blueprint = fresh
            state = .ready
        case .failure:
            state = retryAfter == nil ? .unavailable : .waiting
        }
    }

    /// Run while Tower Yard is visible and active. Changes of UTC date also apply
    /// when the player leaves the yard on screen overnight.
    func observe() async {
        while !Task.isCancelled {
            let day = DailyBlueprint.dayKey(for: Date())
            await refresh()
            guard !Task.isCancelled else { return }
            let now = Date()
            if DailyBlueprint.dayKey(for: now) != day { continue }
            guard let interval = DailyBlueprint.calendar.dateInterval(of: .day, for: now) else { return }
            let untilMidnight = interval.end.timeIntervalSince(now)
            let retryDelay = retryAfter.map { max(1, $0.timeIntervalSince(now)) } ?? 300
            let delay = state == .ready ? untilMidnight : min(retryDelay, untilMidnight)
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
        }
    }

    func reset() {
        request?.task.cancel()
        request = nil
        blueprint = nil
        state = .idle
        retryAfter = nil
        UserDefaults.standard.removeObject(forKey: Self.cacheKey)
        UserDefaults.standard.removeObject(forKey: Self.retryKey)
    }
}
