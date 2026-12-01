import Foundation
import Observation

enum TimerState {
    case idle, running, paused, finished
}

@MainActor
@Observable
final class TimerEngine {
    private(set) var phase: TimerPhase = .focus
    private(set) var state: TimerState = .idle
    private(set) var completedFocusCount = 0
    private(set) var lastSaveError: Error?
    var tag: String?
    var onPhaseFinished: ((TimerPhase) -> Void)?

    var remaining: TimeInterval {
        state == .idle ? settings.duration(for: phase) : sampledRemaining
    }

    var progress: Double {
        state == .idle ? 0 : min(1, max(0, 1 - sampledRemaining / roundDuration))
    }

    var nextPhase: TimerPhase {
        if state == .finished { return phaseAfterFinish }
        return phase == .focus ? .shortBreak : .focus
    }

    private let settings: Settings
    private let notifications: (any PhaseNotifying)?
    private let recordFocus: (FocusSession) throws -> Void
    private let now: () -> Date
    private let automaticallyRefresh: Bool
    private var sampledRemaining: TimeInterval = 0
    private var roundDuration: TimeInterval = 0
    private var phaseAfterFinish: TimerPhase = .shortBreak
    @ObservationIgnored private var roundStart: Date?
    @ObservationIgnored private var roundTag: String?
    @ObservationIgnored private var deadline: Date?
    @ObservationIgnored private var focusesSinceLongBreak = 0
    @ObservationIgnored private var refreshTimer: Timer?

    init(
        settings: Settings,
        notifications: (any PhaseNotifying)? = nil,
        recordFocus: @escaping (FocusSession) throws -> Void,
        now: @escaping () -> Date = Date.init,
        automaticallyRefresh: Bool = true
    ) {
        self.settings = settings
        self.notifications = notifications
        self.recordFocus = recordFocus
        self.now = now
        self.automaticallyRefresh = automaticallyRefresh
    }

    deinit {
        refreshTimer?.invalidate()
    }

    /// Starts an idle phase, or starts the next phase after completion.
    func start() {
        guard state == .idle || state == .finished else { return }
        if state == .finished { phase = phaseAfterFinish }
        startRound(at: now())
    }

    private func startRound(at startedAt: Date, following previousDeadline: Date? = nil) {
        roundTag = phase == .focus ? tag : nil
        roundDuration = settings.duration(for: phase)
        let elapsed = max(0, previousDeadline.map { startedAt.timeIntervalSince($0) } ?? 0)
        // A long suspension cannot complete a phase that the user never saw start.
        let carriedTime = elapsed < roundDuration ? elapsed : 0
        roundStart = startedAt.addingTimeInterval(-carriedTime)
        sampledRemaining = roundDuration - carriedTime
        beginRunning(at: startedAt)
        notifications?.requestAuthorization()
    }

    func pause() {
        guard state == .running, refreshRunningPhase() else { return }
        stopRunning()
        state = .paused
    }

    func resume() {
        guard state == .paused else { return }
        beginRunning(at: now())
    }

    /// Moves to the next phase in idle state. A skipped focus does not count.
    func skip() {
        guard refreshRunningPhase() else { return }
        moveToIdle(nextPhase)
    }

    /// Resets the current phase to idle while keeping the completed focus count.
    func reset() {
        guard refreshRunningPhase() else { return }
        moveToIdle(phase)
    }

    /// Samples the wall clock. The run-loop timer calls this once per second.
    func refresh() {
        _ = refreshRunningPhase()
    }

    /// Returns false if this call completed the round, even if auto-advance started another.
    private func refreshRunningPhase() -> Bool {
        guard state == .running, let deadline else { return true }
        let remaining = min(roundDuration, max(0, deadline.timeIntervalSince(now())))
        if sampledRemaining != remaining { sampledRemaining = remaining }
        guard remaining == 0 else { return true }
        finish(at: deadline)
        return false
    }

    private func beginRunning(at date: Date) {
        deadline = date.addingTimeInterval(sampledRemaining)
        state = .running
        guard automaticallyRefresh else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refreshTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopRunning() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        deadline = nil
    }

    private func moveToIdle(_ phase: TimerPhase) {
        stopRunning()
        self.phase = phase
        state = .idle
    }

    private func finish(at end: Date) {
        stopRunning()
        let finishedPhase = phase
        if finishedPhase == .focus, let roundStart {
            completedFocusCount += 1
            focusesSinceLongBreak += 1
            if focusesSinceLongBreak >= max(1, settings.longBreakInterval) {
                focusesSinceLongBreak = 0
                phaseAfterFinish = .longBreak
            } else {
                phaseAfterFinish = .shortBreak
            }
            do {
                try recordFocus(FocusSession(start: roundStart, end: end, duration: roundDuration, tag: roundTag))
                lastSaveError = nil
            } catch {
                lastSaveError = error
            }
        } else {
            phaseAfterFinish = .focus
        }
        state = .finished
        notifications?.notifyCompletion(of: finishedPhase, soundEnabled: settings.soundEnabled)
        onPhaseFinished?(finishedPhase)
        if state == .finished && settings.autoAdvance {
            phase = phaseAfterFinish
            startRound(at: now(), following: end)
        }
    }
}
