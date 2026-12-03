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
        if app.alertSounds.isRinging {
            Button("停止响铃") { app.alertSounds.stop() }
        }
        Button(timer.actionText) { app.performPrimaryAction() }
        Button("跳过本轮") { app.skipRound() }.disabled(timer.state == .idle)
        Button("重置本轮") { app.resetRound() }.disabled(timer.state == .idle)
        Divider()
        Button("专注统计…") { app.showStats() }
        Button("专注记录…") { app.showHistory() }
        Button("设置…") { app.showSettings() }
        Divider()
        @Bindable var settings = app.settings
        Toggle("显示桌面番茄", isOn: $settings.showDesktopTomato)
        Toggle("刘海计时提示", isOn: $settings.showNotchActivity)
        if let title = app.updateMenuTitle {
            Divider()
            Button(title) { app.openUpdateRelease() }
        }
    }
}

@MainActor
final class TomatoAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let settings: Settings
    let timer: TimerEngine
    let stats: StatsService
    let alertSounds: AlertSoundService
    let updateChecker: UpdateChecker
    private var panel: TomatoPanel?
    private var notch: NotchActivityController?
    private let navigation = ManagementNavigation()
    private var managementWindow: NSWindow?

    fileprivate var updateMenuTitle: String? {
        guard updateChecker.hasUpdate, let release = updateChecker.latestRelease else { return nil }
        return "有新版本 v\(release.version)…"
    }

    override init() {
        let settings = Settings()
        let stats = StatsService()
        let alertSounds = AlertSoundService(settings: settings)
        let notifications = NotificationService(onOpenCompletion: { [weak alertSounds] in alertSounds?.stop() })
        self.settings = settings
        self.stats = stats
        self.alertSounds = alertSounds
        self.updateChecker = UpdateChecker(settings: settings)
        self.timer = TimerEngine(settings: settings, notifications: notifications,
                                 alerts: alertSounds, recordFocus: stats.record)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        updateChecker.startAutomaticChecks()
        let notch = NotchActivityController(timer: timer, settings: settings, alertSounds: alertSounds) { [weak self] in
            self?.performPrimaryAction()
        }
        self.notch = notch
        let panel = TomatoPanel(timer: timer, settings: settings, alertSounds: alertSounds, notchActivity: notch,
            showStats: { [weak self] in self?.showStats() },
            showHistory: { [weak self] in self?.showHistory() },
            showSettings: { [weak self] in self?.showSettings() })
        self.panel = panel
        timer.onManualRun = { [weak notch] in notch?.restoreAfterManualStart() }
        timer.onPhaseFinished = { [weak self] phase in
            guard let self else { return }
            let next = self.timer.nextPhase
            self.panel?.showCompletion(of: phase, nextPhase: next)
            self.notch?.showCompletion(of: phase, nextPhase: next)
            if self.alertSounds.isRinging && !self.settings.autoAdvance {
                NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested,
                                     userInfo: [.announcement: "正在响铃", .priority: NSAccessibilityPriorityLevel.high.rawValue])
            }
        }
        panel.showOnDesktop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        panel?.showOnDesktop()
        showManagement(navigation.section)
        return true
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        notch?.updateVisibility()
    }

    func applicationDidUnhide(_ notification: Notification) {
        notch?.updateVisibility()
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ action: Selector, enabled: Bool = true, checked: Bool = false) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.isEnabled = enabled
            item.state = checked ? .on : .off
            menu.addItem(item)
        }
        add(timer.actionText, #selector(performPrimaryAction))
        add("跳过本轮", #selector(skipRound), enabled: timer.state != .idle)
        add("重置本轮", #selector(resetRound), enabled: timer.state != .idle)
        menu.addItem(.separator())
        add("专注统计…", #selector(showStats))
        add("专注记录…", #selector(showHistory))
        add("设置…", #selector(showSettings))
        menu.addItem(.separator())
        add("刘海计时提示", #selector(toggleNotchActivity), checked: settings.showNotchActivity)
        if let title = updateMenuTitle {
            menu.addItem(.separator())
            add(title, #selector(openUpdateRelease))
        }
        return menu
    }

    @objc func performPrimaryAction() {
        alertSounds.stop()
        notch?.clearCompletion()
        if let panel { panel.performPrimaryAction() } else { timer.performPrimaryAction() }
    }

    @objc func skipRound() {
        notch?.clearCompletion()
        timer.skip()
    }

    @objc func resetRound() {
        notch?.clearCompletion()
        timer.reset()
    }

    @objc private func toggleNotchActivity() { settings.showNotchActivity.toggle() }
    @objc fileprivate func openUpdateRelease() { updateChecker.openReleasePage() }
    @objc func showStats() { showManagement(.stats) }
    @objc func showHistory() { showManagement(.history) }
    @objc func showSettings() { showManagement(.settings) }

    func windowWillClose(_ notification: Notification) {
        if alertSounds.previewingSoundID != nil { alertSounds.stop() }
    }

    private func showManagement(_ section: ManagementSection) {
        Task { [updateChecker] in await updateChecker.checkIfStale() }
        navigation.section = section
        let window: NSWindow
        if let managementWindow {
            window = managementWindow
        } else {
            let size = ManagementWindow.initialSize
            window = NSWindow(
                contentRect: CGRect(origin: .zero, size: size),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false
            )
            window.title = "番茄时钟"
            window.delegate = self
            window.isReleasedWhenClosed = false
            let host = NSHostingController(rootView: ManagementWindow(
                navigation: navigation, settings: settings, timer: timer, stats: stats,
                alertSounds: alertSounds, updateChecker: updateChecker
            ))
            host.sizingOptions = []
            window.contentViewController = host
            window.contentMinSize = ManagementWindow.minimumSize
            window.setContentSize(size)
            if let screen = panel?.screen ?? NSScreen.main {
                let visible = screen.visibleFrame
                window.setFrameOrigin(CGPoint(
                    x: visible.midX - window.frame.width / 2,
                    y: visible.midY - window.frame.height / 2
                ))
            } else {
                window.center()
            }
            managementWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
