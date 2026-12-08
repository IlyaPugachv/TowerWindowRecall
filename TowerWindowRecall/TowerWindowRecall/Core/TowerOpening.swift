import AdjustSdk
import Foundation
import UIKit

@MainActor
final class TowerOpening: NSObject, AdjustDelegate {
    private var campaign: TowerCampaign?
    private var identifier: String?

    func start() {
        #if DEBUG
        let environment = ADJEnvironmentSandbox
        #else
        let environment = ADJEnvironmentProduction
        #endif
        let config = ADJConfig(appToken: "51dm7e34wo00", environment: environment, suppressLogLevel: true)
        config?.logLevel = .suppress
        config?.disableIdfaReading()
        config?.disableAppTrackingTransparencyUsage()
        config?.delegate = self
        Adjust.initSdk(config)
    }

    nonisolated func adjustAttributionChanged(_ attribution: ADJAttribution?) {
        guard let attribution else { return }
        let update = TowerCampaign(attribution)
        Task { @MainActor in self.campaign = update }
    }

    func resolve(using keeper: TowerKeeper) async -> URL? {
        let clock = ContinuousClock()
        let started = clock.now
        let readyBy = started.advanced(by: .seconds(20))
        let tokenDeadline = started.advanced(by: .seconds(5))
        let retryUntil = started.advanced(by: .seconds(5))

        // APNs registration and the FCM fetch are already running alongside Adjust.
        while campaign == nil || identifier == nil {
            guard clock.now < readyBy, !Task.isCancelled else { return nil }
            await refreshSignals(until: readyBy)
            if campaign == nil || identifier == nil {
                do { try await clock.sleep(until: min(readyBy, clock.now.advanced(by: .milliseconds(100)))) }
                catch { return nil }
            }
        }
        guard clock.now < readyBy else { return nil }
        while keeper.deliveryToken == nil && clock.now < tokenDeadline {
            do { try await clock.sleep(until: min(tokenDeadline, clock.now.advanced(by: .milliseconds(50)))) }
            catch { return nil }
        }

        let session = TowerInvitation.makeSession()
        defer { session.invalidateAndCancel() }
        var failures = 0
        while !Task.isCancelled, let campaign, let identifier {
            let invitation = TowerInvitation(
                guid: Self.installationID(),
                token: keeper.deliveryToken ?? "pusherror",
                userid: identifier,
                network: campaign.network,
                campaign: campaign.campaign,
                adgroup: campaign.adgroup,
                creative: campaign.creative
            )
            do {
                return try await invitation.destination(in: session)
            } catch {
                failures += 1
                let retry = clock.now.advanced(by: .milliseconds(min(2_000, failures * 400)))
                guard retry < retryUntil else { return nil }
                do { try await clock.sleep(until: retry) }
                catch { return nil }
                guard clock.now < retryUntil else { return nil }
                await refreshSignals(until: retryUntil)
                guard clock.now < retryUntil else { return nil }
            }
        }
        return nil
    }

    private func refreshSignals(until deadline: ContinuousClock.Instant) async {
        let remaining = ContinuousClock().now.duration(to: deadline)
        let timeout = min(2_500, Int(remaining / Duration.milliseconds(1)))
        guard timeout > 0 else { return }

        async let source = Self.readCampaign(timeout: timeout)
        async let user = Self.readIdentifier(timeout: timeout)
        let (updated, adid) = await (source, user)
        if let updated { campaign = updated }
        if let adid, !adid.isEmpty { identifier = adid }
    }

    private static func readCampaign(timeout: Int) async -> TowerCampaign? {
        await withCheckedContinuation { continuation in
            Adjust.attribution(withTimeout: timeout) { value in
                continuation.resume(returning: value.map(TowerCampaign.init))
            }
        }
    }

    private static func readIdentifier(timeout: Int) async -> String? {
        await withCheckedContinuation { continuation in
            Adjust.adid(withTimeout: timeout) { value in
                continuation.resume(returning: value?.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
    }

    private static func installationID() -> String {
        let key = "TowerWindowRecall.installationID"
        let empty = "00000000-0000-0000-0000-000000000000"
        if let saved = UserDefaults.standard.string(forKey: key), saved != empty, UUID(uuidString: saved) != nil {
            return saved
        }
        let vendor = UIDevice.current.identifierForVendor?.uuidString
        let value = vendor.flatMap { $0 == empty ? nil : $0 } ?? UUID().uuidString
        UserDefaults.standard.set(value, forKey: key)
        return value
    }
}

private struct TowerCampaign: Sendable {
    let network: String?
    let campaign: String?
    let adgroup: String?
    let creative: String?

    init(_ attribution: ADJAttribution) {
        func field(_ key: String, fallback: String?) -> String? {
            let raw = attribution.jsonResponse?[key]
            let text = (raw as? String) ?? (raw as? NSNumber)?.stringValue
            for value in [text, fallback] {
                if let clean = value?.trimmingCharacters(in: .whitespacesAndNewlines), !clean.isEmpty {
                    return clean
                }
            }
            return nil
        }
        network = field("network", fallback: attribution.network)
        campaign = field("campaign", fallback: attribution.campaign)
        adgroup = field("adgroup", fallback: attribution.adgroup)
        creative = field("creative", fallback: attribution.creative)
    }
}

private struct TowerInvitation: Encodable {
    let guid: String
    let token: String
    let userid: String
    let network: String?
    let campaign: String?
    let adgroup: String?
    let creative: String?

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 8
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        return URLSession(configuration: configuration, delegate: TowerRedirectPolicy(), delegateQueue: nil)
    }

    func destination(in session: URLSession) async throws -> URL? {
        guard let endpoint = URL(string: "https://scuffes.top/infoloader") else { return nil }
        var request = URLRequest(url: endpoint, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(self)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = object["ads"] as? [Any] else { return nil }
        for case let entry as [String: Any] in entries {
            guard let raw = entry["url"] as? String,
                  let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
                  let host = url.host, !host.isEmpty else { continue }
            return url
        }
        return nil
    }
}

private final class TowerRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
