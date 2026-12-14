import Foundation
import SlateCore
import UserNotifications

final class UserNotificationReminderScheduler: ReminderScheduling, @unchecked Sendable {
    private var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    func schedule(reminder: Reminder, taskTitle: String) {
        guard isBundledApp else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            let proceed = {
                let content = UNMutableNotificationContent()
                content.title = AppBrand.name
                content.body = taskTitle
                content.sound = .default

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
            case .authorized, .provisional:
                proceed()
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                    if granted { proceed() }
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
}
