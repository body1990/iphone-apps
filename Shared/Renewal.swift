import Foundation
import UserNotifications

/// Free apps stop after 7 days. A day and three hours before, the iPhone says so.
enum Renewal {
    static func plan(_ app: String) async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized, let until = Signature.until else { return }
        for (name, before, when) in [("renew1", 24.0, "tomorrow"), ("renew2", 3.0, "in 3 hours")] {
            center.removePendingNotificationRequests(withIdentifiers: [name])
            let at = until.addingTimeInterval(-before * 3600).timeIntervalSinceNow
            guard at > 60 else { continue }
            let c = UNMutableNotificationContent(); c.title = app; c.body = "The app stops \(when). Renew it with siboot: My apps, Refresh."; c.sound = .default
            try? await center.add(UNNotificationRequest(identifier: name, content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: at, repeats: false)))
        }
    }
}
