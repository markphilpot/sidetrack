import Foundation
import UserNotifications

final class NotificationManager {
    static let shared = NotificationManager()

    private init() {}

    func requestPermission() {
        let successCategory = UNNotificationCategory(
            identifier: "DOWNLOAD_SUCCESS",
            actions: [
                UNNotificationAction(identifier: "OPEN_FILE", title: "Open File", options: .foreground)
            ],
            intentIdentifiers: [],
            options: []
        )
        let paywallCategory = UNNotificationCategory(
            identifier: "PAYWALL",
            actions: [
                UNNotificationAction(identifier: "UPGRADE", title: "Upgrade", options: .foreground)
            ],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([successCategory, paywallCategory])
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
    }

    func sendSuccess(filename: String, localURL: URL) {
        guard AppSettings.shared.notificationsEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = "Download Complete"
        content.body = filename
        content.userInfo = ["localURL": localURL.path]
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

    func sendPaywallReached() {
        let content = UNMutableNotificationContent()
        content.title = "Trial Complete"
        content.body = "You've used all 5 free downloads. Click to upgrade Sidetrack."
        content.categoryIdentifier = "PAYWALL"
        deliver(content, id: "paywall")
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
