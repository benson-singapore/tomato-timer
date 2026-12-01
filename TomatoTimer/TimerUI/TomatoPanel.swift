import AppKit
import SwiftUI

@MainActor
final class TomatoPanel: NSPanel {
    private struct Press {
        let pointer: CGPoint
        let origin: CGPoint
        let local: CGPoint
    }

    private let settings: Settings
    private let timer: TimerEngine
    private let alertSounds: AlertSoundService
    private let presentation = TomatoPresentation()
    private let showStats: () -> Void
    private let showHistory: () -> Void
    private let showSettings: () -> Void
    private let durationPopover = NSPopover()
    private var press: Press?
    private var desktopObservation: NSKeyValueObservation?

    override var canBecomeKey: Bool { true }

    init(
        timer: TimerEngine, settings: Settings, alertSounds: AlertSoundService,
        showStats: @escaping () -> Void, showHistory: @escaping () -> Void, showSettings: @escaping () -> Void
    ) {
        self.timer = timer
        self.settings = settings
        self.alertSounds = alertSounds
        self.showStats = showStats
        self.showHistory = showHistory
        self.showSettings = showSettings
        super.init(
            contentRect: CGRect(origin: .zero, size: TomatoFace.panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )

        title = "番茄时钟"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true
        collectionBehavior = [.managed, .fullScreenNone]
        level = settings.alwaysOnTop ? .floating : .normal
        durationPopover.behavior = .transient

        let face = TomatoFace(
            timer: timer, settings: settings, presentation: presentation, alertSounds: alertSounds,
            edit: { [weak self] in self?.editDuration() },
            act: { [weak self] in self?.performFaceAction() }
        )
        let host = NSHostingView(rootView: face.onChange(of: settings.alwaysOnTop) { [weak self] _, pinned in
            self?.level = pinned ? .floating : .normal
        })
        host.addTrackingArea(NSTrackingArea(rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .inVisibleRect, .activeAlways],
            owner: self))
        contentView = host

        if let screen = NSScreen.main?.visibleFrame {
            let preferred = settings.windowPosition ?? CGPoint(x: screen.maxX - frame.width - 24, y: screen.maxY - frame.height - 24)
            setFrameOrigin(safeOrigin(preferred))
        }
    }

    func showOnDesktop() {
        // The first order sets the panel's Space. Delay it if another app is full screen.
        guard !NSApp.currentSystemPresentationOptions.contains(.fullScreen) else {
            if desktopObservation == nil {
                desktopObservation = NSApp.observe(\.currentSystemPresentationOptions, options: [.new]) { [weak self] _, _ in
                    Task { @MainActor [weak self] in self?.showOnDesktop() }
                }
            }
            return
        }
        desktopObservation = nil
        orderFrontRegardless()
    }

    func showCompletion(of phase: TimerPhase, nextPhase: TimerPhase) {
        presentation.showCompletion(phase: phase, nextPhase: nextPhase)
    }

    override func mouseEntered(with event: NSEvent) { updateHover(event) }
    override func mouseMoved(with event: NSEvent) { updateHover(event) }
    override func mouseExited(with event: NSEvent) { presentation.hovering = false }

    private func updateHover(_ event: NSEvent) {
        presentation.hovering = isOnTomato(localPoint(event))
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            let point = localPoint(event)
            guard isOnTomato(point) else { break }
            presentation.hovering = true
            if !isKeyWindow { makeKey() }
            press = Press(pointer: convertPoint(toScreen: event.locationInWindow), origin: frame.origin, local: point)
            return
        case .leftMouseDragged:
            guard let press else { break }
            let pointer = convertPoint(toScreen: event.locationInWindow)
            let dx = pointer.x - press.pointer.x
            let dy = pointer.y - press.pointer.y
            if presentation.dragging || hypot(dx, dy) >= 4 {
                presentation.dragging = true
                if durationPopover.isShown { durationPopover.performClose(nil) }
                setFrameOrigin(CGPoint(x: press.origin.x + dx, y: press.origin.y + dy))
            }
            return
        case .leftMouseUp:
            guard let press else { break }
            self.press = nil
            let released = localPoint(event)
            if presentation.dragging {
                presentation.dragging = false
                setFrameOrigin(safeOrigin(frame.origin))
                settings.windowPosition = frame.origin
            } else if alertSounds.isRinging, isOnTomato(released) {
                alertSounds.stop()
            } else if TomatoFace.actionHitBox.contains(press.local),
                      TomatoFace.actionHitBox.contains(released),
                      presentation.hovering || timer.state == .finished || presentation.completion != nil {
                performPrimaryAction()
            } else if TomatoFace.digitsHitBox.contains(press.local),
                      TomatoFace.digitsHitBox.contains(released), timer.state == .idle {
                editDuration()
            }
            updateHover(event)
            return
        case .rightMouseDown:
            guard isOnTomato(localPoint(event)), let contentView else { break }
            NSMenu.popUpContextMenu(contextMenu(), with: event, for: contentView)
            return
        default: break
        }
        super.sendEvent(event)
    }

    private func localPoint(_ event: NSEvent) -> CGPoint {
        CGPoint(x: event.locationInWindow.x, y: frame.height - event.locationInWindow.y)
    }

    private func isOnTomato(_ point: CGPoint) -> Bool {
        let artworkPoint = CGPoint(x: point.x - 11, y: point.y - 10)
        return Self.silhouettes.contains { $0.contains(artworkPoint) }
    }

    private static let silhouettes: [CGPath] = {
        var paths: [CGPath] = []
        var path = CGMutablePath()
        func finishOutline() {
            path.closeSubpath()
            paths.append(path)
            path = CGMutablePath()
        }
        // Hit testing uses the design SVG outlines in their shared 154 × 140 coordinate space.
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        path.move(to: point(76, 29))
        path.addCurve(to: point(27, 30), control1: point(56, 19), control2: point(42, 21))
        path.addCurve(to: point(2, 77), control1: point(9, 41), control2: point(2, 59))
        path.addCurve(to: point(49, 129), control1: point(2, 106), control2: point(22, 125))
        path.addCurve(to: point(77, 130), control1: point(63, 132), control2: point(71, 129))
        path.addCurve(to: point(137, 113), control1: point(97, 134), control2: point(124, 128))
        path.addCurve(to: point(148, 51), control1: point(153, 95), control2: point(156, 71))
        path.addCurve(to: point(96, 23), control1: point(140, 30), control2: point(117, 18))
        path.addCurve(to: point(76, 29), control1: point(88, 24), control2: point(82, 28))
        finishOutline()
        path.move(to: point(77, 28))
        path.addQuadCurve(to: point(44, 16), control: point(62, 9))
        path.addQuadCurve(to: point(77, 30), control: point(53, 31))
        finishOutline()
        path.move(to: point(76, 29))
        path.addQuadCurve(to: point(100, 5), control: point(81, 6))
        path.addQuadCurve(to: point(79, 30), control: point(99, 20))
        finishOutline()
        path.move(to: point(76, 29))
        path.addQuadCurve(to: point(114, 29), control: point(97, 19))
        path.addQuadCurve(to: point(76, 31), control: point(99, 39))
        finishOutline()
        return paths
    }()

    private func safeOrigin(_ proposed: CGPoint) -> CGPoint {
        let panel = CGRect(origin: proposed, size: frame.size)
        let candidates = NSScreen.screens.map(\.visibleFrame)
        guard let best = candidates.max(by: {
            intersectionArea($0, panel) < intersectionArea($1, panel)
        }), let fallback = NSScreen.main?.visibleFrame else { return proposed }
        let screen = best.intersects(panel) ? best : fallback
        return CGPoint(x: min(max(proposed.x, screen.minX), screen.maxX - panel.width),
                       y: min(max(proposed.y, screen.minY), screen.maxY - panel.height))
    }

    private func intersectionArea(_ region: CGRect, _ panel: CGRect) -> CGFloat {
        let overlap = region.intersection(panel)
        return overlap.isNull ? 0 : overlap.width * overlap.height
    }

    func performPrimaryAction() {
        alertSounds.stop()
        if presentation.completion != nil {
            presentation.clearCompletion()
            if timer.state != .finished { return }
        }
        timer.performPrimaryAction()
    }

    private func performFaceAction() {
        if alertSounds.isRinging { alertSounds.stop() }
        else { performPrimaryAction() }
    }

    private func editDuration() {
        guard timer.state == .idle, let contentView else { return }
        if durationPopover.isShown { durationPopover.performClose(nil); return }
        let phase = timer.phase
        durationPopover.contentViewController = NSHostingController(rootView: TimerEditor(
            initialMinutes: Int(settings.duration(for: phase) / 60),
            initialTag: timer.tag ?? "",
            showsTag: phase == .focus,
            save: { [weak self] minutes, tag in
                guard let self, timer.state == .idle, timer.phase == phase else { return }
                switch phase {
                case .focus: settings.focusMinutes = minutes
                case .shortBreak: settings.shortBreakMinutes = minutes
                case .longBreak: settings.longBreakMinutes = minutes
                }
                if phase == .focus { timer.tag = tag }
                durationPopover.performClose(nil)
            },
            cancel: { [weak self] in self?.durationPopover.performClose(nil) }
        ))
        durationPopover.show(relativeTo: CGRect(x: 46, y: 50, width: 84, height: 64),
                             of: contentView, preferredEdge: .maxY)
        durationPopover.contentViewController?.view.window?.makeKey()
    }

    private func contextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(item("始终置顶", #selector(togglePinned), state: settings.alwaysOnTop))
        let opacity = NSMenuItem(title: "不透明度", action: nil, keyEquivalent: "")
        let levels = NSMenu()
        levels.autoenablesItems = false
        for level in TomatoOpacity.levels {
            let option = item("\(level)%", #selector(setOpacity(_:)), state: level == TomatoOpacity.percentage(for: settings.opacity))
            option.tag = level
            levels.addItem(option)
        }
        opacity.submenu = levels
        menu.addItem(opacity)
        menu.addItem(.separator())
        if alertSounds.isRinging { menu.addItem(item("停止响铃", #selector(stopRinging))) }
        if timer.state == .finished { menu.addItem(item(timer.actionText, #selector(advance))) }
        menu.addItem(item("跳过本轮", #selector(skip), enabled: timer.state != .idle))
        menu.addItem(item("重置本轮", #selector(reset), enabled: timer.state != .idle))
        menu.addItem(.separator())
        menu.addItem(item("专注统计…", #selector(openStats)))
        menu.addItem(item("专注记录…", #selector(openHistory)))
        menu.addItem(item("设置…", #selector(openSettings)))
        menu.addItem(.separator())
        menu.addItem(item("退出番茄时钟", #selector(quit)))
        return menu
    }

    private func item(_ title: String, _ action: Selector, state: Bool = false, enabled: Bool = true) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = state ? .on : .off
        item.isEnabled = enabled
        return item
    }

    @objc private func togglePinned() { settings.alwaysOnTop.toggle() }
    @objc private func stopRinging() { alertSounds.stop() }
    @objc private func advance() { performPrimaryAction() }
    @objc private func setOpacity(_ item: NSMenuItem) { settings.opacity = Double(item.tag) / 100 }
    @objc private func skip() { presentation.clearCompletion(); timer.skip() }
    @objc private func reset() { presentation.clearCompletion(); timer.reset() }
    @objc private func openStats() { showStats() }
    @objc private func openHistory() { showHistory() }
    @objc private func openSettings() { showSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}
