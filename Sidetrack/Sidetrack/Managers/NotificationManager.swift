import Foundation
import UserNotifications

final class NotificationManager {
    static let shared = NotificationManager()

    private init() {}

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
    }

    func sendSuccess(filename: String, localURL: URL) {
        guard AppSettings.shared.notificationsEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = "Download Complete"
        content.body = filename
        content.userInfo = ["localURL": localURL.path]

        let category = UNNotificationCategory(
            identifier: "DOWNLOAD_SUCCESS",
            actions: [
                UNNotificationAction(identifier: "OPEN_FILE", title: "Open File", options: .foreground)
            ],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
        content.categoryIdentifier = "DOWNLOAD_SUCCESS"

        deliver(content, id: "success-\(UUID().uuidString)")
    }

    func sendFailure(filename: String) {
        guard AppSettings.shared.notificationsEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = "Download Failed"
        content.body = filename
        deliver(content, id: "failure-\(UUID().uuidString)")
    }

    private func deliver(_ content: UNMutableNotificationContent, id: String) {
        let request = UNNotificationRequest(
            identifier: id,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
