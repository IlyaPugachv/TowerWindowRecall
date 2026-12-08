import Foundation

struct TowerGuideCopy: Codable, Sendable {
    struct Example: Codable, Sendable {
        let label, question, answer: String
    }

    struct Section: Codable, Sendable {
        let heading, body: String
    }

    struct Question: Codable, Sendable {
        let question, answer: String
    }

    let title, heading, intro: String
    let example: Example
    let sections: [Section]
    let faq: [Question]

    fileprivate var isValid: Bool {
        func valid(_ text: String, _ limit: Int) -> Bool {
            text.utf16.count <= limit && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let noExample = example.label.isEmpty && example.question.isEmpty && example.answer.isEmpty
        return valid(title, 100) && valid(heading, 160) && valid(intro, 2400)
            && (noExample || (valid(example.label, 160) && valid(example.question, 300) && valid(example.answer, 2400)))
            && sections.count <= 12 && sections.allSatisfy { valid($0.heading, 160) && valid($0.body, 2400) }
            && faq.count <= 12 && faq.allSatisfy { valid($0.question, 300) && valid($0.answer, 2400) }
    }
}

enum TowerGuidePublication {
    private struct Manifest: Decodable {
        let schema: Int
        let slug: String
        let pageURL: URL
        let useReserve: Bool
        let revision: Int
        let content: TowerGuideCopy

        static func read(_ data: Data?) -> Manifest? {
            guard let data, data.count <= 512_000,
                  let entry = try? JSONDecoder().decode(Manifest.self, from: data),
                  entry.schema == 1, entry.slug == "tower-window-recall", entry.revision > 0,
                  entry.content.isValid,
                  entry.pageURL.absoluteString == "https://daily-punchline-guide.brawnypig4096.chatgpt.site/guides/tower-window-recall" else { return nil }
            return entry
        }
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private static let index = URL(string: "https://ilyapugachv.github.io/game-guides/tower-window-recall.json")!
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForResource = 10
        return URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }()

    private static func fetch(_ url: URL, type: String) async -> Data? {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        guard !Task.isCancelled, let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url == url, http.mimeType == type, data.count <= 2_000_000 else { return nil }
        return data
    }

    static func load() async -> String? {
        guard let entry = Manifest.read(await fetch(index, type: "application/json")),
              !entry.useReserve,
              let data = await fetch(entry.pageURL, type: "text/html"),
              let page = String(data: data, encoding: .utf8),
              page.contains(#"name="game-guide" content="tower-window-recall""#),
              let start = page.range(of: #"name="guide-revision" content=""#)?.upperBound,
              let end = page[start...].firstIndex(of: "\""),
              let version = Int(page[start..<end]), version >= entry.revision,
              let payload = page.range(of: #"<script type="application/json" id="guide-data">"#)?.upperBound,
              let stop = page[payload...].range(of: "</script>")?.lowerBound,
              let copy = try? JSONDecoder().decode(TowerGuideCopy.self, from: Data(page[payload..<stop].utf8)),
              copy.isValid, let head = page.range(of: "<head>") else { return nil }
        let policy = #"<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">"#
        return String(page[..<head.upperBound]) + policy + String(page[head.upperBound...])
    }
}
