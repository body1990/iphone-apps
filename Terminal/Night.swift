import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI
import WidgetKit

// Night Watch (idea 1) and the live trades (idea 3). A free app gets no messages from Apple's servers, so this is the way: the Pi sends
// its message to the app ntfy, an automation of Shortcuts hears it and runs "Listen to the terminal", this asks the Pi what is due and
// sets a real alarm a few seconds ahead. It rings on silent and in every Focus, also on the Watch.

@available(iOS 26.1, *) struct NoMore: AlarmMetadata {}

/// The iPhone's own alarm.
enum Ringer {
    enum State { case yes, no, ask, old }
    static var state: State {
        guard #available(iOS 26.1, *) else { return .old }
        switch AlarmManager.shared.authorizationState { case .authorized: return .yes; case .denied: return .no; default: return .ask }
    }
    /// Asks once. -> what went wrong, in words
    static func allow() async -> String? {
        guard #available(iOS 26.1, *) else { return nil }
        do { if state == .ask { _ = try await AlarmManager.shared.requestAuthorization() }; return nil } catch { return "iOS did not ask: \(error.localizedDescription) (\((error as NSError).domain) \((error as NSError).code))" }
    }
    /// Rings in a few seconds. `ring`: which one of the Pi, so that Stop reaches the Pi too.
    static func ring(_ title: String, _ ring: String, _ place: String, in seconds: Double = 2) async throws {
        guard #available(iOS 26.1, *) else { throw CocoaError(.featureUnsupported) }
        let plan = AlarmButton(text: "See the plan", textColor: .white, systemImageName: "list.bullet")
        let look = AlarmPresentation(alert: AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title), secondaryButton: plan, secondaryButtonBehavior: .custom))
        let what = AlarmAttributes<NoMore>(presentation: look, metadata: NoMore(), tintColor: Hue.orange)
        let id = UUID()
        _ = try await AlarmManager.shared.schedule(id: id, configuration: .alarm(schedule: .fixed(Date().addingTimeInterval(seconds)), attributes: what, stopIntent: StopRing(ring), secondaryIntent: SeePlan(id.uuidString, ring, place), sound: .default))
    }
    static func quiet(_ id: String) { if #available(iOS 26.1, *), let u = UUID(uuidString: id) { try? AlarmManager.shared.stop(id: u) } }
}

struct StopRing: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop"
    static let isDiscoverable = false
    @Parameter(title: "Ring") var ring: String
    init() { ring = "" }
    init(_ ring: String) { self.ring = ring }
    func perform() async throws -> some IntentResult { if !ring.isEmpty { await WidgetPi.night(["done": ring]) }; return .result() }
}
struct SeePlan: LiveActivityIntent {
    static let title: LocalizedStringResource = "See the plan"
    static let isDiscoverable = false
    static let openAppWhenRun = true
    @Parameter(title: "Alarm") var alarm: String
    @Parameter(title: "Ring") var ring: String
    @Parameter(title: "Page") var place: String
    init() { alarm = ""; ring = ""; place = "" }
    init(_ alarm: String, _ ring: String, _ place: String) { self.alarm = alarm; self.ring = ring; self.place = place }
    @MainActor func perform() async throws -> some IntentResult {
        Ringer.quiet(alarm)
        AppDelegate.me?.go(place)
        if !ring.isEmpty { await WidgetPi.night(["done": ring]) }
        return .result()
    }
}

enum Listener {
    /// Asks the Pi what is due: sets the alarm, brings the live trades up to date. `how`: auto (the shortcut) or app.
    @discardableResult static func listen(_ how: String) async -> NightNow? {
        guard let now = await WidgetPi.get("/api/night/now?v=\(version)&how=\(how)", NightNow.self) else { return nil }
        if let r = now.ring, UserDefaults.standard.string(forKey: "rang") != r.id {
            do {
                try await Ringer.ring(r.kind == "crash" ? "Crash alarm. \(r.text)" : r.title, r.id, place(r))
                UserDefaults.standard.set(r.id, forKey: "rang"); UserDefaults.standard.removeObject(forKey: "rang.no")
                await WidgetPi.night(["heard": r.id, "how": how])
            } catch { UserDefaults.standard.set(error.localizedDescription, forKey: "rang.no") }          // shown on the page "Night Watch" of the app
        }
        if let l = now.live { await LiveTrades.sync(l) }
        WidgetCenter.shared.reloadTimelines(ofKind: "cockpit")
        return now
    }
    private static func place(_ r: Ring) -> String { r.kind == "smoke" ? "#mg" : r.kind == "test" ? "#night" : "#slide" + (r.coins?.first.map { "/" + $0.k.webSafe } ?? "") }
    static var version: String { (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.0").webVersion }
}
private extension String { var webVersion: String { filter { $0.isNumber || $0 == "." } } }

/// The running trades on the Lock Screen. One for each trade; a sold one stays for half an hour.
@MainActor enum LiveTrades {
    static func sync(_ all: [NowTrade]) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let now = Date(), shown = Activity<TradeAttributes>.activities
        for t in all {
            let c = ActivityContent(state: TradeAttributes.ContentState(trade: t, at: now), staleDate: now.addingTimeInterval(12 * 60))
            if let a = shown.first(where: { $0.attributes.id == t.id && ($0.activityState == .active || $0.activityState == .stale) }) {
                if t.over { await a.end(c, dismissalPolicy: .after(now.addingTimeInterval(1800))) } else { await a.update(c) }
            } else if !t.over { _ = try? Activity.request(attributes: TradeAttributes(id: t.id), content: c, pushType: nil) }        // iOS allows it in front and inside the shortcut
        }
        for a in shown where a.activityState != .ended && a.activityState != .dismissed && !all.contains(where: { $0.id == a.attributes.id }) { await a.end(nil, dismissalPolicy: .immediate) }
    }
}

// MARK: for Shortcuts and Siri

/// The one action that the automation runs.
struct ListenIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Listen to the terminal"
    static let description = IntentDescription("Asks your Pi what is due: rings the crash alarm and brings the live trade up to date. Use it in an automation that starts with a notification of ntfy.")
    func perform() async throws -> some IntentResult { await Listener.listen("auto"); return .result() }
}
struct WhatNow: AppIntent {
    static let title: LocalizedStringResource = "What should I do now?"
    static let description = IntentDescription("One sentence from your Pi.")
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let h = (await WidgetPi.now(lite: true, within: 20)).feed?.head else { return .result(dialog: "I can not reach your Pi.") }
        let ar = Locale.current.language.languageCode?.identifier == "ar", say = ar ? "\(h.ar ?? h.t) \(h.arB ?? h.b)" : "\(h.t) \(h.b)"
        return .result(dialog: IntentDialog(stringLiteral: say))
    }
}
struct TerminalShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: WhatNow(), phrases: ["What should I do now in \(.applicationName)", "Ask \(.applicationName) what to do"], shortTitle: "What now?", systemImageName: "questionmark.bubble")
        AppShortcut(intent: ListenIntent(), phrases: ["Listen to \(.applicationName)"], shortTitle: "Listen to the terminal", systemImageName: "bell.and.waves.left.and.right")
    }
    static let shortcutTileColor = ShortcutTileColor.orange
}
