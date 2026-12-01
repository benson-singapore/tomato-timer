import AppKit
import SwiftUI

@main
@MainActor
struct TomatoTimerApp: App {
    @NSApplicationDelegateAdaptor(TomatoAppDelegate.self) private var app

    var body: some Scene {
        MenuBarExtra {
            TimerStatusMenu(app: app)
        } label: {
            let timer = app.timer
            Label {
                Text(timer.clockText).monospacedDigit()
            } icon: {
                Image("menu-template").renderingMode(.template)
            }
            .labelStyle(.titleAndIcon)
            .accessibilityLabel("番茄时钟，\(timer.clockText)")
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct TimerStatusMenu: View {
    let app: TomatoAppDelegate

    var body: some View {
        let timer = app.timer
        Text("\(timer.statusText)　\(timer.clockText)")
        Divider()
        Button(timer.actionText) { app.performPrimaryAction() }
        Button("跳过本轮") { timer.skip() }.disabled(timer.state == .idle)
        Button("重置本轮") { timer.reset() }.disabled(timer.state == .idle)
        Divider()
        Button("专注统计…") { app.showStats() }
        Button("设置…") { app.showSettings() }
    }
}

@MainActor
final class TomatoAppDelegate: NSObject, NSApplicationDelegate {
    let settings: Settings
    let timer: TimerEngine
    let stats: StatsService
    private var panel: TomatoPanel?
    private var statsWindow: NSWindow?
    private var settingsWindow: NSWindow?

    override init() {
        let settings = Settings()
        let stats = StatsService()
        self.settings = settings
        self.stats = stats
        self.timer = TimerEngine(settings: settings, notifications: NotificationService(), recordFocus: stats.record)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let panel = TomatoPanel(timer: timer, settings: settings,
            showStats: { [weak self] in self?.showStats() },
            showSettings: { [weak self] in self?.showSettings() })
        self.panel = panel
        panel.orderFrontRegardless()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        panel?.orderFrontRegardless()
        return true
    }

    func performPrimaryAction() {
        if let panel { panel.performPrimaryAction() } else { timer.performPrimaryAction() }
    }

    func showStats() {
        if let statsWindow { bringForward(statsWindow); return }
        let view = StatsWindow(stats: stats, timer: timer)
        let window = makeWindow(title: "专注统计", size: CGSize(width: 600, height: 380), resizable: true, view: view)
        statsWindow = window
        bringForward(window)
    }

    func showSettings() {
        if let settingsWindow { bringForward(settingsWindow); return }
        let view = SettingsWindow(settings: settings)
        let window = makeWindow(title: "设置", size: CGSize(width: 448, height: 450), resizable: false, view: view)
        settingsWindow = window
        bringForward(window)
    }

    private func makeWindow<Content: View>(
        title: String, size: CGSize, resizable: Bool, view: Content
    ) -> NSWindow {
        var mask: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        if resizable { mask.insert(.resizable) }
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: mask, backing: .buffered, defer: false)
        window.title = title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.setContentSize(size)
        if resizable { window.contentMinSize = CGSize(width: 520, height: 380) }
        window.center()
        return window
    }

    private func bringForward(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
