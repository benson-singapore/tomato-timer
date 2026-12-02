import AppKit
import SwiftUI

extension TimerPhase {
    var label: String {
        switch self {
        case .focus: "专注中"
        case .shortBreak: "短休息"
        case .longBreak: "长休息"
        }
    }
}

extension TimerEngine {
    var clockText: String {
        let seconds = Int(min(ceil(remaining), Double(Int32.max)))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    var statusText: String {
        switch state {
        case .idle: phase == .focus ? "准备专注" : "准备" + phase.label
        case .running: phase.label
        case .paused: "已暂停"
        case .finished: phase == .focus ? "专注完成" : "休息结束"
        }
    }

    var actionText: String {
        switch state {
        case .idle: "开始"
        case .running: phase == .focus ? "暂停专注" : "暂停休息"
        case .paused: "继续"
        case .finished: nextPhase == .focus ? "开始专注" : "开始休息"
        }
    }

    func performPrimaryAction() {
        switch state {
        case .idle, .finished: start()
        case .running: pause()
        case .paused: resume()
        }
    }
}

enum TomatoOpacity {
    static let levels = [70, 80, 90, 100]

    static func percentage(for opacity: Double) -> Int {
        levels.min(by: { abs(Double($0) / 100 - opacity) < abs(Double($1) / 100 - opacity) }) ?? 100
    }
}

@MainActor
@Observable
final class TomatoPresentation {
    struct Completion {
        let phase: TimerPhase
        let nextPhase: TimerPhase
    }

    var size: DesktopTomatoSize
    var hovering = false
    var dragging = false
    private(set) var completion: Completion?
    private(set) var completionVersion = 0
    @ObservationIgnored private var feedbackTask: Task<Void, Never>?

    init(size: DesktopTomatoSize) { self.size = size }

    func showCompletion(phase: TimerPhase, nextPhase: TimerPhase) {
        completion = Completion(phase: phase, nextPhase: nextPhase)
        completionVersion += 1
        feedbackTask?.cancel()
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        feedbackTask = Task { [weak self] in
            if !reduceMotion {
                do { try await Task.sleep(for: .milliseconds(480)) }
                catch { return }
            }
            self?.completion = nil
        }
    }

    func clearCompletion() {
        feedbackTask?.cancel()
        completion = nil
    }
}
