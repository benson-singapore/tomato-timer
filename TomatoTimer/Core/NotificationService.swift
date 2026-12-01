import OSLog
import UserNotifications

@MainActor
protocol PhaseNotifying {
    func requestAuthorization()
    func notifyCompletion(of phase: TimerPhase)
}

@MainActor
final class NotificationService: NSObject, PhaseNotifying, UNUserNotificationCenterDelegate {
    private let center: UNUserNotificationCenter
    private let onOpenCompletion: @MainActor () -> Void
    private let logger = Logger(subsystem: "com.benson.TomatoTimer", category: "Notifications")
    private var authorization: Task<Void, Never>?

    init(center: UNUserNotificationCenter = .current(), onOpenCompletion: @escaping @MainActor () -> Void = {}) {
        self.center = center
        self.onOpenCompletion = onOpenCompletion
        super.init()
        center.delegate = self
    }

    func requestAuthorization() {
        guard authorization == nil else { return }
        authorization = Task { [center, logger] in
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .notDetermined else { return }
            do {
                _ = try await center.requestAuthorization(options: [.alert])
            } catch {
                logger.error("Notification authorization failed: \(error.localizedDescription)")
            }
        }
    }

    func notifyCompletion(of phase: TimerPhase) {
        requestAuthorization()
        let content = UNMutableNotificationContent()
        content.title = phase == .focus ? "专注完成" : "休息结束"
        content.body = phase == .focus ? "可以休息一下了。" : "可以开始下一轮专注了。"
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
        didReceive response: UNNotificationResponse
    ) async {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            await onOpenCompletion()
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
