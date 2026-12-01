import SwiftUI

@main
@MainActor
struct TomatoTimerApp: App {
    @State private var settings: Settings
    @State private var timer: TimerEngine
    @State private var stats: StatsService

    init() {
        let settings = Settings()
        let stats = StatsService()
        _stats = State(initialValue: stats)
        _settings = State(initialValue: settings)
        _timer = State(initialValue: TimerEngine(
            settings: settings,
            notifications: NotificationService(),
            recordFocus: stats.record
        ))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(settings)
                .environment(timer)
                .environment(\.focusStats, stats)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

private struct FocusStatsKey: EnvironmentKey {
    static let defaultValue: StatsService? = nil
}

extension EnvironmentValues {
    var focusStats: StatsService? {
        get { self[FocusStatsKey.self] }
        set { self[FocusStatsKey.self] = newValue }
    }
}
