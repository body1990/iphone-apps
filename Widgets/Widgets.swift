import AppIntents
import SwiftUI
import WidgetKit

@main struct TerminalWidgets: WidgetBundle {
    @WidgetBundleBuilder var body: some Widget {
        Newest().body
        WatchWidget(); HeatWidget(); RangeWidget(); RaceWidget(); CoinWidget(); BitcoinWidget(); BuysWidget()
    }
}
/// New in 2.0 (Two.swift)
struct Newest: WidgetBundle {
    @WidgetBundleBuilder var body: some Widget {
        TradeActivity()
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { CockpitWidget() }
        #endif
    }
}

/// What the three kinds of settings have in common.
protocol Choice: WidgetConfigurationIntent {
    var ground: GroundChoice { get }
    var colors: ColorsChoice { get }
    var ordered: String? { get }
    /// What to ask the Pi, and the name under which the open page is remembered.
    func question(_ k: WKind) -> String
}
extension ListIntent: Choice {
    var ordered: String? { order.value }
    func question(_ k: WKind) -> String { "what=list" + (list?.query ?? "") }
}
extension CoinIntent: Choice {
    var ordered: String? { nil }
    func question(_ k: WKind) -> String { "what=coin&k=" + (coin ?? .bitcoin).key.webSafe }
}
extension PlainIntent: Choice {
    var ordered: String? { nil }
    func question(_ k: WKind) -> String { k == .btc ? "what=btc" : "what=coins" }
}

struct Moment: TimelineEntry { var date: Date, got: WGot, style = WStyle(), page = 0, slot = "" }

struct Provider<C: Choice>: AppIntentTimelineProvider {
    let kind: WKind

    func placeholder(in context: Context) -> Moment { Moment(date: Date(), got: WGot(feed: Self.sample, at: Date())) }
    func snapshot(for c: C, in context: Context) async -> Moment {
        let m = await moment(c, context)
        return m.got.feed == nil && context.isPreview ? placeholder(in: context) : m       // the picture in the gallery is never empty
    }
    func timeline(for c: C, in context: Context) async -> Timeline<Moment> {
        let m = await moment(c, context), now = m.date
        // if iOS or the line keeps the next prices back, the widget itself says how old these are
        let later = [36, 60, 120, 240, 480, 1440].map { min -> Moment in var x = m; x.date = now.addingTimeInterval(Double(min) * 60); return x }
        return Timeline(entries: [m] + later, policy: .after(now.addingTimeInterval(m.got.trouble == nil ? 15 * 60 : 5 * 60)))
    }
    private func moment(_ c: C, _ context: Context) async -> Moment {
        let u = UserDefaults.standard, q = c.question(kind), slot = "\(kind.rawValue).\(context.family.rawValue).\(q)"
        func just(_ key: String) -> Bool { Date().timeIntervalSince1970 - u.double(forKey: key) < 8 }
        let got = await WidgetPi.ask(q, within: just("again") ? 2 : just("turned") ? 600 : 50)          // refresh was tapped: nothing kept will do. A page was turned: at once, with the prices that are here
        return Moment(date: Date(), got: got, style: WStyle(got.feed?.look, ground: c.ground.value, colors: c.colors.value, order: c.ordered), page: u.integer(forKey: "page." + slot), slot: slot)
    }

    /// Only for the moment before the first answer; iOS shows it as grey shapes.
    static var sample: WFeed {
        let c = (0..<24).map { i in let a = 700 - i * 22 + (i % 3) * 60, b = a - 40 + (i % 4) * 25; return [a, min(a, b) - 40, max(a, b) + 40, b] }
        let rows = [("BTC", "Bitcoin"), ("ETH", "Ethereum"), ("SOL", "Solana"), ("BNB", "BNB"), ("XRP", "XRP"), ("LINK", "Chainlink")].enumerated().map { i, x in
            WRow(k: "binance:spot:\(x.0)USDT", s: x.0, n: x.1, g: "Crypto", p: 100, d: 2.5 - Double(i), lo: 95, hi: 102, c: c)
        }
        return WFeed(title: "Watchlist", rows: rows, light: true, crash: "quiet", days: [WDay(name: "Today", up: 20, dn: 20, no: 60, lo: 95, hi: 105)], above: 105, below: 95, buys: [], top: rows.enumerated().map { WCoin(s: $1.s, k: $1.k, place: $0 + 1, p: 100, d: $1.d, up: 50) }, n: 200)
    }
}

struct Face: View {
    let m: Moment, kind: WKind
    @Environment(\.widgetFamily) private var family
    private var fam: WFam {
        switch family { case .systemSmall: .small; case .systemMedium: .medium; case .accessoryCircular: .circle; case .accessoryRectangular: .rect; case .accessoryInline: .inline; default: .large }
    }
    /// Where a tap goes that hits no coin. A small widget has only this one on some versions of iOS.
    private var home: URL {
        switch kind { case .coin: m.got.feed?.rows?.first.map { WLink.coin($0.k) } ?? WLink.page("mkt"); case .btc: WLink.page("home"); case .buys: WLink.page("scan"); default: WLink.page("mkt") }
    }
    var body: some View {
        WBoard(kind: kind, fam: fam, got: m.got, style: m.style, page: m.page, slot: m.slot, now: m.date)
            .environment(\.wTap) { t, label in
                switch t {
                case .turn(let slot, let page): AnyView(Button(intent: TurnPage(slot, page)) { label })
                case .again: AnyView(Button(intent: AskAgain()) { label })
                }
            }
            .widgetURL(home).containerBackground(for: .widget) { if fam == .circle { AccessoryWidgetBackground() } else { m.style.back } }
    }
}

private func board<C: Choice>(_ k: WKind, _ c: C.Type, _ f: [WidgetFamily]) -> some WidgetConfiguration {
    AppIntentConfiguration(kind: k.rawValue, intent: c, provider: Provider<C>(kind: k)) { Face(m: $0, kind: k) }
        .configurationDisplayName(k.title).description(k.say).supportedFamilies(f).contentMarginsDisabled()
}

struct WatchWidget: Widget { var body: some WidgetConfiguration { board(.watch, ListIntent.self, [.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular]) } }
struct HeatWidget: Widget { var body: some WidgetConfiguration { board(.heat, ListIntent.self, [.systemSmall, .systemMedium, .systemLarge]) } }
struct RangeWidget: Widget { var body: some WidgetConfiguration { board(.range, ListIntent.self, [.systemSmall, .systemMedium, .systemLarge]) } }
struct RaceWidget: Widget { var body: some WidgetConfiguration { board(.race, ListIntent.self, [.systemSmall, .systemMedium, .systemLarge]) } }
struct CoinWidget: Widget { var body: some WidgetConfiguration { board(.coin, CoinIntent.self, [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]) } }
struct BitcoinWidget: Widget { var body: some WidgetConfiguration { board(.btc, PlainIntent.self, [.systemSmall, .systemMedium, .systemLarge]) } }
struct BuysWidget: Widget { var body: some WidgetConfiguration { board(.buys, PlainIntent.self, [.systemMedium, .systemLarge]) } }
