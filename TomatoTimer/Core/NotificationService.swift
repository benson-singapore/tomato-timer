import OSLog
import UserNotifications

@MainActor
protocol PhaseNotifying {
    func requestAuthorization()
    func notifyCompletion(of phase: TimerPhase, soundEnabled: Bool)
}

@MainActor
final class NotificationService: NSObject, PhaseNotifying, UNUserNotificationCenterDelegate {
    private let center: UNUserNotificationCenter
    private let logger = Logger(subsystem: "com.benson.TomatoTimer", category: "Notifications")
    private var authorization: Task<Void, Never>?

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
        super.init()
        center.delegate = self
    }

    func requestAuthorization() {
        guard authorization == nil else { return }
        authorization = Task { [center, logger] in
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .notDetermined else { return }
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                logger.error("Notification authorization failed: \(error.localizedDescription)")
            }
        }
    }

    func notifyCompletion(of phase: TimerPhase, soundEnabled: Bool) {
        requestAuthorization()
        let content = UNMutableNotificationContent()
        content.title = phase == .focus ? "专注完成" : "休息结束"
        content.body = phase == .focus ? "可以休息一下了。" : "可以开始下一轮专注了。"
        content.sound = soundEnabled ? .default : nil
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        Task { [center, logger, authorization] in
            await authorization?.value
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                return
            }
            do {
                try await center.add(request)
            } catch {
                logger.error("Notification delivery failed: \(error.localizedDescription)")
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        notification.request.content.sound == nil ? [.banner, .list] : [.banner, .list, .sound]
    }
}
