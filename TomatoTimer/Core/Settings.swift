import Foundation
import Observation

enum DesktopTomatoSize: Int, CaseIterable {
    case small = 75
    case standard = 100
    case large = 125
    case extraLarge = 150

    var scale: CGFloat { CGFloat(rawValue) / 100 }
    var label: String { "\(rawValue)%" }
}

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
    var focusAlertSoundID: AlertSound.ID { didSet { defaults.set(focusAlertSoundID, forKey: Key.focusAlertSoundID) } }
    var breakAlertSoundID: AlertSound.ID { didSet { defaults.set(breakAlertSoundID, forKey: Key.breakAlertSoundID) } }
    var alertRepeat: AlertRepeat {
        get { storedAlertRepeat }
        set { storedAlertRepeat = AlertRepeat(rawValue: newValue.rawValue) ?? .defaultValue }
    }
    private var storedAlertRepeat: AlertRepeat {
        didSet { defaults.set(storedAlertRepeat.rawValue, forKey: Key.alertRepeat) }
    }
    var alertRingLimit: AlertRingLimit { didSet { defaults.set(alertRingLimit.rawValue, forKey: Key.alertRingLimit) } }
    var alertVolumePercent: Int {
        get { storedAlertVolumePercent }
        set { storedAlertVolumePercent = min(100, max(0, newValue)) }
    }
    private var storedAlertVolumePercent: Int {
        didSet { defaults.set(storedAlertVolumePercent, forKey: Key.alertVolumePercent) }
    }
    var autoAdvance: Bool { didSet { defaults.set(autoAdvance, forKey: Key.autoAdvance) } }
    var autoCheckUpdates: Bool { didSet { defaults.set(autoCheckUpdates, forKey: Key.autoCheckUpdates) } }
    var showNotchActivity: Bool { didSet { defaults.set(showNotchActivity, forKey: Key.showNotchActivity) } }
    var notchHeightExtension: Int { didSet { defaults.set(notchHeightExtension, forKey: Key.notchHeightExtension) } }
    var showDesktopTomato: Bool { didSet { defaults.set(showDesktopTomato, forKey: Key.showDesktopTomato) } }
    var desktopTomatoSize: DesktopTomatoSize {
        didSet { defaults.set(desktopTomatoSize.rawValue, forKey: Key.desktopTomatoSize) }
    }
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
        focusAlertSoundID = defaults.string(forKey: Key.focusAlertSoundID) ?? AlertSound.defaultFocusID
        breakAlertSoundID = defaults.string(forKey: Key.breakAlertSoundID) ?? AlertSound.defaultBreakID
        let repeatSetting = defaults.object(forKey: Key.alertRepeat)
        let legacySetting = defaults.object(forKey: Key.continuousRinging)
        if let repeatSetting {
            storedAlertRepeat = (repeatSetting as? Int).flatMap(AlertRepeat.init(rawValue:)) ?? .defaultValue
        } else {
            let migrated: AlertRepeat = (legacySetting as? Bool) == true ? .continuous : .defaultValue
            storedAlertRepeat = migrated
            if legacySetting != nil { defaults.set(migrated.rawValue, forKey: Key.alertRepeat) }
        }
        if legacySetting != nil { defaults.removeObject(forKey: Key.continuousRinging) }
        alertRingLimit = AlertRingLimit(rawValue: defaults.integer(forKey: Key.alertRingLimit)) ?? .oneMinute
        let storedVolume = defaults.object(forKey: Key.alertVolumePercent) as? Int ?? 75
        storedAlertVolumePercent = min(100, max(0, storedVolume))
        autoAdvance = defaults.bool(forKey: Key.autoAdvance)
        autoCheckUpdates = defaults.object(forKey: Key.autoCheckUpdates) as? Bool ?? true
        showNotchActivity = defaults.object(forKey: Key.showNotchActivity) as? Bool ?? true
        let storedExtension = defaults.object(forKey: Key.notchHeightExtension) as? Int ?? 6
        notchHeightExtension = min(max(storedExtension, Self.notchHeightExtensionRange.lowerBound),
                                   Self.notchHeightExtensionRange.upperBound)
        showDesktopTomato = defaults.object(forKey: Key.showDesktopTomato) as? Bool ?? true
        desktopTomatoSize = DesktopTomatoSize(rawValue: defaults.integer(forKey: Key.desktopTomatoSize)) ?? .standard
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
        static let focusAlertSoundID = "alert.focusSoundID"
        static let breakAlertSoundID = "alert.breakSoundID"
        static let continuousRinging = "alert.continuousRinging"
        static let alertRepeat = "alert.repeat"
        static let alertRingLimit = "alert.ringLimitSeconds"
        static let alertVolumePercent = "alert.volumePercent"
        static let autoAdvance = "timer.autoAdvance"
        static let autoCheckUpdates = "updates.autoCheck"
        static let showNotchActivity = "window.showNotchActivity"
        static let notchHeightExtension = "window.notchHeightExtension"
        static let showDesktopTomato = "window.showDesktopTomato"
        static let desktopTomatoSize = "window.desktopTomatoSize"
        static let alwaysOnTop = "window.alwaysOnTop"
        static let opacity = "window.opacity"
        static let windowPosition = "window.position"
    }
}
