import ActivityKit
import SwiftUI

// The one answer of the site: what to do now, Bitcoin, eight coins, the night alarm, the running trades. For the start screen, the
// Cockpit, the alarm and the live trades.

struct NowHead: Codable, Hashable { var kind: String, t: String, b: String, ar: String? = nil, arB: String? = nil, page: String? = nil, go: String? = nil, k: String? = nil }
struct NowBtc: Codable, Hashable { var p: Double, d: Double, k: Double? = nil }
struct NowTile: Codable, Hashable, Identifiable { var s: String, k: String, p: Double, d: Double; var id: String { k } }
struct NowNight: Codable, Hashable { var on: Bool, rings: Bool? = nil, odds: String, n: Int? = nil, of: Int? = nil }
struct NowFilm: Codable, Hashable { var date: String, rang: Int, sold: Int, t: String? = nil, new: Bool? = nil }
/// A running trade, or one that was just sold. `line` goes from 0 (top) to 1000.
struct NowTrade: Codable, Hashable, Identifiable {
    var id: String, s: String, name: String, t: Double, sell: Double, px: Double, pct: Double, way: Int, text: String, line: [Int], yb: Int, ys: Int, end: String? = nil, endT: Double? = nil
    var over: Bool { !(end ?? "").isEmpty }
}
struct NowFeed: Codable {
    var at: Double, v: String? = nil, head: NowHead, btc: NowBtc, tiles: [NowTile]? = nil, night: NowNight, live: [NowTrade]? = nil, film: NowFilm? = nil, buys: Int? = nil, notes: [String]? = nil, bars: [[Double]]? = nil
}
struct NowGot { var feed: NowFeed? = nil, at = Date.distantPast, trouble: WGot.Trouble? = nil }

struct RingCoin: Codable, Hashable { var s: String, name: String, k: String, px: Double, drop: Double }
struct Ring: Codable, Hashable { var id: String, kind: String, t: Double, title: String, text: String, coins: [RingCoin]? = nil, n: Int? = nil }
struct NightNow: Codable { var at: Double, ring: Ring? = nil, live: [NowTrade]? = nil }
struct NightState: Codable {
    struct Test: Codable { var id: String, t: Double, heard: Double? = nil }
    var on: Bool, day: Bool, odds: String, canPush: Bool, auto: Double? = nil, phone: Double? = nil, test: Test? = nil, crash: Bool? = nil
}

extension WidgetPi {
    /// What was public before stays readable while the iPhone is locked; the trades are pretend money.
    static func now(lite: Bool = false, within: TimeInterval = 40) async -> NowGot {
        let path = "/api/now" + (lite ? "?lite=1" : ""), f = URL.cachesDirectory.appending(path: lite ? "now-lite" : "now")
        var old = NowGot()
        if let d = try? Data(contentsOf: f), let feed = try? JSONDecoder().decode(NowFeed.self, from: d) {
            old.feed = feed; old.at = (try? FileManager.default.attributesOfItem(atPath: f.path)[.modificationDate] as? Date) ?? .distantPast
            if Date().timeIntervalSince(old.at) < within { return old }
        }
        let (d, trouble) = await raw(path)
        guard let d else { old.trouble = trouble; return old }
        guard let feed = try? JSONDecoder().decode(NowFeed.self, from: d) else { old.trouble = .update; return old }
        try? d.write(to: f, options: .atomic)
        return NowGot(feed: feed, at: Date())
    }
    static func kept() -> NowFeed? { (try? Data(contentsOf: URL.cachesDirectory.appending(path: "now"))).flatMap { try? JSONDecoder().decode(NowFeed.self, from: $0) } }
    static func get<T: Decodable>(_ path: String, _ t: T.Type) async -> T? { await raw(path).0.flatMap { try? JSONDecoder().decode(t, from: $0) } }
    @discardableResult static func night(_ what: [String: Any]) async -> NightState? {
        guard let b = try? JSONSerialization.data(withJSONObject: what) else { return nil }
        return await raw("/api/night", b).0.flatMap { try? JSONDecoder().decode(NightState.self, from: $0) }
    }
}

/// The colours of 2.0, as on the drawn screens.
enum Hue {
    static func c(_ v: UInt32) -> Color { Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
    static let ground = c(0x07090D), card = c(0x121A26), card2 = c(0x1C2737), rim = c(0x263246), ink = c(0xF3F6FB), soft = c(0xC3CDDB), mute = c(0x94A2B7), orange = c(0xF7931A), up = c(0x35DDA0), down = c(0xFF6B7E), green = c(0x19C784)
    static func tone(_ v: Double) -> Color { v > 0 ? up : v < 0 ? down : ink }
    /// A tile: dark when nothing happens, full red or green at 8%.
    static func tile(_ v: Double) -> Color {
        let k = min(1, abs(v) / 8), a = (26.0, 35.0, 48.0), b = v < 0 ? (190.0, 24.0, 52.0) : (6.0, 128.0, 84.0)
        return Color(.sRGB, red: (a.0 + (b.0 - a.0) * k) / 255, green: (a.1 + (b.1 - a.1) * k) / 255, blue: (a.2 + (b.2 - a.2) * k) / 255)
    }
    static let coins: [String: UInt32] = ["SOL": 0x7C55F5, "XRP": 0x4A6079, "DOGE": 0xA98524, "LINK": 0x2F63E6, "ETH": 0x5F78CF, "BTC": 0xF7931A]
    static func coin(_ s: String) -> Color { c(coins[s] ?? 0x46566E) }
}

struct CoinDisc: View {
    let s: String; var size: CGFloat = 36
    var body: some View {
        Text(s.prefix(4)).font(.system(size: size * (s.count > 3 ? 0.27 : 0.32), weight: .bold)).foregroundStyle(.white).minimumScaleFactor(0.6).lineLimit(1).padding(.horizontal, 2)
            .frame(width: size, height: size).background(Hue.coin(s), in: Circle()).accessibilityHidden(true)
    }
}

/// The price since the buy, with the two prices that matter.
struct TradeLine: View {
    let line: [Int], yb: Int, ys: Int
    var body: some View {
        Canvas { g, size in
            func y(_ v: Int) -> CGFloat { 15 + CGFloat(v) / 1000 * (size.height - 24) }          // room for the word "sell" over its line
            func dash(_ v: Int, _ c: Color, _ word: String, _ above: Bool) {
                var p = Path(); p.move(to: CGPoint(x: 0, y: y(v))); p.addLine(to: CGPoint(x: size.width, y: y(v)))
                g.stroke(p, with: .color(c), style: StrokeStyle(lineWidth: 1.3, dash: [4, 4]))
                g.draw(Text(word).font(.system(size: 11, weight: .semibold)).foregroundStyle(c), at: CGPoint(x: 1, y: y(v) + (above ? -8 : 8)), anchor: .leading)
            }
            dash(ys, Hue.up, "sell", true); dash(yb, Hue.c(0xFFB45C), "buy", y(yb) > size.height - 16)
            guard line.count > 1 else { return }
            var p = Path()
            for (i, v) in line.enumerated() { let q = CGPoint(x: (size.width - 8) * CGFloat(i) / CGFloat(line.count - 1), y: y(v)); i == 0 ? p.move(to: q) : p.addLine(to: q) }
            g.stroke(p, with: .color(Hue.ink), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            let e = CGPoint(x: size.width - 8, y: y(line[line.count - 1])); g.fill(Path(ellipseIn: CGRect(x: e.x - 4, y: e.y - 4, width: 8, height: 8)), with: .color(Hue.ink))
        }
        .accessibilityHidden(true)
    }
}

/// The card of a trade: on the Lock Screen and on the start screen. A sold one says what it made.
struct TradeCard: View {
    let t: NowTrade; var old = false, at = Date()
    private var since: String { Date(timeIntervalSince1970: t.t).formatted(date: .omitted, time: .shortened) }
    var body: some View {
        if t.over {
            HStack(spacing: 11) {
                CoinDisc(s: t.s)
                VStack(alignment: .leading, spacing: 2) { Text("\(t.name), sold").font(.system(size: 16, weight: .semibold)); Text(t.text.replacingOccurrences(of: "sold after ", with: "")).font(.system(size: 13)).foregroundStyle(Hue.mute) }
                Spacer(minLength: 6)
                Text(WText.change(t.pct, 1)).font(.system(size: 21, weight: .bold)).foregroundStyle(Hue.tone(t.pct)).monospacedDigit()
            }
            .foregroundStyle(Hue.ink).lineLimit(1).minimumScaleFactor(0.8).accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 11) {
                    CoinDisc(s: t.s)
                    VStack(alignment: .leading, spacing: 1) { Text(t.name).font(.system(size: 16, weight: .semibold)); Text(old ? "price of \(at.formatted(date: .omitted, time: .shortened))" : "bought at \(since)").font(.system(size: 13)).foregroundStyle(old ? Hue.c(0xFFC27A) : Hue.mute) }
                    Spacer(minLength: 6)
                    Text(WText.change(t.pct, 1)).font(.system(size: 26, weight: .bold)).foregroundStyle(Hue.tone(t.pct)).monospacedDigit()
                }
                TradeLine(line: t.line, yb: t.yb, ys: t.ys).frame(minHeight: 44, maxHeight: 66)
                WayBar(way: t.way)
                HStack { Text(t.text); Spacer(minLength: 4); Text(WText.price(t.sell)).monospacedDigit() }.font(.system(size: 13)).foregroundStyle(Hue.soft)
            }
            .foregroundStyle(Hue.ink).lineLimit(1).minimumScaleFactor(0.8).accessibilityElement(children: .combine)
        }
    }
}
struct WayBar: View {
    let way: Int
    var body: some View { GeometryReader { g in Capsule().fill(Hue.c(0x2A364A)).overlay(alignment: .leading) { Capsule().fill(Hue.green).frame(width: g.size.width * CGFloat(max(0, min(100, way))) / 100) } }.frame(height: 6) }
}

/// What the Lock Screen, the Dynamic Island and the Watch show of a running trade.
struct TradeAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable { var trade: NowTrade, at: Date }
    var id: String
}
