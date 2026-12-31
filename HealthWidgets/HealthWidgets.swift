import AppIntents
import SwiftUI
import UserNotifications
import WidgetKit

@main struct HealthBundle: WidgetBundle {
    @WidgetBundleBuilder var body: some Widget {
        Pages().body; PillsWidget()
        ClockWidget(); FactoryWidget(); HeartWidget(); OxygenWidget()
        Rest().body
    }
}
struct Pages: WidgetBundle {
    @WidgetBundleBuilder var body: some Widget {
        HologramWidget()
        #if compiler(>=6.4)                                                                  // the full page came with iOS 27 and Xcode 27
        if #available(iOS 27.0, *) { EverythingWidget(); LabWidget() }
        #endif
    }
}
struct Rest: WidgetBundle { @WidgetBundleBuilder var body: some Widget { NightWidget(); ClimbWidget(); DNAWidget(); BatteryWidget() } }

struct VMoment: TimelineEntry { var date: Date, got: VGot }

struct VProvider: TimelineProvider {
    let kind: VKind
    func placeholder(in context: Context) -> VMoment { VMoment(date: Date(), got: VGot(feed: .sample(), at: Date())) }
    func getSnapshot(in context: Context, completion: @escaping (VMoment) -> Void) {
        let kept = VHome.old()
        if context.isPreview { completion(VMoment(date: Date(), got: VGot(feed: kept.feed ?? .sample(), at: Date()))); return }
        Task { completion(VMoment(date: Date(), got: await VHome.shared.ask())) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<VMoment>) -> Void) {
        Task {
            let got = await VHome.shared.ask(), now = Date(), midnight = Calendar.current.startOfDay(for: now.addingTimeInterval(86400))
            // iOS draws all of them before it shows the first: only what counts on by itself gets more than one
            // after a tap only the picture of now, or the tick would show seconds later
            let quick = now.timeIntervalSince1970 - UserDefaults.standard.double(forKey: "ticked") < 20
            let more: [Double] = if quick { [] } else { switch kind { case .heart, .factory: [10, 20, 30, 45, 60, 90, 120]; case .clock: [15, 30, 60, 120]; case .everything: [30, 90]; default: [60, 180] } }
            var days = more.map { now.addingTimeInterval($0 * 60) }
            let l = days.last ?? now; if l < midnight { days.append(max(midnight, l.addingTimeInterval(60))) }
            if let t = VDay.turn(after: now) { days.append(t); days.sort() }                 // light in the morning, dark in the evening, also without a new answer
            completion(Timeline(entries: ([now] + days).map { VMoment(date: $0, got: got) }, policy: .after(now.addingTimeInterval(got.code != nil ? 5 * 60 : got.trouble != nil || quick ? 10 * 60 : 30 * 60))))
        }
    }
}

struct VFace: View {
    let m: VMoment, kind: VKind
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode
    private var dark: Bool { switch m.got.feed?.look { case "dark": true; case "light": false; default: scheme == .dark || VDay.night(m.date) } }
    var body: some View {
        VBoard(kind: kind, got: m.got, now: m.date, press: { p, face in AnyView(Toggle(isOn: p.done, intent: TickIntent(p, m.got.feed?.day ?? "", kind.rawValue)) { EmptyView() }.toggleStyle(TickStyle(done: p.done, face: face))) }, flat: mode != .fullColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // iOS lays a grey sheen over the ground below, and boxes fade into it. So the same ground is drawn once more, as a part of the picture.
            .background { if mode == .fullColor { VBack(kind: kind, ink: Ink(dark: dark)) } }
            .environment(\.colorScheme, dark ? .dark : .light)
            .privacySensitive()
            .contentTransition(.identity).transaction { $0.animation = nil }                  // a tick is there at once, without a fade
            .widgetURL(URL(string: "myhealth://open/" + (m.got.code != nil ? "widgets" : kind.page)))
            .containerBackground(for: .widget) { VBack(kind: kind, ink: Ink(dark: dark)) }
    }
}
/// iOS keeps both faces of a switch and shows the other one at the tap, long before the Pi has answered. If the tick did not arrive, the next picture takes it back.
struct TickStyle: ToggleStyle {
    /// Already taken: it stays green, also after one more tap. (Switched off instead, iOS shows it pale.)
    let done: Bool, face: (Bool) -> AnyView
    func makeBody(configuration: Configuration) -> some View { face(configuration.isOn || done).transition(.identity).contentTransition(.identity) }
}
private func face(_ k: VKind, _ f: [WidgetFamily]) -> some WidgetConfiguration {
    StaticConfiguration(kind: "health." + k.rawValue, provider: VProvider(kind: k)) { VFace(m: $0, kind: k) }.configurationDisplayName(k.title).description(k.say).supportedFamilies(f).contentMarginsDisabled()
}
#if compiler(>=6.4)
@available(iOS 27.0, *) struct EverythingWidget: Widget { var body: some WidgetConfiguration { face(.everything, [.systemExtraLargePortrait]) } }
@available(iOS 27.0, *) struct LabWidget: Widget { var body: some WidgetConfiguration { face(.lab, [.systemExtraLargePortrait]) } }
#endif
struct HologramWidget: Widget { var body: some WidgetConfiguration { face(.hologram, [.systemLarge]) } }
struct ClockWidget: Widget { var body: some WidgetConfiguration { face(.clock, [.systemLarge]) } }
struct FactoryWidget: Widget { var body: some WidgetConfiguration { face(.factory, [.systemLarge]) } }
struct HeartWidget: Widget { var body: some WidgetConfiguration { face(.heart, [.systemMedium]) } }
struct OxygenWidget: Widget { var body: some WidgetConfiguration { face(.oxygen, [.systemMedium]) } }
struct NightWidget: Widget { var body: some WidgetConfiguration { face(.night, [.systemMedium]) } }
struct ClimbWidget: Widget { var body: some WidgetConfiguration { face(.climb, [.systemMedium]) } }
struct PillsWidget: Widget { var body: some WidgetConfiguration { face(.pills, [.systemMedium]) } }
struct DNAWidget: Widget { var body: some WidgetConfiguration { face(.dna, [.systemSmall]) } }
struct BatteryWidget: Widget { var body: some WidgetConfiguration { face(.battery, [.systemSmall]) } }

/// "Taken", right on the home screen.
struct TickIntent: AppIntent {
    static var title: LocalizedStringResource = "Tick a medicine as taken"
    static var isDiscoverable: Bool { false }
    @Parameter(title: "Medicine") var med: Int
    @Parameter(title: "Day") var day: String
    @Parameter(title: "Time") var time: String
    @Parameter(title: "Widget") var from: String
    @Parameter(title: "Taken") var done: Bool
    init() {}
    init(_ p: VPill, _ d: String, _ k: String) { med = p.med; day = d; time = p.time; from = k; done = p.done }
    func perform() async throws -> some IntentResult {
        if done { return .result() }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "ticked")
        // ticked: then the second reminder of the app is not needed any more
        if await VHome.shared.taken(med, day, time) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["pill.nag.\(day).\(time)", "pill.later.\(time)"]) }
        // the tapped widget is drawn anew by iOS itself, and must not wait in line behind the others
        for k in VKind.allCases where k.rawValue != from { WidgetCenter.shared.reloadTimelines(ofKind: "health." + k.rawValue) }
        return .result()
    }
}
