import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// New in 2.0: the Cockpit, a whole page of the home screen, and the running trade on the Lock Screen, in the Dynamic Island and on the Watch.

/// Turns the night alarm on and off, without opening the app.
/// A widget does not hand the new value over (only a control does), so the switch carries it.
struct NightSwitch: AppIntent {
    static let title: LocalizedStringResource = "Night alarm"
    static let isDiscoverable = false
    @Parameter(title: "On") var value: Bool
    init() { value = true }
    init(_ on: Bool) { value = on }
    func perform() async throws -> some IntentResult { await WidgetPi.night(["on": value]); UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "again"); return .result() }
}

struct CockpitMoment: TimelineEntry { var date: Date, got: NowGot }

struct CockpitProvider: TimelineProvider {
    func placeholder(in context: Context) -> CockpitMoment { CockpitMoment(date: Date(), got: NowGot(feed: Self.sample, at: Date())) }
    func getSnapshot(in context: Context, completion: @escaping (CockpitMoment) -> Void) {
        Task { let g = await WidgetPi.now(within: context.isPreview ? 3600 : 60); completion(g.feed == nil && context.isPreview ? placeholder(in: context) : CockpitMoment(date: Date(), got: g)) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<CockpitMoment>) -> Void) {
        Task {
            let tapped = Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: "again") < 8, g = await WidgetPi.now(within: tapped ? 1 : 50), now = Date()
            // iOS draws every entry before it shows the first, so there are only a few: they say how old the prices are
            let all = [0.0, 40, 120, 480].map { CockpitMoment(date: now.addingTimeInterval($0 * 60), got: g) }
            completion(Timeline(entries: all, policy: .after(now.addingTimeInterval(g.trouble == nil ? 15 * 60 : 5 * 60))))
        }
    }
    static let sample = NowFeed(at: 0, head: NowHead(kind: "quiet", t: "Nothing to do today.", b: "No crash and no warning."), btc: NowBtc(p: 50000, d: 1.2),
        tiles: ["ETH", "SOL", "XRP", "BNB", "NEAR", "ZEC", "UNI", "TAO"].enumerated().map { NowTile(s: $1, k: "binance:spot:\($1)USDT", p: 1, d: Double($0 % 5) - 1.5) }, night: NowNight(on: true, odds: "4 in 1,000"),
        bars: (0..<72).map { i in let v = 50000 + 900 * sin(Double(i) / 9) + 300 * sin(Double(i) / 3); return [0, v, v, v, v] })
}

struct NightToggle: ToggleStyle { func makeBody(configuration c: Configuration) -> some View { NightKnob(on: c.isOn) } }

struct CockpitFace: View {
    let m: CockpitMoment
    @Environment(\.widgetRenderingMode) private var mode
    var body: some View {
        CockpitBoard(got: m.got, now: m.date, flat: mode != .fullColor, taps: CockpitTaps(again: { l in AnyView(Button(intent: AskAgain()) { l }.buttonStyle(.plain)) },
            night: { on in AnyView(Toggle(isOn: on, intent: NightSwitch(!on)) { Text("Night alarm") }.toggleStyle(NightToggle())) }))
            .environment(\.colorScheme, .dark).widgetURL(WLink.page("start"))
            .containerBackground(for: .widget) { LinearGradient(colors: [Hue.c(0x0D1521), Hue.c(0x080C13)], startPoint: .top, endPoint: .bottom) }
    }
}
#if compiler(>=6.4)                                                                  // the full page came with iOS 27 and Xcode 27
@available(iOS 27.0, *) struct CockpitWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "cockpit", provider: CockpitProvider()) { CockpitFace(m: $0) }
            .configurationDisplayName("Cockpit").description("A whole page: what to do now, Bitcoin, eight coins, the night alarm and four buttons.").supportedFamilies([.systemExtraLargePortrait]).contentMarginsDisabled()
    }
}
#endif

struct TradeActivity: Widget {
    var body: some WidgetConfiguration {
        let c = ActivityConfiguration(for: TradeAttributes.self) { x in
            TradeLock(state: x.state, old: x.isStale).activityBackgroundTint(Hue.c(0x080E18).opacity(0.86)).activitySystemActionForegroundColor(.white).widgetURL(WLink.page("slide"))
        } dynamicIsland: { x in
            let t = x.state.trade
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { HStack(spacing: 8) { CoinDisc(s: t.s, size: 34); Text(t.name).font(.system(size: 16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7) } }
                DynamicIslandExpandedRegion(.trailing) { Text(WText.change(t.pct, 1)).font(.system(size: 24, weight: .bold)).monospacedDigit().foregroundStyle(Hue.tone(t.pct)) }
                DynamicIslandExpandedRegion(.bottom) {
                    if t.over { Text("Sold, " + t.text.replacingOccurrences(of: "sold after ", with: "")).font(.system(size: 14)).foregroundStyle(Hue.soft) }
                    else { VStack(spacing: 6) { TradeLine(line: t.line, yb: t.yb, ys: t.ys).frame(height: 48); WayBar(way: t.way); HStack { Text(t.text); Spacer(minLength: 4); Text(WText.price(t.sell)).monospacedDigit() }.font(.system(size: 13)).foregroundStyle(Hue.soft).lineLimit(1).minimumScaleFactor(0.8) }.padding(.horizontal, 7).padding(.bottom, 5) }
                }
            } compactLeading: { CoinDisc(s: t.s, size: 23) }
              compactTrailing: { Text(WText.change(t.pct, 1)).font(.system(size: 14, weight: .bold)).monospacedDigit().foregroundStyle(Hue.tone(t.pct)) }
              minimal: { CoinDisc(s: t.s, size: 23) }
            .widgetURL(WLink.page("slide")).keylineTint(Hue.green)
        }
        return c.onWatch()
    }
}
private extension WidgetConfiguration {
    /// The small form for the Watch, since iOS 18.
    func onWatch() -> some WidgetConfiguration { if #available(iOS 18.0, *) { return supplementalActivityFamilies([.small]) } else { return self } }
}
struct TradeLock: View {
    let state: TradeAttributes.ContentState, old: Bool
    var body: some View { if #available(iOS 18.0, *) { TradeSizes(state: state, old: old) } else { TradeCard(t: state.trade, old: old, at: state.at).padding(14) } }
}
/// The small one is the Watch.
@available(iOS 18.0, *) struct TradeSizes: View {
    let state: TradeAttributes.ContentState, old: Bool
    @Environment(\.activityFamily) private var family
    var body: some View {
        let t = state.trade
        if family == .small {
            VStack(alignment: .leading, spacing: 2) {
                HStack { CoinDisc(s: t.s, size: 24); Text(t.over ? "sold" : t.name).font(.system(size: 14, weight: .semibold)).lineLimit(1) }
                Text(WText.change(t.pct, 1)).font(.system(size: 27, weight: .bold)).monospacedDigit().foregroundStyle(Hue.tone(t.pct))
                Text(t.over ? "fees paid" : "sells at \(WText.price(t.sell))").font(.system(size: 13)).foregroundStyle(Hue.soft).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(8)
        } else { TradeCard(t: t, old: old, at: state.at).padding(14) }
    }
}
