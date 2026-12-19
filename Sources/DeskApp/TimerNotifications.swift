import Foundation
import UserNotifications

/// Thin wrapper around UserNotifications. It stays dormant when the code runs
/// outside the packaged app (tests, `swift run`) because notification centers
/// require a real bundle identifier to deliver anything.
enum TimerNotifications {
    static var isAvailable: Bool {
        Bundle.main.bundleIdentifier == "com.localdesk.app"
    }

    static func requestAuthorization() {
        guard isAvailable else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func post(title: String, body: String) {
        guard isAvailable else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString,
                                            content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
}
