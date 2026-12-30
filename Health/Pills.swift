import Foundation
import UserNotifications

/// Reminders for medicines. What is due when comes from the Pi, but the iPhone itself rings: also without a connection.
@MainActor enum Pills {
    private struct Slot: Decodable { let time: String, days: [Int], dates: [String], title: String, body: String }
    private struct Plan: Decodable { let slots: [Slot], open: [String], nag: Int }
    private struct Tick: Codable, Equatable { let day: String, time: String, at: Int }

    nonisolated static let kind = "pill"
    private static let mark = "pill."
    private static weak var pi: HealthPi?
    private static var box: UserDefaults { .standard }
    private static var center: UNUserNotificationCenter { .current() }
    /// How many reminders the Pi has asked for. The page shows it.
    static var count: Int { box.integer(forKey: "pills") }
    /// Ticked in a message while the Pi could not be reached.
    private static var queue: [Tick] {
        get { box.data(forKey: "pills.queue").flatMap { try? JSONDecoder().decode([Tick].self, from: $0) } ?? [] }
        set { box.set(try? JSONEncoder().encode(newValue), forKey: "pills.queue") }
    }

    static func start(_ p: HealthPi) {
        pi = p
        let taken = UNNotificationAction(identifier: "taken", title: "Taken", options: []), later = UNNotificationAction(identifier: "later", title: "In 15 minutes", options: [])
        center.setNotificationCategories([UNNotificationCategory(identifier: kind, actions: [taken, later], intentIdentifiers: [])])
    }

    nonisolated static func day(_ d: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    /// "2030-01-31", "08:00"
    private static func date(_ day: String, _ time: String) -> Date? {
        let d = day.split(separator: "-").compactMap { Int($0) }, t = time.split(separator: ":").compactMap { Int($0) }
        guard d.count == 3, t.count == 2 else { return nil }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: d[0], month: d[1], day: d[2], hour: t[0], minute: t[1]))
    }

    /// Asks the Pi what is due and sets everything anew. Without an answer the reminders of last time stay.
    static func renew() async {
        guard let pi, pi.signedIn else { return }
        await flush()
        guard let (d, a) = try? await pi.ask("/api/med/plan?d=\(day(Date()))", limit: 15), a.statusCode == 200, let p = try? JSONDecoder().decode(Plan.self, from: d) else { return }
        box.set(p.slots.count, forKey: "pills")
        await set(p)
        pi.shell?.push()
    }

    private static func content(_ title: String, _ body: String, _ time: String, _ day: String? = nil) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = .default; c.categoryIdentifier = kind; c.threadIdentifier = kind
        c.userInfo = day.map { ["time": time, "day": $0] } ?? ["time": time]
        return c
    }

    private static func set(_ p: Plan) async {
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        var new: [UNNotificationRequest] = []
        for (i, s) in p.slots.enumerated() {
            let t = s.time.split(separator: ":").compactMap { Int($0) }
            guard t.count == 2 else { continue }
            func add(_ end: String, _ when: DateComponents, _ repeats: Bool, _ day: String? = nil) {
                new.append(UNNotificationRequest(identifier: "\(mark)\(i).\(s.time).\(end)", content: content(s.title, s.body, s.time, day), trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: repeats)))
            }
            if !s.dates.isEmpty {
                for d in s.dates { if let at = date(d, s.time), at > Date() { add(d, Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at), false, d) } }
            } else if s.days.isEmpty { add("daily", DateComponents(hour: t[0], minute: t[1]), true) } else {
                for w in s.days { add("w\(w)", DateComponents(hour: t[0], minute: t[1], weekday: w % 7 + 1), true) }          // the Pi counts from Monday, Apple from Sunday
            }
        }
        new = Array(new.prefix(48))                                                    // iOS keeps 64 for an app
        if p.nag > 0 {
            for k in p.open.prefix(12) {
                let x = k.split(separator: " ").map(String.init)
                guard x.count == 2, let at = date(x[0], x[1])?.addingTimeInterval(Double(p.nag) * 60), at > Date() else { continue }
                new.append(UNNotificationRequest(identifier: nag(x[0], x[1]), content: content("Not ticked yet", "Your medicine of \(x[1])", x[1], x[0]), trigger: UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at), repeats: false)))
            }
        }
        for r in new { try? await center.add(r) }
        let keep = Set(new.map(\.identifier))
        center.removePendingNotificationRequests(withIdentifiers: await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(mark) && !$0.hasPrefix(mark + "later") && !keep.contains($0) })
    }

    private static func nag(_ day: String, _ time: String) -> String { "\(mark)nag.\(day).\(time)" }

    /// A button in the message, or a tap on it.
    static func answer(_ what: String, _ day: String, _ time: String, _ title: String, _ body: String) async {
        switch what {
        case "taken":
            queue.append(Tick(day: day, time: time, at: Int(Date().timeIntervalSince1970)))
            center.removePendingNotificationRequests(withIdentifiers: [nag(day, time), mark + "later." + time])
            await flush(); pi?.shell?.event("mh-new"); Boards.renew()
        case "later":
            center.removePendingNotificationRequests(withIdentifiers: [nag(day, time)])
            try? await center.add(UNNotificationRequest(identifier: mark + "later." + time, content: content(title, body, time, day), trigger: UNTimeIntervalNotificationTrigger(timeInterval: 900, repeats: false)))
        case UNNotificationDefaultActionIdentifier: pi?.shell?.open("#/meds")
        default: break
        }
    }

    /// Brings the ticks home. Twice the same does no harm there.
    private static func flush() async {
        guard let pi, pi.signedIn else { return }
        for t in queue {
            guard let b = try? JSONSerialization.data(withJSONObject: ["day": t.day, "time": t.time, "at": t.at, "state": "taken"]), let (_, a) = try? await pi.ask("/api/med/take", "POST", b, limit: 10) else { return }
            if a.statusCode == 200 || a.statusCode == 400 || a.statusCode == 404 { queue.removeAll { $0 == t } } else { return }
        }
    }

    /// Signed out: nothing about medicines stays on this iPhone.
    static func clear() {
        box.removeObject(forKey: "pills"); box.removeObject(forKey: "pills.queue")
        Task {
            center.removePendingNotificationRequests(withIdentifiers: await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(mark) })
            center.removeDeliveredNotifications(withIdentifiers: await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(mark) })
        }
    }
}
