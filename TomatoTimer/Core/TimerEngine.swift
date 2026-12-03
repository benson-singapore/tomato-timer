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
    private(set) var tag: String?
    var onManualRun: (() -> Void)?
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
    private let alerts: (any PhaseAlertPlaying)?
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
        alerts: (any PhaseAlertPlaying)? = nil,
        recordFocus: @escaping (FocusSession) throws -> Void,
        now: @escaping () -> Date = Date.init,
        automaticallyRefresh: Bool = true
    ) {
        self.settings = settings
        self.notifications = notifications
        self.alerts = alerts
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
        alerts?.stop()
        if state == .finished { phase = phaseAfterFinish }
        startRound(at: now())
        onManualRun?()
    }

    private func startRound(at startedAt: Date) {
        roundTag = phase == .focus ? tag : nil
        roundDuration = settings.duration(for: phase)
        roundStart = startedAt
        sampledRemaining = roundDuration
        beginRunning(at: startedAt)
        notifications?.requestAuthorization()
    }

    func pause() {
        let canPause = state == .running && refreshRunningPhase()
        alerts?.stop()
        guard canPause else { return }
        stopRunning()
        state = .paused
    }

    func resume() {
        guard state == .paused else { return }
        beginRunning(at: now())
        onManualRun?()
    }

    /// Moves to the next phase in idle state. A skipped focus does not count.
    func skip() {
        let canSkip = refreshRunningPhase()
        alerts?.stop()
        guard canSkip else { return }
        moveToIdle(nextPhase)
    }

    /// Resets the current phase to idle while keeping the completed focus count.
    func reset() {
        let canReset = refreshRunningPhase()
        alerts?.stop()
        guard canReset else { return }
        moveToIdle(phase)
    }

    func setTaskTag(_ text: String) {
        // Settle an expired round with the tag it had at its deadline.
        refresh()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        tag = trimmed.isEmpty ? nil : trimmed
        if phase == .focus && (state == .running || state == .paused) {
            roundTag = tag
        }
    }

    /// Samples the wall clock. The run-loop timer calls this once per second.
    func refresh() {
        _ = refreshRunningPhase()
    }

    /// Returns false if this call completed the round, even if auto-advance started another.
    private func refreshRunningPhase() -> Bool {
        guard state == .running else { return true }
        let sampledAt = now()
        var completedRound = false

        while state == .running, let deadline {
            let remaining = min(roundDuration, max(0, deadline.timeIntervalSince(sampledAt)))
            if sampledRemaining != remaining { sampledRemaining = remaining }
            guard remaining == 0 else { break }

            finish(at: deadline)
            completedRound = true
            guard state == .finished, settings.autoAdvance else { break }

            alerts?.stop()
            phase = phaseAfterFinish
            // An expired break can be settled. A wholly missed auto-started focus
            // begins on wake so the unobserved focus cannot be counted.
            let missedEntireFocus = phase == .focus
                && sampledAt.timeIntervalSince(deadline) >= settings.duration(for: phase)
            startRound(at: missedEntireFocus ? sampledAt : deadline)
        }
        return !completedRound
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
        notifications?.notifyCompletion(of: finishedPhase)
        alerts?.ring(for: finishedPhase)
        onPhaseFinished?(finishedPhase)
    }
}
