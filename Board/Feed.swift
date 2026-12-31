import SwiftUI

// What the widgets show and where it comes from. Used by the widgets and by the page "Widgets" in the app.

struct WRow: Codable, Hashable, Identifiable {
    var k: String, s: String, n: String             // market, short name, long name
    var g: String?                                  // the section of the list
    var p: Double, d: Double, lo: Double, hi: Double  // price, change in %, lowest and highest of 24 hours
    var c: [[Int]]                                  // 24 candles: open, high, low, close, 0 is the highest, 1000 the lowest
    var id: String { k }
}
struct WCoin: Codable, Hashable, Identifiable {
    var s: String, k: String, place: Int, p: Double, d: Double, up: Double
    var why: String?, won: Double?, loss: Double?
    var id: String { k }
}
struct WDay: Codable, Hashable { var name: String, up: Double, dn: Double, no: Double, lo: Double, hi: Double }
struct WLook: Codable, Hashable { var ground = "black", colors = "green", order = "mine" }
struct WList: Codable, Hashable { var name: String, secs: [String] }
struct WName: Codable, Hashable { var k: String, s: String, n: String }

/// One answer of the Pi. Every question fills other fields.
struct WFeed: Codable {
    var at: Double?, look: WLook?
    var title: String?, secs: [String]?, rows: [WRow]?
    var light: Bool?, crash: String?, mark: Double?, days: [WDay]?, above: Double?, below: Double?
    var buys: [WCoin]?, top: [WCoin]?, n: Int?
    var lists: [WList]?, cur: String?, coins: [WName]?
}
struct WFound: Codable { var ex: String, market: String?, sym: String, label: String, name: String?, venue: String? }

/// The last good answer, and what went wrong since then.
struct WGot {
    enum Trouble: String { case line, update, address }
    var feed: WFeed?, at = Date.distantPast, trouble: Trouble?
}

enum WidgetPi {
    private static let net: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpShouldSetCookies = false; c.urlCache = nil; c.timeoutIntervalForRequest = 20; c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()
    /// Public prices only, so they may lie here. The widget needs them while the iPhone is locked.
    private static func file(_ path: String) -> URL { URL.cachesDirectory.appending(path: "w-" + Hash.sha(path)) }

    static func raw(_ path: String, _ body: Data? = nil) async -> (Data?, WGot.Trouble?) {
        guard let home = Home.url, let url = URL(string: path, relativeTo: home) else { return (nil, .address) }
        var r = URLRequest(url: url), safe = home.scheme == "https"
        #if DEBUG
        safe = true
        #endif
        if safe, let key = Home.key { r.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") }
        r.setValue("BTC Terminal app", forHTTPHeaderField: "User-Agent")
        if let body { r.httpMethod = "POST"; r.httpBody = body; r.setValue("1", forHTTPHeaderField: "X-BTC"); r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        for turn in 0..<2 {
            if turn > 0 { try? await Task.sleep(for: .seconds(1)) }
            guard let (d, a) = try? await net.data(for: r), let a = a as? HTTPURLResponse, a.statusCode < 500 else { continue }
            return a.statusCode == 200 ? (d, nil) : (nil, .update)
        }
        return (nil, .line)
    }

    /// Asks the Pi. Without an answer the last good one comes back, with its age. `within`: so old may it be without asking again.
    static func ask(_ query: String, within: TimeInterval = 40) async -> WGot {
        let path = "/api/widget?" + query, f = file(path)
        var old = WGot()
        if let d = try? Data(contentsOf: f), let feed = try? JSONDecoder().decode(WFeed.self, from: d) {
            old.feed = feed; old.at = (try? FileManager.default.attributesOfItem(atPath: f.path)[.modificationDate] as? Date) ?? .distantPast
            if Date().timeIntervalSince(old.at) < within { return old }
        }
        let (d, trouble) = await raw(path)
        guard let d else { old.trouble = trouble; return old }
        guard let feed = try? JSONDecoder().decode(WFeed.self, from: d) else { old.trouble = .update; return old }
        try? d.write(to: f, options: .atomic)
        return WGot(feed: feed, at: Date())
    }
    static func search(_ text: String) async -> [WFound] {
        guard let d = await raw("/api/mkt/search?q=" + text.webSafe).0 else { return [] }
        return (try? JSONDecoder().decode([WFound].self, from: d)) ?? []
    }
    static func save(_ look: WLook) async -> Bool {
        guard let b = try? JSONEncoder().encode(["look": look]) else { return false }
        return await raw("/api/widget", b).0 != nil
    }
}

extension String {
    var webSafe: String { addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "" }
}

/// The addresses that open the app at the right place.
enum WLink {
    static func coin(_ k: String) -> URL { URL(string: "btcterminal://mkt?k=" + k.webSafe) ?? page("mkt") }
    static func page(_ p: String) -> URL { URL(string: "btcterminal://" + p)! }
    /// The place on the pages that such an address means. Only what is known: any website could call it.
    static func place(_ u: URL) -> String? {
        guard u.scheme == "btcterminal", let p = u.host(), ["home", "mkt", "scan", "path", "score", "news", "pf", "sq", "mg", "ss", "ev", "wb", "tw", "nf", "nl", "night", "film", "talk", "slide", "ask", "tm", "start"].contains(p) else { return nil }
        guard p == "mkt", let k = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "k" })?.value,
              k.wholeMatch(of: #/(binance|bitget|bybit|yahoo|calc):(spot|perp|):[A-Z0-9^=.\-]{1,30}/#) != nil else { return "#" + p }
        return "#mkt/" + k.webSafe
    }
}

enum WText {
    private static let us = Locale(identifier: "en_US")
    static func price(_ v: Double) -> String {
        let a = abs(v)
        if a >= 10000 { return v.formatted(.number.precision(.fractionLength(0)).locale(us)) }
        if a >= 1000 { return v.formatted(.number.precision(.fractionLength(1)).locale(us)) }
        if a >= 1 { return v.formatted(.number.precision(.fractionLength(2)).locale(us)) }
        return v.formatted(.number.precision(.significantDigits(1...4)).locale(us))
    }
    static func change(_ v: Double, _ digits: Int = 2) -> String {
        let s = abs(v).formatted(.number.precision(.fractionLength(digits)).locale(us)), zero = !s.contains { $0 != "0" && $0 != "." }
        return (zero ? "" : v > 0 ? "+" : "−") + s + "%"
    }
    /// Only when the prices are too old to count as "now".
    static func age(_ at: Date, _ now: Date) -> String? {
        let m = Int(now.timeIntervalSince(at) / 60)
        return m < 35 ? nil : m < 90 ? "\(m) min old" : m < 2880 ? "\(Int((Double(m) / 60).rounded())) h old" : "\(m / 1440) days old"
    }
}
