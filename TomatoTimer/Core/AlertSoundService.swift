import AVFoundation
import Intents
import Observation
import OSLog

@MainActor
protocol PhaseAlertPlaying: AnyObject {
    func ring(for phase: TimerPhase)
    func stop()
}

@MainActor
protocol AlertAudioPlayer: AnyObject {
    var volume: Float { get set }
    var numberOfLoops: Int { get set }
    var onFinish: (() -> Void)? { get set }
    func play() -> Bool
    func stop()
}

@MainActor
private final class AlertFilePlayer: NSObject, AlertAudioPlayer, AVAudioPlayerDelegate {
    private let audio: AVAudioPlayer
    var onFinish: (() -> Void)?

    init(url: URL) throws {
        audio = try AVAudioPlayer(contentsOf: url)
        super.init()
        audio.delegate = self
    }

    var volume: Float {
        get { audio.volume }
        set { audio.volume = newValue }
    }

    var numberOfLoops: Int {
        get { audio.numberOfLoops }
        set { audio.numberOfLoops = newValue }
    }

    func play() -> Bool { audio.play() }
    func stop() { audio.stop() }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in self?.onFinish?() }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        Task { @MainActor [weak self] in self?.onFinish?() }
    }
}

@MainActor
@Observable
final class AlertSoundService: PhaseAlertPlaying {
    private static let defaultRingCount = 3
    let sounds: [AlertSound]
    var isRinging: Bool { playback == .ring }
    var previewingSoundID: AlertSound.ID? {
        guard case let .preview(id) = playback else { return nil }
        return id
    }

    private enum Playback: Equatable {
        case ring
        case preview(AlertSound.ID)
    }

    private let settings: Settings
    private let makePlayer: (URL) throws -> any AlertAudioPlayer
    private let sleep: (Duration) async throws -> Void
    private let shouldSuppressRing: () -> Bool
    private let logger = Logger(subsystem: "com.benson.TomatoTimer", category: "AlertSound")
    private var playback: Playback?
    @ObservationIgnored private var player: (any AlertAudioPlayer)?
    @ObservationIgnored private var timeout: Task<Void, Never>?

    convenience init(settings: Settings) {
        self.init(settings: settings, sounds: AlertSound.catalog(), makePlayer: { try AlertFilePlayer(url: $0) },
                  sleep: { try await Task.sleep(for: $0) }, shouldSuppressRing: {
            let focus = INFocusStatusCenter.default
            return focus.authorizationStatus == .authorized && focus.focusStatus.isFocused == true
        })
    }

    init(
        settings: Settings,
        sounds: [AlertSound],
        makePlayer: @escaping (URL) throws -> any AlertAudioPlayer,
        sleep: @escaping (Duration) async throws -> Void,
        shouldSuppressRing: @escaping () -> Bool = { false }
    ) {
        self.settings = settings
        self.sounds = sounds
        self.makePlayer = makePlayer
        self.sleep = sleep
        self.shouldSuppressRing = shouldSuppressRing
        observePlaybackSettings()
    }

    deinit {
        timeout?.cancel()
    }

    /// Preview once. Selecting the same preview again stops it.
    func play(sound: AlertSound) {
        let wasPreviewing = previewingSoundID == sound.id
        stop()
        guard settings.soundEnabled, !wasPreviewing else { return }
        start(sound, as: .preview(sound.id), additionalLoops: 0)
    }

    func ring(for phase: TimerPhase) {
        stop()
        guard settings.soundEnabled, !shouldSuppressRing() else { return }
        let fallback = phase == .focus ? AlertSound.defaultFocusID : AlertSound.defaultBreakID
        let selected = phase == .focus ? settings.focusAlertSoundID : settings.breakAlertSoundID
        guard let sound = sounds.first(where: { $0.id == selected }) ?? sounds.first(where: { $0.id == fallback }) else {
            return
        }
        let additionalLoops = settings.continuousRinging ? -1 : Self.defaultRingCount - 1
        start(sound, as: .ring, additionalLoops: additionalLoops)
    }

    func stop() {
        timeout?.cancel()
        timeout = nil
        let previousPlayer = player
        player = nil
        playback = nil
        previousPlayer?.onFinish = nil
        previousPlayer?.stop()
    }

    private func start(_ sound: AlertSound, as mode: Playback, additionalLoops: Int) {
        do {
            let player = try makePlayer(sound.url)
            player.volume = volume
            player.numberOfLoops = additionalLoops
            player.onFinish = { [weak self, weak player] in
                guard let self, let player, self.player === player else { return }
                self.stop()
            }
            guard player.play() else {
                logger.error("Could not begin playback: \(sound.id, privacy: .public)")
                return
            }
            self.player = player
            playback = mode
            guard additionalLoops < 0 else { return }
            let limit = Duration.seconds(settings.alertRingLimit.rawValue)
            timeout = Task { [weak self, sleep] in
                do { try await sleep(limit) }
                catch { return }
                guard !Task.isCancelled else { return }
                self?.stop()
            }
        } catch {
            logger.error("Could not load alert sound \(sound.id, privacy: .public): \(error.localizedDescription)")
        }
    }

    private var volume: Float { Float(settings.alertVolumePercent) / 100 }

    private func observePlaybackSettings() {
        let enabled = withObservationTracking {
            _ = settings.alertVolumePercent
            return settings.soundEnabled
        } onChange: { [weak self] in
            Task { @MainActor in self?.observePlaybackSettings() }
        }
        if enabled {
            player?.volume = volume
        } else {
            stop()
        }
    }
}
