import AVFoundation
import UIKit

/// Audio is driven by accepted actions, never by view recomputation.
@MainActor
final class AudioFeedback {
    static let shared = AudioFeedback()
    enum Event: String, CaseIterable {
        case uiTap = "ui_tap", mark, unmark, roundStart = "round_start"
        case recallReady = "recall_ready", check, craneLift = "crane_lift"
        case floorSettle = "floor_settle", stabilityCrack = "stability_crack"
        case collapse, districtComplete = "district_complete", newRecord = "new_record"
        var gain: Float {
            let decibels: Float
            switch self {
            case .uiTap, .recallReady: decibels = -19
            case .mark: decibels = -16
            case .unmark, .roundStart, .craneLift: decibels = -18
            case .check: decibels = -20
            case .floorSettle: decibels = -14
            case .stabilityCrack, .collapse: decibels = -17
            case .districtComplete, .newRecord: decibels = -15
            }
            return pow(10, decibels / 20)
        }
    }
    private var pool: [Event: [AVAudioPlayer]] = [:]
    private var music: AVAudioPlayer?
    private var soundEnabled = true
    private var musicEnabled = false
    private var hapticsEnabled = true
    private var active = true
    private var observing = false
    private var fadeTask: Task<Void, Never>?
    private var interruptionObserver: NSObjectProtocol?
    private init() {
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor in
                guard let self else { return }
                if type == AVAudioSession.InterruptionType.began.rawValue { self.setActive(false) }
                else { self.setActive(UIApplication.shared.applicationState == .active) }
            }
        }
    }
    func prepare() {
        guard pool.isEmpty else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        for event in Event.allCases {
            guard let url = resource("wr_sfx_" + event.rawValue) else { continue }
            pool[event] = (0..<3).compactMap { _ in
                guard let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
                player.volume = event.gain
                player.prepareToPlay()
                return player
            }
        }
        if let url = resource("wr_music_tower_yard") {
            music = try? AVAudioPlayer(contentsOf: url)
            music?.numberOfLoops = -1
            music?.volume = 0
            music?.prepareToPlay()
        }
    }
    private func resource(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "caf") ?? Bundle.main.url(forResource: name, withExtension: "caf", subdirectory: "Resources/Audio") ?? Bundle.main.url(forResource: name, withExtension: "caf", subdirectory: "Audio")
    }
    func configure(_ settings: GameSettings) {
        soundEnabled = settings.soundEffects
        musicEnabled = settings.music
        hapticsEnabled = settings.haptics
        if !soundEnabled { stopEffects() }
        updateMusic()
    }
    func play(_ event: Event) {
        guard active, soundEnabled else { return }
        guard let players = pool[event], let player = players.first(where: { !$0.isPlaying }) else { return }
        player.currentTime = 0
        player.play()
    }
    func semantic(_ name: String) {
        let raw = name.replacingOccurrences(of: "wr_sfx_", with: "").replacingOccurrences(of: ".caf", with: "")
        if let event = Event(rawValue: raw) { play(event) }
    }

    func selection() {
        guard active, hapticsEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
    func impact(success: Bool) {
        guard active, hapticsEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(success ? .success : .warning)
    }
    func setObserving(_ value: Bool) { observing = value; updateMusic() }
    func setActive(_ value: Bool) {
        active = value
        if !value { suspend() } else { updateMusic() }
    }
    func stopEffects() { for players in pool.values { players.forEach { $0.stop() } } }
    func suspend() {
        fadeTask?.cancel()
        stopEffects()
        music?.pause()
        music?.volume = 0
    }
    private func updateMusic() {
        fadeTask?.cancel()
        let shouldPlay = active && musicEnabled && !observing
        guard let music else { return }
        if shouldPlay {
            if !music.isPlaying { music.play() }
            music.setVolume(pow(10, -23.0 / 20), fadeDuration: 0.26)
        } else {
            music.setVolume(0, fadeDuration: 0.22)
            fadeTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
                self?.music?.pause()
            }
        }
    }
}
