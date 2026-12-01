import Foundation
import Observation

@MainActor
@Observable
final class Settings {
    static let notchHeightExtensionRange = 0...20

    @ObservationIgnored private let defaults: UserDefaults

    var focusMinutes: Int { didSet { defaults.set(focusMinutes, forKey: Key.focusMinutes) } }
    var shortBreakMinutes: Int { didSet { defaults.set(shortBreakMinutes, forKey: Key.shortBreakMinutes) } }
    var longBreakMinutes: Int { didSet { defaults.set(longBreakMinutes, forKey: Key.longBreakMinutes) } }
    var longBreakInterval: Int { didSet { defaults.set(longBreakInterval, forKey: Key.longBreakInterval) } }
    var soundEnabled: Bool { didSet { defaults.set(soundEnabled, forKey: Key.soundEnabled) } }
    var autoAdvance: Bool { didSet { defaults.set(autoAdvance, forKey: Key.autoAdvance) } }
    var showNotchActivity: Bool { didSet { defaults.set(showNotchActivity, forKey: Key.showNotchActivity) } }
    var notchHeightExtension: Int { didSet { defaults.set(notchHeightExtension, forKey: Key.notchHeightExtension) } }
    var alwaysOnTop: Bool { didSet { defaults.set(alwaysOnTop, forKey: Key.alwaysOnTop) } }
    var opacity: Double { didSet { defaults.set(opacity, forKey: Key.opacity) } }
    var windowPosition: CGPoint? {
        didSet {
            defaults.set(windowPosition.map { [$0.x, $0.y] }, forKey: Key.windowPosition)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        focusMinutes = defaults.object(forKey: Key.focusMinutes) as? Int ?? 25
        shortBreakMinutes = defaults.object(forKey: Key.shortBreakMinutes) as? Int ?? 5
        longBreakMinutes = defaults.object(forKey: Key.longBreakMinutes) as? Int ?? 15
        longBreakInterval = defaults.object(forKey: Key.longBreakInterval) as? Int ?? 4
        soundEnabled = defaults.object(forKey: Key.soundEnabled) as? Bool ?? true
        autoAdvance = defaults.bool(forKey: Key.autoAdvance)
        showNotchActivity = defaults.object(forKey: Key.showNotchActivity) as? Bool ?? true
        let storedExtension = defaults.object(forKey: Key.notchHeightExtension) as? Int ?? 6
        notchHeightExtension = min(max(storedExtension, Self.notchHeightExtensionRange.lowerBound),
                                   Self.notchHeightExtensionRange.upperBound)
        alwaysOnTop = defaults.bool(forKey: Key.alwaysOnTop)
        opacity = defaults.object(forKey: Key.opacity) as? Double ?? 1
        if let coordinates = defaults.array(forKey: Key.windowPosition) as? [Double],
           coordinates.count == 2 {
            windowPosition = CGPoint(x: coordinates[0], y: coordinates[1])
        }
    }

    func duration(for phase: TimerPhase) -> TimeInterval {
        let minutes: Int
        switch phase {
        case .focus: minutes = focusMinutes
        case .shortBreak: minutes = shortBreakMinutes
        case .longBreak: minutes = longBreakMinutes
        }
        return Double(max(1, minutes)) * 60
    }

    private enum Key {
        static let focusMinutes = "timer.focusMinutes"
        static let shortBreakMinutes = "timer.shortBreakMinutes"
        static let longBreakMinutes = "timer.longBreakMinutes"
        static let longBreakInterval = "timer.longBreakInterval"
        static let soundEnabled = "timer.soundEnabled"
        static let autoAdvance = "timer.autoAdvance"
        static let showNotchActivity = "window.showNotchActivity"
        static let notchHeightExtension = "window.notchHeightExtension"
        static let alwaysOnTop = "window.alwaysOnTop"
        static let opacity = "window.opacity"
        static let windowPosition = "window.position"
    }
}
