import SwiftUI
import UserNotifications
import WidgetKit

@main struct HouseApp: App {
    @UIApplicationDelegateAdaptor(HouseDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @State private var store = Store()
    var body: some Scene {
        WindowGroup {
            HomePage(store: store).preferredColorScheme(.dark).tint(HColor.amber)
                .task(id: phase) { if phase == .active { await store.watch() } }
        }
        .onChange(of: phase) { _, p in if p == .background { WidgetCenter.shared.reloadAllTimelines() } }
    }
}
final class HouseDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool { UNUserNotificationCenter.current().delegate = self; return true }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}

/// What the page shows. A wish is shown at once; only the newest one is sent, one after the other.
@MainActor @Observable final class Store {
    var feed: HFeed?
    var at = Date.distantPast
    var trouble: String?
    var note: String?
    @ObservationIgnored private var wishes: [Int: [String: Int]] = [:]
    @ObservationIgnored private var busy: Set<Int> = []
    @ObservationIgnored private var still = Date.distantPast
    @ObservationIgnored private var noteOff: Task<Void, Never>?
    @ObservationIgnored private var planned = 0.0

    init() { let k = House.kept(); feed = k.feed; at = k.at }

    func watch() async {
        #if !DEBUG
        if Signature.until != nil { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
        await Renewal.plan("My Home")
        #endif
        while !Task.isCancelled { await load(); try? await Task.sleep(for: .seconds(4)) }
    }
    func load(_ how: String = "") async {
        let asked = Date(), g = await House.ask(how)
        guard !Task.isCancelled else { return }
        trouble = g.trouble
        // while a finger is on a slider, or something was sent since the question, the answer is older than the picture
        guard g.trouble == nil, let f = g.feed, busy.isEmpty, still < asked else { return }
        feed = f; at = g.at; await remind(f.dish)
    }
    func say(_ t: String) {
        note = t.isEmpty ? nil : t; noteOff?.cancel()
        noteOff = Task { try? await Task.sleep(for: .seconds(5)); if !Task.isCancelled { note = nil } }
    }

    // MARK: light

    func light(_ i: Int, _ k: String, _ v: Int) { light(i, [k: v]) }
    func light(_ i: Int, _ new: [String: Int]) {
        guard let all = feed?.lights, i < all.count else { return }
        var l = all[i]
        still = Date(); var main = l.lit, ring = l.ring?.on ?? false
        for (k, v) in new {
            switch k {
            case "main": main = v == 1
            case "ring": ring = v == 1
            case "bright": l.bright = v
            case "temp": l.temp = v
            case "hue": l.ring?.hue = v
            case "sat": l.ring?.sat = v
            case "glow": l.ring?.bright = v
            default: break
            }
        }
        if new["main"] == nil, new["bright"] != nil || new["temp"] != nil { main = true }
        if new["ring"] == nil, new["hue"] != nil || new["sat"] != nil || new["glow"] != nil { ring = true }
        if l.main != nil { l.main = main }
        l.ring?.on = ring; l.on = main || ring; feed?.lights[i] = l
        wishes[i, default: [:]].merge(new) { $1 }
        // a slider moved after its switch was turned off means "on" again
        if new["main"] == nil, new["bright"] != nil || new["temp"] != nil { wishes[i]?["main"] = 1 }
        if new["ring"] == nil, new["hue"] != nil || new["sat"] != nil || new["glow"] != nil { wishes[i]?["ring"] = 1 }
        if !busy.contains(i) { Task { await sendLight(i) } }
    }
    func mood(_ i: Int, _ m: HMood) {
        var q: [String: Int] = [:]
        for p in m.set.split(separator: "&") { let a = p.split(separator: "="); q[String(a[0])] = Int(a[1]) }
        light(i, q)
    }
    private func sendLight(_ i: Int) async {
        busy.insert(i); defer { busy.remove(i); still = Date() }
        while let w = wishes.removeValue(forKey: i), !w.isEmpty {
            let r = await House.send("light/\(i)/set?" + w.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "&"))
            if !r.ok { wishes[i] = nil; say(r.say) }
        }
    }

    // MARK: everything else

    /// Sends one order. Says what came of it and looks again.
    func tell(_ path: String, _ body: [String: Any]? = nil, quiet: Bool = false) async -> Bool {
        still = Date()
        let r = await House.send(path, body)
        if !quiet || !r.ok { say(r.say) }
        still = Date().addingTimeInterval(-0.001); await load("?now"); return r.ok
    }
    func connect(_ id: String, _ secret: String) async -> String? {
        let r = await House.send("dish/connect", ["id": id, "secret": secret]); await load(); return r.ok ? nil : r.say
    }
    /// The iPhone itself says when the machine is done, also when the app is closed by then.
    private func remind(_ d: HDish) async {
        #if !DEBUG
        let c = UNUserNotificationCenter.current(), end = d.state == "run" ? d.end ?? 0 : 0
        guard abs(end - planned) > 90 else { return }
        planned = end; c.removePendingNotificationRequests(withIdentifiers: ["dish"])
        let left = end - Date().timeIntervalSince1970
        guard left > 30 else { return }
        let n = UNMutableNotificationContent(); n.title = "Dishwasher"; n.body = "It should be finished now."; n.sound = .default
        try? await c.add(UNNotificationRequest(identifier: "dish", content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)))
        #endif
    }
}
