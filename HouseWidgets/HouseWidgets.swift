import AppIntents
import SwiftUI
import WidgetKit

@main struct HouseBundle: WidgetBundle {
    @WidgetBundleBuilder var body: some Widget {
        Newest().body
        HomeWidget(); LightWidget(); TVWidget(); DishWidget(); DryerWidget(); PiWidget()
        if #available(iOS 18.0, *) { MainControl(); RingControl(); TVControl() }
    }
}

struct Newest: WidgetBundle {
    @WidgetBundleBuilder var body: some Widget {
        WaterWidget(); SquaresWidget()
        #if compiler(>=6.4)                                                                  // the full page came with iOS 27 and Xcode 27
        if #available(iOS 27.0, *) { EveryWidget(); RemoteWidget(); RoomsWidget() }
        #endif
    }
}

struct HMoment: TimelineEntry { var date: Date, got: HGot, failed: String? = nil, armed: Set<String> = [] }

struct HProvider: TimelineProvider {
    var kind = HKind.home
    func placeholder(in context: Context) -> HMoment { HMoment(date: Date(), got: HGot(feed: Self.sample, at: Date())) }
    func getSnapshot(in context: Context, completion: @escaping (HMoment) -> Void) {
        let kept = House.kept()
        if context.isPreview { completion(kept.feed == nil ? placeholder(in: context) : HMoment(date: Date(), got: HGot(feed: kept.feed, at: Date()))); return }
        Task { completion(HMoment(date: Date(), got: await House.ask("?quick"))) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HMoment>) -> Void) {
        Task {
            let got = await House.ask("?quick"), now = Date(), u = UserDefaults.standard, t = now.timeIntervalSince1970
            let failed = t - u.double(forKey: "failed") < 20 ? u.string(forKey: "said") : nil
            let armed = Set(got.trouble == nil ? got.feed?.armed ?? [] : [])
            var all = [HMoment(date: now, got: got, failed: failed, armed: armed)]
            if failed != nil || !armed.isEmpty { all.append(HMoment(date: now.addingTimeInterval(16), got: got)) }
            // the minutes that a machine still needs go on without asking
            let end = got.feed?.dish.end ?? got.feed?.dish.begin ?? got.feed?.dryer?.end
            // iOS draws all of them before it shows the first, so a big widget gets only a few: otherwise a tap shows seconds later
            let steps: [Double] = kind.big ? (end == nil ? [40, 120, 480] : [5, 10, 15, 20, 30, 60, 120]) : end == nil ? [40, 60, 120, 240, 480] : Array(stride(from: 1.0, through: 30, by: 1)) + [40, 60, 120, 240]
            all += steps.map { HMoment(date: now.addingTimeInterval($0 * 60), got: got) }
            completion(Timeline(entries: all.sorted { $0.date < $1.date }, policy: .after(now.addingTimeInterval(got.trouble == nil ? 15 * 60 : 5 * 60))))
        }
    }
    static let sample = HFeed(at: 0, lights: [HLight(name: "Light", on: true, bright: 60, temp: 40, main: true, ring: HRing(on: true, hue: 120, sat: 100, bright: 100))], tv: HTV(on: true, paired: true, volume: 11, muted: false, keys: [HApp(id: "youtube.leanback.v4", name: "YouTube"), HApp(id: "one", name: "Books", sym: "book.closed.fill"), HApp(id: "two", name: "Stories", sym: "moon.zzz.fill"), HApp(id: "three", name: "Fish", sym: "fish.fill")]), dish: HDish(state: "off"), dryer: HDryer(state: "ok", power: "On", on: true, run: "active", running: true, remain: "01:20:00", mins: 80, percent: 46, job: "Drying", program: "Course 51", dry: "Normal", wrinkle: false, kidslock: false, energy_wh: 8000, remote: true), pis: [HPi(name: "pi-one", on: true, up: 700_000, temp: 50, mem: 40, disk: 25, control: true), HPi(name: "pi-two", on: true, up: 300_000, temp: 44, mem: 10, disk: 17, control: true, hole: true)])
}

struct HFace: View {
    let m: HMoment, kind: HKind
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    private var fam: HFam { switch family { case .systemSmall: .small; case .systemMedium: .medium; case .accessoryCircular: .circle; default: kind.fams == [.page] ? .page : .large } }
    var body: some View {
        HBoard(kind: kind, fam: fam, got: m.got, now: m.date, flat: mode != .fullColor, failed: m.failed, armed: m.armed)
            .environment(\.hTap) { p, label in AnyView(Button(intent: PressIntent(p, from: kind.rawValue)) { label }) }
            .widgetURL(URL(string: "myhome://" + (kind == .water ? "dryer-card" : kind.big ? "home" : kind.rawValue)))
            .containerBackground(for: .widget) { if fam == .circle { AccessoryWidgetBackground() } else { kind.back(m.got.feed) } }
    }
}
private func board(_ k: HKind, _ f: [WidgetFamily]) -> some WidgetConfiguration {
    StaticConfiguration(kind: "house." + k.rawValue, provider: HProvider(kind: k)) { HFace(m: $0, kind: k) }.configurationDisplayName(k.title).description(k.say).supportedFamilies(f).contentMarginsDisabled()
}
struct WaterWidget: Widget { var body: some WidgetConfiguration { board(.water, [.systemSmall]) } }
struct SquaresWidget: Widget { var body: some WidgetConfiguration { board(.squares, [.systemLarge]) } }
#if compiler(>=6.4)
@available(iOS 27.0, *) struct EveryWidget: Widget { var body: some WidgetConfiguration { board(.every, [.systemExtraLargePortrait]) } }
@available(iOS 27.0, *) struct RemoteWidget: Widget { var body: some WidgetConfiguration { board(.remote, [.systemExtraLargePortrait]) } }
@available(iOS 27.0, *) struct RoomsWidget: Widget { var body: some WidgetConfiguration { board(.house, [.systemExtraLargePortrait]) } }
#endif
struct HomeWidget: Widget { var body: some WidgetConfiguration { board(.home, [.systemMedium, .systemLarge]) } }
struct LightWidget: Widget { var body: some WidgetConfiguration { board(.light, [.systemSmall, .systemMedium, .systemLarge, .accessoryCircular]) } }
struct TVWidget: Widget { var body: some WidgetConfiguration { board(.tv, [.systemSmall, .systemMedium]) } }
struct DishWidget: Widget { var body: some WidgetConfiguration { board(.dish, [.systemSmall]) } }
struct DryerWidget: Widget { var body: some WidgetConfiguration { board(.dryer, [.systemSmall]) } }
struct PiWidget: Widget { var body: some WidgetConfiguration { board(.pi, [.systemSmall, .systemMedium]) } }

// MARK: Control Centre

@available(iOS 18.0, *) struct HState: ControlValueProvider {
    let read: @Sendable (HFeed) -> Bool
    var previewValue: Bool { true }
    func currentValue() async throws -> Bool { let g = await House.ask("?quick"); guard g.trouble == nil, let f = g.feed else { throw Refused(say: "No connection") }; return read(f) }
}
@available(iOS 18.0, *) struct MainControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "house.control.main", provider: HState { $0.lights.first?.lit ?? false }) { on in
            ControlWidgetToggle("Main light", isOn: on, action: SetMain()) { Label($0 ? "On" : "Off", systemImage: $0 ? "lightbulb.fill" : "lightbulb") }.tint(.yellow)
        }.displayName("Main light").description("Switches the main lighting.")
    }
}
@available(iOS 18.0, *) struct RingControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "house.control.ring", provider: HState { $0.lights.first?.ring?.on ?? false }) { on in
            ControlWidgetToggle("Colour light", isOn: on, action: SetRing()) { Label($0 ? "On" : "Off", systemImage: $0 ? "light.recessed.3.fill" : "light.recessed.3") }.tint(.green)
        }.displayName("Colour light").description("Switches the secondary lighting.")
    }
}
@available(iOS 18.0, *) struct TVControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "house.control.tv", provider: HState { $0.tv.on ?? false }) { on in
            ControlWidgetToggle("TV", isOn: on, action: SetTV()) { Label($0 ? "On" : "Off", systemImage: $0 ? "tv.fill" : "tv") }.tint(.cyan)
        }.displayName("TV").description("Switches the TV.")
    }
}
