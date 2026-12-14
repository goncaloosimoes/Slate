import Foundation
import SlateCore
import UserNotifications

final class UserNotificationReminderScheduler: NSObject, ReminderScheduling, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let categoryID = "SLATE_REMINDER"
    static let completeActionID = "COMPLETE_TASK"
    static let snooze15ActionID = "SNOOZE_15M"
    static let snooze1HActionID = "SNOOZE_1H"

    var onAction: (@Sendable @MainActor (UUID, ReminderAction) -> Void)?
    var onOpenTask: (@Sendable @MainActor (UUID) -> Void)?

    private var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    override init() {
        super.init()
        configureCategoriesIfBundled()
    }

    private func configureCategoriesIfBundled() {
        guard isBundledApp else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let complete = UNNotificationAction(
            identifier: Self.completeActionID,
            title: "Complete Task",
            options: []
        )
        let snooze15 = UNNotificationAction(
            identifier: Self.snooze15ActionID,
            title: "Snooze 15 min",
            options: []
        )
        let snooze1H = UNNotificationAction(
            identifier: Self.snooze1HActionID,
            title: "Snooze 1 hour",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryID,
            actions: [complete, snooze15, snooze1H],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func authorizationStatus() async -> ReminderPermissionStatus {
        guard isBundledApp else { return .notDetermined }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return .authorized
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .notDetermined
        }
    }

    func requestAuthorization() async -> Bool {
        guard isBundledApp else { return false }
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func schedule(reminder: Reminder, taskTitle: String) {
        guard isBundledApp, reminder.remindAt > Date.now else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            let enqueue = {
                let content = UNMutableNotificationContent()
                content.title = AppBrand.name
                content.body = taskTitle
                content.sound = .default
                content.categoryIdentifier = Self.categoryID
                content.userInfo = ["taskID": reminder.taskID.uuidString]

                let components = Calendar.current.dateComponents(
                    [.year, .month, .day, .hour, .minute, .second],
                    from: reminder.remindAt
                )
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let request = UNNotificationRequest(
                    identifier: reminder.notificationIdentifier,
                    content: content,
                    trigger: trigger
                )
                center.add(request)
            }

            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                enqueue()
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                    if granted { enqueue() }
                }
            default:
                break
            }
        }
    }

    func cancel(notificationIdentifier: String) {
        guard isBundledApp else { return }
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [notificationIdentifier])
    }

    func syncPending(_ items: [(reminder: Reminder, taskTitle: String)]) {
        guard isBundledApp else { return }
        for item in items {
            schedule(reminder: item.reminder, taskTitle: item.taskTitle)
        }
    }

    func sendTestNotification() {
        guard isBundledApp else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            let enqueue = {
                let content = UNMutableNotificationContent()
                content.title = AppBrand.name
                content.body = "Reminders are working. You can complete or snooze tasks from this notification."
                content.sound = .default
                content.categoryIdentifier = Self.categoryID
                content.userInfo = ["taskID": UUID().uuidString]

                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
                let request = UNNotificationRequest(
                    identifier: "slate.reminder.test.\(UUID().uuidString)",
                    content: content,
                    trigger: trigger
                )
                center.add(request)
            }

            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                enqueue()
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                    if granted { enqueue() }
                }
            default:
                break
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        defer { completionHandler() }
        guard let rawTaskID = response.notification.request.content.userInfo["taskID"] as? String,
              let taskID = UUID(uuidString: rawTaskID) else { return }

        let actionIdentifier = response.actionIdentifier
        Task { @MainActor in
            switch actionIdentifier {
            case Self.completeActionID:
                onAction?(taskID, .completeTask)
            case Self.snooze15ActionID:
                onAction?(taskID, .snooze15Minutes)
            case Self.snooze1HActionID:
                onAction?(taskID, .snooze1Hour)
            case UNNotificationDefaultActionIdentifier:
                onOpenTask?(taskID)
            default:
                break
            }
        }
    }
}
