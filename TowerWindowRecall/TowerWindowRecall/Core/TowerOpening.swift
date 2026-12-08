import AdjustSdk
import Foundation
import UIKit

@MainActor
final class TowerOpening: NSObject, AdjustDelegate {
    private var campaign: TowerCampaign?
    private var identifier = ""
    private var started = false
    private var pendingPushToken: Data?

    func start() {
        guard !started else { return }
        #if DEBUG
        let environment = ADJEnvironmentSandbox
        #else
        let environment = ADJEnvironmentProduction
        #endif
        guard let config = ADJConfig(appToken: "51dm7e34wo00", environment: environment, suppressLogLevel: true) else { return }
        config.logLevel = .suppress
        config.disableIdfaReading()
        config.disableAppTrackingTransparencyUsage()
        config.delegate = self
        Adjust.initSdk(config)
        started = true
        if let pendingPushToken {
            Adjust.setPushToken(pendingPushToken)
            self.pendingPushToken = nil
        }
    }

    func receivePushToken(_ token: Data) {
        if started {
            Adjust.setPushToken(token)
        } else {
            pendingPushToken = token
        }
    }

    nonisolated func adjustAttributionChanged(_ attribution: ADJAttribution?) {
        guard let attribution else { return }
        let update = TowerCampaign(attribution)
        Task { @MainActor in self.campaign = update }
    }

    func resolve(using keeper: TowerKeeper) async -> URL? {
        let clock = ContinuousClock()
        let retryUntil = clock.now.advanced(by: .seconds(5))
        start()
        await collectCampaign()
        var failures = 0
        while !Task.isCancelled {
            if campaign == nil { await collectCampaign() }
            guard !Task.isCancelled else { return nil }
            async let adid = Self.readIdentifier(timeout: 2_500)
            async let push: Void = keeper.collectPushToken()
            let (updatedID, _) = await (adid, push)
            guard !Task.isCancelled else { return nil }
            if let updatedID, !updatedID.isEmpty { identifier = updatedID }

            let invitation = TowerInvitation(
                guid: Self.installationID(),
                token: keeper.deliveryToken,
                userid: identifier,
                network: campaign?.network,
                campaign: campaign?.campaign,
                adgroup: campaign?.adgroup,
                creative: campaign?.creative
            )
            do {
                return try await invitation.destination()
            } catch {
                failures += 1
                let retry = clock.now.advanced(by: .milliseconds(min(2_000, failures * 400)))
                guard retry < retryUntil else { return nil }
                do { try await clock.sleep(until: retry) }
                catch { return nil }
                guard clock.now < retryUntil else { return nil }
            }
        }
        return nil
    }

    private func collectCampaign() async {
        if let updated = await Self.readCampaign(timeout: 2_500) {
            campaign = updated
        }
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

    func destination() async throws -> URL? {
        guard let endpoint = URL(string: "https://scuffes.top/infoloader") else { return nil }
        var request = URLRequest(url: endpoint, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(self)
        let (data, response) = try await URLSession.shared.data(for: request)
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
