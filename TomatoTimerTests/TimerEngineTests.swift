import XCTest
@testable import TomatoTimer

final class TimerEngineTests: XCTestCase {
    @MainActor
    func testStartPauseResumeSkipAndReset() {
        let fixture = Fixture()
        let timer = fixture.timer
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.state, .idle)
        XCTAssertEqual(timer.remaining, 1_500)
        XCTAssertEqual(timer.progress, 0)

        timer.start()
        XCTAssertEqual(timer.state, .running)
        fixture.advance(20.25)
        timer.pause()
        XCTAssertEqual(timer.state, .paused)
        XCTAssertEqual(timer.remaining, 1_479.75, accuracy: 0.001)
        fixture.advance(300)
        timer.refresh()
        XCTAssertEqual(timer.remaining, 1_479.75, accuracy: 0.001)

        timer.resume()
        fixture.advance(30)
        timer.refresh()
        XCTAssertEqual(timer.state, .running)
        XCTAssertEqual(timer.remaining, 1_449.75, accuracy: 0.001)
        XCTAssertEqual(timer.progress, 50.25 / 1_500, accuracy: 0.001)

        timer.skip()
        XCTAssertEqual(timer.phase, .shortBreak)
        XCTAssertEqual(timer.state, .idle)
        XCTAssertEqual(timer.remaining, 300)
        timer.start()
        fixture.advance(30)
        timer.reset()
        XCTAssertEqual(timer.phase, .shortBreak)
        XCTAssertEqual(timer.state, .idle)
        XCTAssertEqual(timer.remaining, 300)
        XCTAssertEqual(timer.completedFocusCount, 0)
        XCTAssertTrue(fixture.sessions.isEmpty)
    }

    @MainActor
    func testFourthCompletedFocusStartsLongBreak() {
        let fixture = Fixture()
        let timer = fixture.timer
        for round in 1...4 {
            timer.start()
            fixture.advance(1_500)
            timer.refresh()
            XCTAssertEqual(timer.phase, .focus)
            XCTAssertEqual(timer.state, .finished)
            XCTAssertEqual(timer.completedFocusCount, round)
            XCTAssertEqual(timer.nextPhase, round == 4 ? .longBreak : .shortBreak)
            timer.start()
            XCTAssertEqual(timer.phase, round == 4 ? .longBreak : .shortBreak)
            XCTAssertEqual(timer.remaining, round == 4 ? 900 : 300)
            if round < 4 {
                fixture.advance(300)
                timer.refresh()
                XCTAssertEqual(timer.nextPhase, .focus)
                XCTAssertEqual(timer.completedFocusCount, round)
            }
        }
        XCTAssertEqual(fixture.sessions.count, 4)
    }

    @MainActor
    func testDurationEditsApplyToTheNextRound() {
        let fixture = Fixture()
        let timer = fixture.timer
        fixture.settings.focusMinutes = 2
        XCTAssertEqual(timer.remaining, 120)
        timer.start()
        fixture.advance(10)
        timer.pause()
        fixture.settings.focusMinutes = 3
        fixture.settings.shortBreakMinutes = 1
        XCTAssertEqual(timer.remaining, 110)
        timer.resume()
        fixture.advance(110)
        timer.refresh()
        XCTAssertEqual(timer.state, .finished)
        XCTAssertEqual(fixture.sessions.first?.duration, 120)

        timer.start()
        XCTAssertEqual(timer.remaining, 60)
        timer.skip()
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.remaining, 180)
    }

    @MainActor
    func testDeadlineAfterSparseRefreshesRecordsOnlyOnceAtTheOriginalDeadline() throws {
        let fixture = Fixture()
        fixture.settings.focusMinutes = 60
        let timer = fixture.timer
        let initialDate = fixture.date
        var completed: [TimerPhase] = []
        timer.setTaskTag("写作")
        timer.onPhaseFinished = { completed.append($0) }
        timer.start()

        fixture.advance(3_599.75)
        timer.refresh()
        XCTAssertEqual(timer.remaining, 0.25, accuracy: 0.001)
        fixture.advance(300)
        timer.refresh()
        timer.refresh()

        XCTAssertEqual(timer.state, .finished)
        XCTAssertEqual(timer.remaining, 0)
        XCTAssertEqual(timer.progress, 1)
        XCTAssertEqual(completed, [.focus])
        XCTAssertEqual(fixture.sessions.count, 1)
        let session = try XCTUnwrap(fixture.sessions.first)
        XCTAssertEqual(session.phase, .focus)
        XCTAssertEqual(session.tag, "写作")
        XCTAssertEqual(session.start, initialDate)
        XCTAssertEqual(session.end, initialDate.addingTimeInterval(3_600))
        XCTAssertEqual(session.duration, 3_600)
    }

    @MainActor
    func testTaskTagCanBeEditedDuringFocusWithoutRestartingTimer() {
        let fixture = Fixture()
        let timer = fixture.timer
        timer.start()
        fixture.advance(60)
        timer.setTaskTag("  阅读  ")
        XCTAssertEqual(timer.state, .running)
        XCTAssertEqual(timer.remaining, 1_440, accuracy: 0.001)

        fixture.advance(1_440)
        timer.setTaskTag("下一项")
        XCTAssertEqual(timer.state, .finished)
        XCTAssertEqual(fixture.sessions.map(\.tag), ["阅读"])
        XCTAssertEqual(timer.tag, "下一项")
    }

    @MainActor
    func testClearingTaskTagDuringPausedFocusClearsRecordedTag() {
        let fixture = Fixture()
        let timer = fixture.timer
        timer.setTaskTag("写作")
        timer.start()
        fixture.advance(60)
        timer.pause()
        timer.setTaskTag("  ")
        XCTAssertEqual(timer.state, .paused)
        XCTAssertNil(timer.tag)

        timer.resume()
        fixture.advance(1_440)
        timer.refresh()
        XCTAssertEqual(fixture.sessions.count, 1)
        XCTAssertNil(fixture.sessions.first?.tag)
    }

    @MainActor
    func testScheduledRefreshSamplesClockWhileRunning() async {
        let fixture = Fixture()
        let timer = fixture.makeTimer(automaticallyRefresh: true)
        let finished = expectation(description: "Run-loop timer checks the deadline")
        timer.onPhaseFinished = { _ in finished.fulfill() }
        timer.start()
        fixture.advance(1_500)
        await fulfillment(of: [finished], timeout: 5)
        XCTAssertEqual(timer.state, .finished)
    }

    @MainActor
    func testSettingsReloadAllValuesAndClearWindowPosition() {
        let fixture = Fixture()
        let settings = fixture.settings
        XCTAssertEqual(settings.notchHeightExtension, 6)
        settings.focusMinutes = 40
        settings.shortBreakMinutes = 7
        settings.longBreakMinutes = 20
        settings.longBreakInterval = 3
        settings.soundEnabled = false
        settings.autoAdvance = true
        settings.notchHeightExtension = 12
        settings.alwaysOnTop = true
        settings.opacity = 0.7
        settings.windowPosition = CGPoint(x: -40.5, y: 23.25)

        let reloaded = fixture.reloadSettings()
        XCTAssertEqual(reloaded.focusMinutes, 40)
        XCTAssertEqual(reloaded.shortBreakMinutes, 7)
        XCTAssertEqual(reloaded.longBreakMinutes, 20)
        XCTAssertEqual(reloaded.longBreakInterval, 3)
        XCTAssertFalse(reloaded.soundEnabled)
        XCTAssertTrue(reloaded.autoAdvance)
        XCTAssertEqual(reloaded.notchHeightExtension, 12)
        XCTAssertTrue(reloaded.alwaysOnTop)
        XCTAssertEqual(reloaded.opacity, 0.7)
        XCTAssertEqual(reloaded.windowPosition, CGPoint(x: -40.5, y: 23.25))
        reloaded.windowPosition = nil
        XCTAssertNil(fixture.reloadSettings().windowPosition)
    }

    @MainActor
    func testDesktopTomatoVisibilityAndSizeArePersisted() {
        let fixture = Fixture()
        let settings = fixture.settings
        XCTAssertTrue(settings.showDesktopTomato)
        XCTAssertEqual(settings.desktopTomatoSize, .standard)

        settings.showDesktopTomato = false
        settings.desktopTomatoSize = .extraLarge
        let reloaded = fixture.reloadSettings()
        XCTAssertFalse(reloaded.showDesktopTomato)
        XCTAssertEqual(reloaded.desktopTomatoSize, .extraLarge)
    }

    @MainActor
    func testNotchStaysHiddenThroughAutoAdvanceUntilManualStartOrResume() {
        let fixture = Fixture()
        let timer = fixture.timer
        let settings = fixture.settings
        settings.autoAdvance = true
        settings.showNotchActivity = false
        let notch = NotchActivityController(
            timer: timer, settings: settings, alertSounds: AlertSoundService(settings: settings),
            primaryAction: {}
        )
        timer.onManualRun = { [weak notch] in notch?.restoreAfterManualStart() }

        timer.start()
        notch.hideTemporarily()
        fixture.advance(1_500)
        timer.refresh()
        XCTAssertEqual(timer.phase, .shortBreak)
        XCTAssertEqual(timer.state, .running)
        XCTAssertTrue(notch.isTemporarilyHidden)

        timer.pause()
        XCTAssertTrue(notch.isTemporarilyHidden)
        timer.resume()
        XCTAssertFalse(notch.isTemporarilyHidden)

        notch.hideTemporarily()
        timer.reset()
        XCTAssertTrue(notch.isTemporarilyHidden)
        timer.start()
        XCTAssertFalse(notch.isTemporarilyHidden)
        XCTAssertFalse(settings.showNotchActivity)
    }

    @MainActor
    func testAutoAdvanceReportsCompletedPhaseAndNotifiesWithSoundDisabled() {
        let notifications = NotificationSpy()
        let fixture = Fixture(notifications: notifications)
        let timer = fixture.timer
        fixture.settings.autoAdvance = true
        fixture.settings.soundEnabled = false
        timer.onPhaseFinished = { [weak timer] phase in
            XCTAssertEqual(phase, .focus)
            XCTAssertEqual(timer?.state, .finished)
            XCTAssertEqual(timer?.nextPhase, .shortBreak)
        }
        timer.start()
        XCTAssertEqual(notifications.authorizationRequests, 1)
        fixture.advance(1_799)
        timer.pause()
        XCTAssertEqual(timer.phase, .shortBreak)
        XCTAssertEqual(timer.state, .running)
        XCTAssertEqual(timer.remaining, 1)
        XCTAssertEqual(notifications.completions, [.focus])
    }

    @MainActor
    func testTimerActionsStopRinging() {
        let actions: [(String, (TimerEngine) -> Void)] = [
            ("开始下一轮", { $0.start() }),
            ("跳过", { $0.skip() }),
            ("重置", { $0.reset() }),
            ("暂停", { $0.pause() })
        ]
        for (name, action) in actions {
            let alerts = AlertSpy()
            let fixture = Fixture(alerts: alerts)
            let timer = fixture.timer
            timer.start()
            fixture.advance(1_500)
            timer.refresh()
            XCTAssertEqual(alerts.ringingPhase, .focus, name)
            action(timer)
            XCTAssertNil(alerts.ringingPhase, name)
        }
    }

    @MainActor
    func testAutoAdvanceStopsPreviousRoundAlert() {
        let alerts = AlertSpy()
        let fixture = Fixture(alerts: alerts)
        fixture.settings.autoAdvance = true
        fixture.timer.start()
        fixture.advance(1_500)
        fixture.timer.refresh()
        XCTAssertEqual(alerts.completions, [.focus])
        XCTAssertNil(alerts.ringingPhase)
        XCTAssertEqual(fixture.timer.phase, .shortBreak)
        XCTAssertEqual(fixture.timer.state, .running)
    }

    @MainActor
    func testTimerActionStopsAlertWhenItsRefreshDiscoversDeadline() {
        let alerts = AlertSpy()
        let fixture = Fixture(alerts: alerts)
        fixture.timer.start()
        fixture.advance(1_500)
        fixture.timer.pause()
        XCTAssertEqual(alerts.completions, [.focus])
        XCTAssertNil(alerts.ringingPhase)
    }

    @MainActor
    func testAutoAdvanceSettlesExpiredBreakAndPreservesFocusAccounting() throws {
        for (elapsed, expectedRemaining) in [(1_800.0, 1_500.0), (1_860.0, 1_440.0), (3_600.0, 1_500.0)] {
            let fixture = Fixture()
            fixture.settings.autoAdvance = true
            let timer = fixture.timer
            let startedAt = fixture.date
            var completed: [TimerPhase] = []
            timer.onPhaseFinished = { completed.append($0) }

            timer.start()
            fixture.advance(elapsed)
            timer.refresh()
            timer.refresh()

            let context = "首次刷新距开始 \(elapsed) 秒"
            XCTAssertEqual(timer.phase, .focus, context)
            XCTAssertEqual(timer.state, .running, context)
            XCTAssertEqual(timer.remaining, expectedRemaining, accuracy: 0.001, context)
            XCTAssertEqual(completed, [.focus, .shortBreak], context)
            XCTAssertEqual(timer.completedFocusCount, 1, context)
            XCTAssertEqual(fixture.sessions.count, 1, context)
            let session = try XCTUnwrap(fixture.sessions.first)
            XCTAssertEqual(session.start, startedAt, context)
            XCTAssertEqual(session.end, startedAt.addingTimeInterval(1_500), context)
            XCTAssertEqual(session.duration, 1_500, context)
        }
    }
}

@MainActor
private final class Fixture {
    private let suite = "TomatoTimerTests.\(UUID())"
    private let defaults: UserDefaults
    let settings: Settings
    var date = Date(timeIntervalSince1970: 1_800_000_000)
    var sessions: [FocusSession] = []
    private let notifications: NotificationSpy?
    private let alerts: AlertSpy?

    init(notifications: NotificationSpy? = nil, alerts: AlertSpy? = nil) {
        let defaults = UserDefaults(suiteName: suite)!
        self.defaults = defaults
        settings = Settings(defaults: defaults)
        self.notifications = notifications
        self.alerts = alerts
    }

    deinit {
        defaults.removePersistentDomain(forName: suite)
    }

    lazy var timer = makeTimer()

    func makeTimer(automaticallyRefresh: Bool = false) -> TimerEngine {
        TimerEngine(
            settings: settings,
            notifications: notifications,
            alerts: alerts,
            recordFocus: { [weak self] in self?.sessions.append($0) },
            now: { [unowned self] in date },
            automaticallyRefresh: automaticallyRefresh
        )
    }

    func reloadSettings() -> Settings {
        Settings(defaults: defaults)
    }

    func advance(_ seconds: TimeInterval) {
        date = date.addingTimeInterval(seconds)
    }
}

@MainActor
private final class NotificationSpy: PhaseNotifying {
    private(set) var authorizationRequests = 0
    private(set) var completions: [TimerPhase] = []

    func requestAuthorization() { authorizationRequests += 1 }

    func notifyCompletion(of phase: TimerPhase) {
        completions.append(phase)
    }
}

@MainActor
private final class AlertSpy: PhaseAlertPlaying {
    private(set) var ringingPhase: TimerPhase?
    private(set) var completions: [TimerPhase] = []

    func ring(for phase: TimerPhase) {
        ringingPhase = phase
        completions.append(phase)
    }

    func stop() { ringingPhase = nil }
}
