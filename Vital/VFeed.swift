import CryptoKit
import Foundation

// What the Pi at home gives the widgets, and how they ask for it. Used by the widgets, and by the app for its pictures of them.

struct VNight: Codable, Hashable { var day: String, hours: Double, segs: [[Double]] }
struct VAge: Codable, Hashable { var age: Double, diff: Double }
struct VReady: Codable, Hashable {
    var value: Int, key: String, sport: String?
    var word: String { ["hard": "Go for it", "moderate": "Normal", "easy": "Only easy", "rest": "Rest"][key] ?? "Today" }
}
struct VBed: Codable, Hashable { var up: Double, off: Double }
struct VCamp: Codable, Hashable { var gain: Double, title: String }
struct VPill: Codable, Hashable, Identifiable {
    var med: Int, time: String, name: String, state: String
    var id: String { "\(med) \(time)" }
    var done: Bool { state == "taken" }
    enum CodingKeys: String, CodingKey { case med = "id", time, name, state }
}
struct VFeed: Codable, Hashable {
    var day: String, score: Double? = nil, exact: Double? = nil, hist: [[Double?]] = [], camp: VCamp? = nil
    var hr: [[Double]] = [], steps: [Double] = [], total: Double = 0, goal: Double = 8000, sport: [[Double]] = []
    var night: VNight? = nil, rhr: Double? = nil, hrv: Double? = nil, vo2: Double? = nil, vo2goal: Double? = nil, kg: Double? = nil, resp: Double? = nil
    var age: VAge? = nil, ready: VReady? = nil, bed: VBed? = nil, meds: [VPill] = [], synced: Double? = nil
    /// Chosen on the page "Widgets": "dark", "light", or nothing = dark at night and when the iPhone is dark
    var look: String? = nil

    /// Yesterday's pulse and steps are no part of today.
    func today(_ now: Date) -> Bool { day == VDay.name(now) }
    /// Heartbeats since midnight: the measured pulse, and between two measurements the resting pulse and a bit.
    func beats(_ now: Date) -> Double? {
        guard today(now), let rest = rhr else { return nil }
        let m = Int(VDay.hour(now) * 60)
        var v = [Double](repeating: 0, count: max(m, 1))
        for q in hr where q.count > 1 { let a = Int(q[0]); if a < m { for i in a..<min(m, a + 5) { v[i] = q[1] } } }
        return v.reduce(0) { $0 + ($1 > 0 ? $1 : rest * 1.12) }
    }
}

enum VDay {
    private static let cal = Calendar(identifier: .gregorian)
    static func name(_ d: Date) -> String { let c = cal.dateComponents([.year, .month, .day], from: d); return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0) }
    /// From 20:00 to 7:00 the widgets are dark by themselves.
    static func night(_ d: Date) -> Bool { let h = cal.component(.hour, from: d); return h >= 20 || h < 7 }
    static func turn(after d: Date) -> Date? { [7, 20].compactMap { cal.nextDate(after: d, matching: DateComponents(hour: $0, minute: 0), matchingPolicy: .nextTime) }.min() }
    static func hour(_ d: Date) -> Double { let c = cal.dateComponents([.hour, .minute], from: d); return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60 }
}

struct VGot { var feed: VFeed? = nil, at = Date.distantPast, code: String? = nil, trouble: String? = nil }

/// The widgets are a program of their own, without the sign-in of the app. They sign every question with a key that is made here and never leaves
/// this iPhone. The Pi answers once somebody has tapped "Allow" for it in the app.
actor VHome {
    static let shared = VHome()
    private var running: Task<VGot, Never>?, last: (VGot, Date)?
    private let net: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil; c.httpShouldSetCookies = false; c.timeoutIntervalForRequest = 14; c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()
    private static let dir: URL = {
        var u = URL.applicationSupportDirectory.appending(path: "widgets")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true; try? u.setResourceValues(v)
        return u
    }()
    private static let kept = dir.appending(path: "feed.json"), secret = dir.appending(path: "key")
    private let key: P256.Signing.PrivateKey = {
        if let d = try? Data(contentsOf: VHome.secret), let k = try? P256.Signing.PrivateKey(rawRepresentation: d) { return k }
        let k = P256.Signing.PrivateKey()
        try? k.rawRepresentation.write(to: VHome.secret, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return k
    }()

    /// The last good answer, there at once and also without a connection.
    static func old() -> VGot {
        guard let d = try? Data(contentsOf: kept), let f = try? JSONDecoder().decode(VFeed.self, from: d) else { return VGot() }
        return VGot(feed: f, at: (try? FileManager.default.attributesOfItem(atPath: kept.path)[.modificationDate] as? Date) ?? .distantPast)
    }

    private func signed(_ method: String, _ path: String, _ body: Data?) -> URLRequest? {
        guard let u = URL(string: path, relativeTo: Home.url) else { return nil }
        let t = Int(Date().timeIntervalSince1970), text = "\(method) \(path)\n\(t)\n" + Hash.hex(SHA256.hash(data: body ?? Data()))
        guard let s = try? key.signature(for: Data(text.utf8)) else { return nil }
        func plain(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
        var r = URLRequest(url: u); r.httpMethod = method; r.httpBody = body
        r.setValue("\(plain(key.publicKey.x963Representation)).\(t).\(plain(s.rawRepresentation))", forHTTPHeaderField: "X-MH-Widget")
        if method == "POST" { r.setValue("1", forHTTPHeaderField: "X-MH"); r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        return r
    }

    /// Many widgets wake up together: one question is enough for all of them.
    func ask() async -> VGot {
        if let (g, d) = last, Date().timeIntervalSince(d) < 4, g.trouble == nil { return g }
        if let r = running { return await r.value }
        let t = Task { await self.fetch() }
        running = t; let g = await t.value
        if running == t { running = nil; last = (g, Date()) }                                   // else a medicine was ticked meanwhile: this answer is old
        return g
    }

    private func fetch() async -> VGot {
        var old = Self.old()
        guard let r = signed("GET", "/api/widget?d=" + VDay.name(Date()), nil) else { old.trouble = "The address of the Pi is missing"; return old }
        guard let (d, a) = try? await net.data(for: r), let code = (a as? HTTPURLResponse)?.statusCode else { old.trouble = "No connection. Is Tailscale on?"; return old }
        guard code == 200 else { old.trouble = "The Pi did not answer"; return old }
        if let f = try? JSONDecoder().decode(VFeed.self, from: d) {
            try? d.write(to: Self.kept, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return VGot(feed: f, at: Date())
        }
        if let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let c = j["code"] as? String {
            try? FileManager.default.removeItem(at: Self.kept)                                 // not allowed (any more): nothing stays here
            return VGot(code: c)
        }
        old.trouble = "The Pi did not answer"; return old
    }

    /// Ticks a medicine from the home screen.
    func taken(_ id: Int, _ day: String, _ time: String) async -> Bool {
        let b = try? JSONSerialization.data(withJSONObject: ["id": id, "day": day, "time": time, "state": "taken", "at": Int(Date().timeIntervalSince1970)] as [String: Any])
        guard let b, let r = signed("POST", "/api/widget/take", b), let (_, a) = try? await net.data(for: r) else { return false }
        last = nil; running = nil
        return (a as? HTTPURLResponse)?.statusCode == 200
    }
}
