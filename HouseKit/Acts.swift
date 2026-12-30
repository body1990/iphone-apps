import AppIntents
import SwiftUI
import WidgetKit

/// What a button on a widget tells the Pi.
struct HPress: Hashable { var path: String, program = "" }

struct PressIntent: AppIntent {
    static let title: LocalizedStringResource = "Button"
    static let isDiscoverable = false
    @Parameter(title: "Path") var path: String
    @Parameter(title: "Program") var program: String
    @Parameter(title: "Widget") var from: String
    init() {}
    init(_ p: HPress, from k: String = "") { path = p.path; program = p.program; from = k }

    func perform() async throws -> some IntentResult {
        let u = UserDefaults.standard, now = Date().timeIntervalSince1970
        if path == "again" { return .result() }                                          // the widget asks anew after every tap
        // "arm/…" is the first of two taps (a restart, stopping the dryer). The Pi remembers it: this code may run in the app, where the widget cannot look.
        let r = await House.send(path, program.isEmpty ? nil : ["program": program])
        u.set(r.ok ? 0 : now, forKey: "failed"); u.set(r.say, forKey: "said")
        if path.hasPrefix("arm/") { return .result() }
        // The other widgets show the same light. The tapped one is drawn anew by iOS itself, and must not wait in line behind them.
        for k in HKind.allCases where k.rawValue != from { WidgetCenter.shared.reloadTimelines(ofKind: "house." + k.rawValue) }
        if #available(iOS 18.0, *) { ControlCenter.shared.reloadAllControls() }
        return .result()
    }
}

struct Refused: LocalizedError { var say: String; var errorDescription: String? { say } }
private func must(_ path: String) async throws { let r = await House.send(path); WidgetCenter.shared.reloadAllTimelines(); if !r.ok { throw Refused(say: r.say) } }

// For the Control Centre, the lock screen, the Action button and Siri Shortcuts.
@available(iOS 18.0, *) struct SetMain: SetValueIntent {
    static let title: LocalizedStringResource = "Switch the main light"
    @Parameter(title: "On") var value: Bool
    init() {}
    func perform() async throws -> some IntentResult { try await must("light/0/set?main=\(value ? 1 : 0)"); return .result() }
}
@available(iOS 18.0, *) struct SetRing: SetValueIntent {
    static let title: LocalizedStringResource = "Switch the colour light"
    @Parameter(title: "On") var value: Bool
    init() {}
    func perform() async throws -> some IntentResult { try await must("light/0/set?ring=\(value ? 1 : 0)"); return .result() }
}
@available(iOS 18.0, *) struct SetTV: SetValueIntent {
    static let title: LocalizedStringResource = "Switch the TV"
    @Parameter(title: "On") var value: Bool
    init() {}
    func perform() async throws -> some IntentResult { try await must(value ? "on" : "off"); return .result() }
}
