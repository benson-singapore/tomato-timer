import AVFoundation
import XCTest
@testable import TomatoTimer

final class AlertSoundServiceTests: XCTestCase {
    @MainActor
    func testSettingsDefaultAndReload() throws {
        let suite = "TomatoTimerAlertTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = Settings(defaults: defaults)
        XCTAssertTrue(settings.soundEnabled)
        XCTAssertEqual(settings.focusAlertSoundID, AlertSound.defaultFocusID)
        XCTAssertEqual(settings.breakAlertSoundID, AlertSound.defaultBreakID)
        XCTAssertFalse(settings.continuousRinging)
        XCTAssertEqual(settings.alertRingLimit, .oneMinute)
        XCTAssertEqual(settings.alertVolumePercent, 75)

        settings.focusAlertSoundID = "system:Ping.aiff"
        settings.breakAlertSoundID = "bundled:birdsong"
        settings.continuousRinging = true
        settings.alertRingLimit = .fiveMinutes
        settings.alertVolumePercent = 140
        XCTAssertEqual(settings.alertVolumePercent, 100)
        settings.alertVolumePercent = 0
        settings.soundEnabled = false

        let reloaded = Settings(defaults: defaults)
        XCTAssertEqual(reloaded.focusAlertSoundID, "system:Ping.aiff")
        XCTAssertEqual(reloaded.breakAlertSoundID, "bundled:birdsong")
        XCTAssertTrue(reloaded.continuousRinging)
        XCTAssertEqual(reloaded.alertRingLimit, .fiveMinutes)
        XCTAssertEqual(reloaded.alertVolumePercent, 0)
        XCTAssertFalse(reloaded.soundEnabled)
        XCTAssertEqual(AlertRingLimit.allCases.map(\.rawValue), [30, 60, 180, 300])
    }

    @MainActor
    func testCatalogFindsPackagedAndInstalledAudio() throws {
        let sounds = AlertSound.catalog(bundle: Bundle(for: TomatoAppDelegate.self))
        let bundled = sounds.filter { $0.source == .bundled }
        XCTAssertEqual(bundled.count, 4)
        XCTAssertTrue(bundled.contains { $0.id == AlertSound.defaultFocusID })
        XCTAssertTrue(bundled.contains { $0.id == AlertSound.defaultBreakID })
        XCTAssertGreaterThanOrEqual(sounds.filter { $0.source == .system }.count, 4)
        XCTAssertEqual(Set(sounds.map(\.id)).count, sounds.count)
        for sound in sounds {
            XCTAssertGreaterThan(try AVAudioPlayer(contentsOf: sound.url).duration, 0, sound.id)
        }
    }

    @MainActor
    func testSelectedSoundsPlayOnceAndPreviewToggles() {
        let fixture = AlertFixture()
        let service = fixture.service
        fixture.settings.focusAlertSoundID = fixture.breakSound.id
        fixture.settings.breakAlertSoundID = fixture.focusSound.id

        service.ring(for: .focus)
        XCTAssertTrue(service.isRinging)
        XCTAssertEqual(fixture.playedURLs, [fixture.breakSound.url])
        XCTAssertEqual(fixture.player.numberOfLoops, 0)
        service.ring(for: .shortBreak)
        XCTAssertEqual(fixture.playedURLs, [fixture.breakSound.url, fixture.focusSound.url])
        service.ring(for: .longBreak)
        XCTAssertEqual(fixture.playedURLs.last, fixture.focusSound.url)

        service.play(sound: fixture.breakSound)
        XCTAssertFalse(service.isRinging)
        XCTAssertEqual(service.previewingSoundID, fixture.breakSound.id)
        XCTAssertEqual(fixture.player.numberOfLoops, 0)
        service.play(sound: fixture.breakSound)
        XCTAssertNil(service.previewingSoundID)
        XCTAssertFalse(fixture.player.isPlaying)
    }

    @MainActor
    func testContinuousPlaybackStopsAtConfiguredLimit() async {
        let clock = PlaybackClock()
        let fixture = AlertFixture(sleep: clock.sleep)
        fixture.settings.continuousRinging = true
        fixture.settings.alertRingLimit = .thirtySeconds
        fixture.service.ring(for: .focus)
        XCTAssertEqual(fixture.player.numberOfLoops, -1)
        await fulfillment(of: [clock.scheduled], timeout: 2)
        XCTAssertEqual(clock.limit, .seconds(30))

        let stopped = expectation(description: "Audio stops after the playback timeout")
        fixture.player.onStop = { stopped.fulfill() }
        clock.expire()
        await fulfillment(of: [stopped], timeout: 2)
        XCTAssertFalse(fixture.service.isRinging)
        XCTAssertFalse(fixture.player.isPlaying)
    }

    @MainActor
    func testDurationClearsPreviewStateAndVolumeChangesDuringPlayback() async {
        let clock = PlaybackClock()
        let fixture = AlertFixture(sleep: clock.sleep)
        fixture.service.play(sound: fixture.focusSound)
        XCTAssertEqual(fixture.player.volume, 0.75)
        await fulfillment(of: [clock.scheduled], timeout: 2)
        XCTAssertEqual(clock.limit, .seconds(1.25))

        let changed = expectation(description: "Volume changes on the already playing audio")
        fixture.player.onVolumeChange = { changed.fulfill() }
        fixture.settings.alertVolumePercent = 25
        await fulfillment(of: [changed], timeout: 2)
        XCTAssertEqual(fixture.player.volume, 0.25)
        XCTAssertTrue(fixture.player.isPlaying)

        let stopped = expectation(description: "Preview clears when it finishes")
        fixture.player.onStop = { stopped.fulfill() }
        clock.expire()
        await fulfillment(of: [stopped], timeout: 2)
        XCTAssertNil(fixture.service.previewingSoundID)
    }

    @MainActor
    func testMasterSwitchPreventsPlaybackAndStopsExistingRing() async {
        let fixture = AlertFixture()
        fixture.settings.soundEnabled = false
        fixture.service.ring(for: .focus)
        fixture.service.play(sound: fixture.breakSound)
        XCTAssertTrue(fixture.playedURLs.isEmpty)

        fixture.settings.soundEnabled = true
        fixture.service.ring(for: .focus)
        XCTAssertTrue(fixture.service.isRinging)
        let stopped = expectation(description: "Turning off sound stops the ring")
        fixture.player.onStop = { stopped.fulfill() }
        fixture.settings.soundEnabled = false
        await fulfillment(of: [stopped], timeout: 2)
        XCTAssertFalse(fixture.service.isRinging)
        XCTAssertFalse(fixture.player.isPlaying)
    }

    @MainActor
    func testKnownFocusStatusSuppressesAutomaticRingWithoutDisablingPreview() {
        let fixture = AlertFixture(suppressRing: true)
        fixture.service.ring(for: .focus)
        XCTAssertTrue(fixture.playedURLs.isEmpty)
        fixture.service.play(sound: fixture.focusSound)
        XCTAssertEqual(fixture.service.previewingSoundID, fixture.focusSound.id)
    }
}

@MainActor
private final class AlertFixture {
    private let suite = "TomatoTimerAlertTests.\(UUID())"
    private let defaults: UserDefaults
    let settings: Settings
    let player = PlayerSpy()
    let focusSound = AlertSound(id: AlertSound.defaultFocusID, displayName: "闹铃", source: .bundled,
                                url: URL(fileURLWithPath: "/alarm.wav"))
    let breakSound = AlertSound(id: AlertSound.defaultBreakID, displayName: "柔和提示", source: .bundled,
                                url: URL(fileURLWithPath: "/soft-chime.wav"))
    private let sleep: (Duration) async throws -> Void
    private let suppressRing: Bool
    private(set) var playedURLs: [URL] = []

    init(sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
         suppressRing: Bool = false) {
        let defaults = UserDefaults(suiteName: suite)!
        self.defaults = defaults
        settings = Settings(defaults: defaults)
        self.sleep = sleep
        self.suppressRing = suppressRing
    }

    deinit { defaults.removePersistentDomain(forName: suite) }

    lazy var service = AlertSoundService(
        settings: settings, sounds: [focusSound, breakSound],
        makePlayer: { [unowned self] url in
            playedURLs.append(url)
            return player
        }, sleep: sleep, shouldSuppressRing: { [unowned self] in suppressRing }
    )
}

@MainActor
private final class PlayerSpy: AlertAudioPlayer {
    let duration: TimeInterval = 1.25
    var volume: Float = 0 { didSet { onVolumeChange?() } }
    var numberOfLoops = 0
    var onStop: (() -> Void)?
    var onVolumeChange: (() -> Void)?
    private(set) var isPlaying = false

    func play() -> Bool {
        isPlaying = true
        return true
    }

    func stop() {
        isPlaying = false
        onStop?()
    }
}

@MainActor
private final class PlaybackClock {
    let scheduled = XCTestExpectation(description: "Playback deadline is scheduled")
    private(set) var limit: Duration?
    private var continuation: CheckedContinuation<Void, Never>?

    func sleep(_ duration: Duration) async {
        limit = duration
        await withCheckedContinuation {
            continuation = $0
            scheduled.fulfill()
        }
    }

    func expire() {
        continuation?.resume()
        continuation = nil
    }
}
