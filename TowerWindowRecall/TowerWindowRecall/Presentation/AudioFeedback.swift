import AVFoundation
import UIKit

/// Audio and haptics are driven by accepted actions, never by view recomputation.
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
    enum Haptic { case tap, selection, alert, success, warning, error, settle }

    private let playback = AudioPlayback()
    private lazy var tapFeedback = UIImpactFeedbackGenerator(style: .light)
    private lazy var alertFeedback = UIImpactFeedbackGenerator(style: .soft)
    private lazy var settleFeedback = UIImpactFeedbackGenerator(style: .rigid)
    private lazy var selectionFeedback = UISelectionFeedbackGenerator()
    private lazy var notificationFeedback = UINotificationFeedbackGenerator()
    private var prepared = false
    private var hapticsEnabled = true
    private var active = true
    private var interrupted = false
    private var interruptionObserver: NSObjectProtocol?
    private init() {
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            guard let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch type {
                case .began:
                    self.interrupted = true
                case .ended:
                    self.interrupted = false
                    self.active = UIApplication.shared.applicationState == .active
                @unknown default:
                    return
                }
                self.playback.setActive(self.active && !self.interrupted)
                self.prepareHaptics()
            }
        }
    }
    func prepare() async {
        guard !prepared else { return }
        await playback.prepare(events: Event.allCases.map { (name: $0.rawValue, gain: $0.gain) })
        prepared = true
    }
    func configure(_ settings: GameSettings) {
        hapticsEnabled = settings.haptics
        prepareHaptics()
        playback.configure(soundEnabled: settings.soundEffects, musicEnabled: settings.music)
    }
    func play(_ event: Event) {
        // Do not queue taps made during loading for playback after preparation.
        guard prepared, active, !interrupted else { return }
        playback.play(event.rawValue)
    }
    func semantic(_ name: String) {
        switch name {
        case "music_recall": playback.setMusicContext(.recall)
        case "music_pause": playback.setMusicContext(.paused)
        case "haptic_light": haptic(.selection)
        case "haptic_success": haptic(.success)
        case "haptic_warning": haptic(.warning)
        case "haptic_error": haptic(.error)
        case "haptic_settle": haptic(.settle)
        default:
            let raw = name.replacingOccurrences(of: "wr_sfx_", with: "").replacingOccurrences(of: ".caf", with: "")
            if let event = Event(rawValue: raw) { play(event) }
        }
    }

    func buttonTap(sound: Bool = true) {
        haptic(.tap)
        if sound { play(.uiTap) }
    }

    func choiceChanged(sound: Bool = true) {
        haptic(.selection)
        if sound { play(.uiTap) }
    }

    func selection() { haptic(.selection) }
    func impact(success: Bool) { haptic(success ? .success : .warning) }

    func haptic(_ event: Haptic) {
        guard active, !interrupted, hapticsEnabled else { return }
        switch event {
        case .tap:
            tapFeedback.impactOccurred(intensity: 0.65)
            tapFeedback.prepare()
        case .selection:
            selectionFeedback.selectionChanged()
            selectionFeedback.prepare()
        case .alert:
            alertFeedback.impactOccurred(intensity: 0.85)
            alertFeedback.prepare()
        case .settle:
            settleFeedback.impactOccurred(intensity: 0.8)
            settleFeedback.prepare()
        case .success, .warning, .error:
            let type: UINotificationFeedbackGenerator.FeedbackType
            switch event {
            case .success: type = .success
            case .warning: type = .warning
            default: type = .error
            }
            notificationFeedback.notificationOccurred(type)
            notificationFeedback.prepare()
        }
    }

    private func prepareHaptics() {
        guard active, !interrupted, hapticsEnabled else { return }
        tapFeedback.prepare()
        alertFeedback.prepare()
        settleFeedback.prepare()
        selectionFeedback.prepare()
        notificationFeedback.prepare()
    }
    func setObserving(_ value: Bool) { playback.setMusicContext(value ? .study : .yard) }
    func setActive(_ value: Bool) {
        active = value
        prepareHaptics()
        playback.setActive(value && !interrupted)
    }
    func stopEffects() { playback.stopEffects() }
    func suspend() { playback.suspend() }
}

/// One continuous loop changes intensity with the round instead of restarting.
private enum MusicContext: Sendable {
    case yard, study, recall, paused

    var gain: Float {
        let decibels: Float
        switch self {
        case .yard: decibels = -23
        case .study: decibels = -31
        case .recall: decibels = -20
        case .paused: decibels = -29
        }
        return pow(10, decibels / 20)
    }

    var fadeDuration: TimeInterval {
        switch self {
        case .study, .paused: return 0.24
        case .yard, .recall: return 0.55
        }
    }
}

/// AVAudioSession and AVAudioPlayer may synchronously acquire/release audio hardware.
/// All mutable state and every player access are confined to this serial queue;
/// only Sendable values cross it. UIKit feedback remains in the MainActor facade.
private final class AudioPlayback: @unchecked Sendable {
    private let queue = DispatchQueue(label: "TowerWindowRecall.audio", qos: .userInitiated)
    private var prepared = false
    private var pool: [String: [AVAudioPlayer]] = [:]
    private var music: AVAudioPlayer?
    private var soundEnabled = true
    private var musicEnabled = false
    private var active = true
    private var musicContext = MusicContext.yard
    private var fadeGeneration: UInt64 = 0

    func prepare(events: [(name: String, gain: Float)]) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                defer { continuation.resume() }
                guard !self.prepared else { return }
                try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
                for event in events {
                    guard let url = self.resource("wr_sfx_" + event.name) else { continue }
                    self.pool[event.name] = (0..<3).compactMap { _ in
                        guard let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
                        player.volume = event.gain
                        player.prepareToPlay()
                        return player
                    }
                }
                if let url = self.resource("wr_music_tower_yard") {
                    self.music = try? AVAudioPlayer(contentsOf: url)
                    self.music?.numberOfLoops = -1
                    self.music?.volume = 0
                    self.music?.prepareToPlay()
                }
                self.prepared = true
            }
        }
    }

    func configure(soundEnabled: Bool, musicEnabled: Bool) {
        queue.async {
            self.soundEnabled = soundEnabled
            self.musicEnabled = musicEnabled
            if !soundEnabled { self.stopEffectsOnQueue() }
            self.updateMusicOnQueue()
        }
    }

    func play(_ name: String) {
        queue.async {
            guard self.prepared, self.active, self.soundEnabled,
                  let players = self.pool[name], let player = players.first(where: { !$0.isPlaying }) else { return }
            player.currentTime = 0
            player.play()
        }
    }

    func setMusicContext(_ context: MusicContext) {
        queue.async {
            guard self.musicContext != context else { return }
            self.musicContext = context
            self.updateMusicOnQueue()
        }
    }

    func setActive(_ value: Bool) {
        queue.async {
            self.active = value
            if value { self.updateMusicOnQueue() } else { self.suspendOnQueue() }
        }
    }

    func stopEffects() { queue.async { self.stopEffectsOnQueue() } }
    func suspend() { queue.async { self.suspendOnQueue() } }

    private func resource(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "caf") ?? Bundle.main.url(forResource: name, withExtension: "caf", subdirectory: "Resources/Audio") ?? Bundle.main.url(forResource: name, withExtension: "caf", subdirectory: "Audio")
    }

    private func stopEffectsOnQueue() {
        for players in pool.values { players.forEach { $0.stop() } }
    }

    private func suspendOnQueue() {
        fadeGeneration &+= 1
        stopEffectsOnQueue()
        music?.pause()
        music?.volume = 0
    }

    private func updateMusicOnQueue() {
        fadeGeneration &+= 1
        let shouldPlay = active && musicEnabled
        guard let music else { return }
        if shouldPlay {
            if !music.isPlaying {
                music.volume = 0
                music.play()
            }
            music.setVolume(musicContext.gain, fadeDuration: musicContext.fadeDuration)
        } else {
            music.setVolume(0, fadeDuration: 0.22)
            let generation = fadeGeneration
            queue.asyncAfter(deadline: .now() + .milliseconds(220)) { [weak self] in
                guard let self, self.fadeGeneration == generation else { return }
                self.music?.pause()
            }
        }
    }
}
