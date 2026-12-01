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
        XCTAssertEqual(settings.alertRepeat, .times(3))
        XCTAssertEqual(AlertRepeat.allCases.map(\.displayName), ["1 次", "2 次", "3 次", "4 次", "5 次", "持续"])
        XCTAssertEqual(settings.alertRingLimit, .oneMinute)
        XCTAssertEqual(settings.alertVolumePercent, 75)

        settings.focusAlertSoundID = "system:Ping.aiff"
        settings.breakAlertSoundID = "bundled:birdsong"
        settings.alertRepeat = .times(5)
        settings.alertRingLimit = .fiveMinutes
        settings.alertVolumePercent = 140
        XCTAssertEqual(settings.alertVolumePercent, 100)
        settings.alertVolumePercent = 0
        settings.soundEnabled = false

        let reloaded = Settings(defaults: defaults)
        XCTAssertEqual(reloaded.focusAlertSoundID, "system:Ping.aiff")
        XCTAssertEqual(reloaded.breakAlertSoundID, "bundled:birdsong")
        XCTAssertEqual(reloaded.alertRepeat, .times(5))
        XCTAssertEqual(reloaded.alertRingLimit, .fiveMinutes)
        XCTAssertEqual(reloaded.alertVolumePercent, 0)
        XCTAssertFalse(reloaded.soundEnabled)
        XCTAssertEqual(AlertRingLimit.allCases.map(\.rawValue), [30, 60, 180, 300])
    }

    @MainActor
    func testMigratesLegacyRepeatAndPreservesExistingSelection() throws {
        let cases: [(legacy: Bool, stored: AlertRepeat?, expected: AlertRepeat)] = [
            (true, nil, .continuous),
            (false, nil, .times(3)),
            (true, .times(5), .times(5)),
            (false, .continuous, .continuous)
        ]
        for (legacy, stored, expected) in cases {
            let suite = "TomatoTimerAlertMigrationTests.\(UUID())"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            defaults.set(legacy, forKey: "alert.continuousRinging")
            defaults.set(stored?.rawValue, forKey: "alert.repeat")

            XCTAssertEqual(Settings(defaults: defaults).alertRepeat, expected)
            XCTAssertNil(defaults.object(forKey: "alert.continuousRinging"))
            XCTAssertEqual(defaults.object(forKey: "alert.repeat") as? Int, expected.rawValue)
            XCTAssertEqual(Settings(defaults: defaults).alertRepeat, expected)
        }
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
    func testSelectedSoundsAndPreviewToggle() {
        let fixture = AlertFixture()
        let service = fixture.service
        fixture.settings.focusAlertSoundID = fixture.breakSound.id
        fixture.settings.breakAlertSoundID = fixture.focusSound.id

        service.ring(for: .focus)
        XCTAssertTrue(service.isRinging)
        XCTAssertEqual(fixture.playedURLs, [fixture.breakSound.url])
        XCTAssertEqual(fixture.player.numberOfLoops, 2)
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
    func testDefaultRingCompletesExactlyThreePlays() {
        let fixture = AlertFixture()
        fixture.service.ring(for: .focus)
        for pass in 1...3 {
            XCTAssertTrue(fixture.service.isRinging)
            fixture.player.finishPass()
            XCTAssertEqual(fixture.player.completedPasses, pass)
        }
        XCTAssertFalse(fixture.service.isRinging)
        XCTAssertFalse(fixture.player.isPlaying)
        fixture.player.finishPass()
        XCTAssertEqual(fixture.player.completedPasses, 3)
    }

    @MainActor
    func testEachRingSelectionCompletesExactlyItsNumberOfPlays() {
        for count in 1...5 {
            let fixture = AlertFixture()
            fixture.settings.alertRepeat = .times(count)
            fixture.service.ring(for: .focus)
            XCTAssertEqual(fixture.player.numberOfLoops, count - 1)
            for pass in 1...count {
                XCTAssertTrue(fixture.service.isRinging)
                fixture.player.finishPass()
                XCTAssertEqual(fixture.player.completedPasses, pass)
            }
            XCTAssertFalse(fixture.service.isRinging)
            fixture.player.finishPass()
            XCTAssertEqual(fixture.player.completedPasses, count)
        }
    }

    @MainActor
    func testStopCancelsRemainingPlaysAfterFirstOrSecondPass() {
        for passesBeforeStop in 1...2 {
            let fixture = AlertFixture()
            fixture.service.ring(for: .focus)
            for _ in 0..<passesBeforeStop { fixture.player.finishPass() }
            XCTAssertTrue(fixture.service.isRinging)

            fixture.service.stop()
            XCTAssertFalse(fixture.service.isRinging)
            XCTAssertFalse(fixture.player.isPlaying)
            fixture.player.finishPass()
            XCTAssertEqual(fixture.player.completedPasses, passesBeforeStop)
        }
    }

    @MainActor
    func testStartingNextRoundCancelsRemainingPlays() {
        let fixture = AlertFixture()
        var now = Date()
        let timer = TimerEngine(settings: fixture.settings, alerts: fixture.service, recordFocus: { _ in },
                                now: { now }, automaticallyRefresh: false)
        timer.start()
        now.addTimeInterval(fixture.settings.duration(for: .focus))
        timer.refresh()
        XCTAssertEqual(timer.state, .finished)
        fixture.player.finishPass()
        XCTAssertTrue(fixture.service.isRinging)

        timer.start()
        XCTAssertEqual(timer.state, .running)
        XCTAssertEqual(timer.phase, .shortBreak)
        XCTAssertFalse(fixture.service.isRinging)
        XCTAssertFalse(fixture.player.isPlaying)
        fixture.player.finishPass()
        XCTAssertEqual(fixture.player.completedPasses, 1)
    }

    @MainActor
    func testContinuousPlaybackStopsAtConfiguredLimit() async {
        let clock = PlaybackClock()
        let fixture = AlertFixture(sleep: clock.sleep)
        fixture.settings.alertRepeat = .continuous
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
    func testFinishingPreviewClearsStateAndVolumeChangesDuringPlayback() async {
        let fixture = AlertFixture()
        fixture.service.play(sound: fixture.focusSound)
        XCTAssertEqual(fixture.player.volume, 0.75)

        let changed = expectation(description: "Volume changes on the already playing audio")
        fixture.player.onVolumeChange = { changed.fulfill() }
        fixture.settings.alertVolumePercent = 25
        await fulfillment(of: [changed], timeout: 2)
        XCTAssertEqual(fixture.player.volume, 0.25)
        XCTAssertTrue(fixture.player.isPlaying)

        fixture.player.finishPass()
        XCTAssertEqual(fixture.player.completedPasses, 1)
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
    private(set) var playedURLs: [URL] = []

    init(sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        let defaults = UserDefaults(suiteName: suite)!
        self.defaults = defaults
        settings = Settings(defaults: defaults)
        self.sleep = sleep
    }

    deinit { defaults.removePersistentDomain(forName: suite) }

    lazy var service = AlertSoundService(
        settings: settings, sounds: [focusSound, breakSound],
        makePlayer: { [unowned self] url in
            playedURLs.append(url)
            return player
        }, sleep: sleep
    )
}

@MainActor
private final class PlayerSpy: AlertAudioPlayer {
    var volume: Float = 0 { didSet { onVolumeChange?() } }
    var numberOfLoops = 0
    var onFinish: (() -> Void)?
    var onStop: (() -> Void)?
    var onVolumeChange: (() -> Void)?
    private(set) var isPlaying = false
    private(set) var completedPasses = 0

    func play() -> Bool {
        completedPasses = 0
        isPlaying = true
        return true
    }

    func finishPass() {
        guard isPlaying else { return }
        completedPasses += 1
        if numberOfLoops >= 0 && completedPasses == numberOfLoops + 1 {
            isPlaying = false
            onFinish?()
        }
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
