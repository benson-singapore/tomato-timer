import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
final class NotchActivityController {
    struct Completion {
        let phase: TimerPhase
        let nextPhase: TimerPhase
    }

    private(set) var completion: Completion?
    private(set) var isTemporarilyHidden = false
    fileprivate var layout: NotchLayout?
    private let timer: TimerEngine
    private let settings: Settings
    private let alertSounds: AlertSoundService
    private let primaryAction: () -> Void
    @ObservationIgnored private var window: NSPanel?
    @ObservationIgnored private var feedbackTask: Task<Void, Never>?

    init(timer: TimerEngine, settings: Settings, alertSounds: AlertSoundService, primaryAction: @escaping () -> Void) {
        self.timer = timer
        self.settings = settings
        self.alertSounds = alertSounds
        self.primaryAction = primaryAction
        observeVisibility()
    }

    var canTemporarilyHide: Bool { window?.isVisible == true }

    func hideTemporarily() {
        isTemporarilyHidden = true
        clearCompletion()
        updateVisibility()
    }

    func restoreAfterManualStart() {
        guard isTemporarilyHidden else { return }
        isTemporarilyHidden = false
        updateVisibility()
    }

    func showCompletion(of phase: TimerPhase, nextPhase: TimerPhase) {
        guard !isTemporarilyHidden else { return }
        completion = Completion(phase: phase, nextPhase: nextPhase)
        updateVisibility()
        feedbackTask?.cancel()
        feedbackTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(1_500)) }
            catch { return }
            self?.clearCompletion()
        }
    }

    func clearCompletion() {
        feedbackTask?.cancel()
        feedbackTask = nil
        completion = nil
    }

    func updateVisibility() {
        if timer.state == .idle || !settings.showNotchActivity { clearCompletion() }
        guard settings.showNotchActivity, !isTemporarilyHidden, timer.state != .idle, !NSApp.isHidden,
              let nextLayout = NSScreen.screens.lazy.compactMap({
                  NotchLayout($0, heightExtension: self.settings.notchHeightExtension)
              }).first else {
            window?.orderOut(nil)
            return
        }
        if layout != nextLayout { layout = nextLayout }

        let frame = nextLayout.frame
        let panel = window ?? makePanel(frame: frame)
        if panel.frame != frame { panel.setFrame(frame, display: panel.isVisible) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private func observeVisibility() {
        withObservationTracking {
            _ = settings.showNotchActivity
            _ = settings.notchHeightExtension
            _ = timer.state
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeVisibility() }
        }
        updateVisibility()
    }

    private func performAction() {
        if alertSounds.isRinging {
            alertSounds.stop()
            return
        }
        let dismissFeedback = completion != nil && timer.state != .finished
        clearCompletion()
        if !dismissFeedback { primaryAction() }
    }

    private func makePanel(frame: CGRect) -> NSPanel {
        let panel = NotchPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.title = "刘海计时提示"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let host = NotchHostingView(rootView: NotchFace(timer: timer, alertSounds: alertSounds, activity: self) { [weak self] in
            self?.performAction()
        })
        host.sizingOptions = []
        panel.contentView = host
        panel.setFrame(frame, display: false)
        window = panel
        return panel
    }
}

private struct NotchLayout: Equatable {
    let frame: CGRect
    let controlsHeight: CGFloat
    let cameraWidth: CGFloat
    let clockWidth: CGFloat
    let actionWidth: CGFloat

    init?(_ screen: NSScreen, heightExtension: Int) {
        guard screen.safeAreaInsets.top > 0,
              let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea,
              left.maxX < right.minX else { return nil }

        let top = screen.frame.maxY
        let inset = screen.safeAreaInsets.top
        let clockWidth: CGFloat = 72
        let actionWidth: CGFloat = 36
        guard inset >= 24, left.width >= clockWidth, right.width >= actionWidth else { return nil }

        // The curved camera housing can extend below AppKit's top safe-area inset.
        // Extend only the background so the controls stay aligned with the menu bar.
        let height = inset + CGFloat(heightExtension)
        controlsHeight = inset
        cameraWidth = right.minX - left.maxX
        self.clockWidth = clockWidth
        self.actionWidth = actionWidth
        frame = CGRect(x: left.maxX - clockWidth, y: top - height,
                       width: clockWidth + cameraWidth + actionWidth, height: height)
    }
}

private final class NotchPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class NotchHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct NotchFace: View {
    let timer: TimerEngine
    let alertSounds: AlertSoundService
    weak var activity: NotchActivityController?
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var phase: TimerPhase { activity?.completion?.phase ?? timer.phase }
    private var finished: Bool { activity?.completion != nil || timer.state == .finished }
    private var accent: Color { phase == .focus ? Color(red: 1, green: 0.53, blue: 0.43) : Color(red: 0.64, green: 0.82, blue: 0.64) }
    private var stage: String {
        finished ? (phase == .focus ? "专注完成" : "休息结束") : timer.statusText
    }
    private var time: String { finished ? "00:00" : timer.clockText }

    var body: some View {
        if let layout = activity?.layout {
            HStack(spacing: 0) {
                clockWing
                    .frame(width: layout.clockWidth, height: layout.controlsHeight)
                Color.clear
                    .frame(width: layout.cameraWidth)
                    .accessibilityHidden(true)
                actionWing
                    .frame(width: layout.actionWidth, height: layout.controlsHeight)
            }
            .frame(width: layout.frame.width, height: layout.frame.height, alignment: .top)
            .foregroundStyle(.white)
            .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 12, bottomTrailingRadius: 12))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: finished)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: phase)
            .ignoresSafeArea()
        }
    }

    private var clockWing: some View {
        HStack(spacing: 4) {
            Group {
                if alertSounds.isRinging {
                    Image(systemName: "bell.fill").foregroundStyle(accent)
                } else {
                    ZStack {
                        Image(phase == .focus ? "fruit-focus" : "fruit-rest").resizable()
                        Image("calyx").resizable()
                    }
                }
            }
            .frame(width: 16, height: 15)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(time)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                GeometryReader { proxy in
                    Capsule().fill(.white.opacity(0.18))
                        .overlay(alignment: .leading) {
                            Capsule().fill(accent)
                                .frame(width: proxy.size.width * (finished ? 1 : (1 - timer.progress)))
                        }
                }
                .frame(height: 2)
                .accessibilityHidden(true)
            }
            .accessibilityLabel("\(stage)，剩余时间 \(time)")
            .help(stage)
        }
        .padding(.horizontal, 6)
    }

    private var actionWing: some View {
        let label = alertSounds.isRinging ? "停止响铃" : actionLabel
        return Button(action: action) {
            Image(systemName: alertSounds.isRinging ? "stop.fill" : actionSymbol)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 24, height: 24)
                .background(.white.opacity(0.15), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }

    private var actionSymbol: String {
        if activity?.completion != nil && timer.state != .finished { return "xmark" }
        return timer.state == .running ? "pause.fill" : "play.fill"
    }

    private var actionLabel: String {
        guard let completion = activity?.completion else { return timer.actionText }
        if timer.state != .finished { return "关闭完成提示" }
        return completion.nextPhase == .focus ? "开始专注" : "开始休息"
    }
}
