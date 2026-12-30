import SwiftUI

// What the Pi at home says about every device, and how to tell it something. Used by the app My Home and by its widgets.

struct HRing: Codable, Hashable { var on: Bool, hue: Int, sat: Int, bright: Int }
struct HLight: Codable, Hashable {
    var name: String, on: Bool? = nil, bright: Int? = nil, temp: Int? = nil, main: Bool? = nil, ring: HRing? = nil, error: String? = nil
    /// Lights without a coloured ring have only one switch.
    var lit: Bool { main ?? on ?? false }
}
/// An app on the TV. Which ones there are, only the Pi at home knows; it also sends the symbol and a short name for the widgets.
struct HApp: Codable, Hashable, Identifiable {
    var id: String, name: String, sym: String? = nil, short: String? = nil
    var symbol: String { sym ?? (id.hasPrefix("youtube") ? "play.rectangle.fill" : "app.fill") }
    var label: String { short ?? name }
}
struct HTV: Codable, Hashable { var on: Bool? = nil, paired: Bool? = nil, volume: Int? = nil, muted: Bool? = nil, apps: [HApp]? = nil, keys: [HApp]? = nil
    /// The apps with a button on the widgets, also while the TV is off. YouTube comes first.
    var buttons: [HApp] { let a = keys ?? apps ?? [HApp(id: "youtube.leanback.v4", name: "YouTube")]; return a.filter { $0.id.hasPrefix("youtube") } + a.filter { !$0.id.hasPrefix("youtube") } }
}
struct HProgram: Codable, Hashable, Identifiable { var key: String, name: String; var id: String { key } }
struct HDish: Codable, Hashable {
    var state: String, text: String? = nil, name: String? = nil, door: Bool? = nil, remote: Bool? = nil
    var program: String? = nil, end: Double? = nil, begin: Double? = nil, progress: Double? = nil, programs: [HProgram]? = nil
    var link: String? = nil, code: String? = nil
}
struct HDryer: Codable, Hashable {
    var state: String, power: String? = nil, on: Bool? = nil, run: String? = nil, running: Bool? = nil
    var remain: String? = nil, mins: Int? = nil, percent: Int? = nil, job: String? = nil
    var program: String? = nil, dry: String? = nil, wrinkle: Bool? = nil, kidslock: Bool? = nil, energy_wh: Int? = nil, remote: Bool? = nil
    var buzzer: String? = nil, tank: Bool? = nil, melody: String? = nil, watts: Int? = nil, drumlight: Bool? = nil
    /// Estimated level of the water tank, empty until the Pi has learned it; when the programme ends.
    var water: Int? = nil, end: Double? = nil
}
struct HPi: Codable, Hashable, Identifiable {
    var name: String, on: Bool, up: Int? = nil, load: Double? = nil, temp: Int? = nil, mem: Int? = nil, disk: Int? = nil, weak: Bool? = nil, control: Bool? = nil, hole: Bool? = nil
    var id: String { name }
}
struct HFeed: Codable, Hashable { var at: Double, armed: [String]? = nil, lights: [HLight], tv: HTV, dish: HDish, dryer: HDryer? = nil, pis: [HPi] }

struct HGot { var feed: HFeed? = nil, at = Date.distantPast, trouble: String? = nil }

enum House {
    private static let net: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil; c.httpShouldSetCookies = false; c.timeoutIntervalForRequest = 12; c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()
    private static var file: URL { URL.cachesDirectory.appending(path: "house.json") }

    /// The last good answer. It is there at once when the app or a widget starts.
    static func kept() -> HGot {
        guard let d = try? Data(contentsOf: file), let f = try? JSONDecoder().decode(HFeed.self, from: d) else { return HGot() }
        return HGot(feed: f, at: (try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date) ?? .distantPast)
    }
    static func ask(_ how: String = "") async -> HGot {
        var old = kept()
        guard let u = URL(string: "/api/home" + how, relativeTo: Home.url) else { old.trouble = "The address of the Pi is missing"; return old }
        guard let (d, a) = try? await net.data(from: u), (a as? HTTPURLResponse)?.statusCode == 200, let f = try? JSONDecoder().decode(HFeed.self, from: d) else { old.trouble = "No connection. Is Tailscale on?"; return old }
        try? d.write(to: file, options: .atomic)
        return HGot(feed: f, at: Date())
    }

    struct Reply { var ok: Bool, say: String, data = Data() }
    /// Tells the Pi something, for example "light/0/set?main=1".
    static func send(_ path: String, _ body: [String: Any]? = nil) async -> Reply {
        guard let u = URL(string: "/api/" + path, relativeTo: Home.url) else { return Reply(ok: false, say: "The address of the Pi is missing") }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("1", forHTTPHeaderField: "X-TV")
        if let body { r.httpBody = try? JSONSerialization.data(withJSONObject: body); r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        guard let (d, a) = try? await net.data(for: r), let code = (a as? HTTPURLResponse)?.statusCode else { return Reply(ok: false, say: "No connection. Is Tailscale on?") }
        let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any]
        return code == 200 ? Reply(ok: true, say: j?["msg"] as? String ?? "", data: d) : Reply(ok: false, say: j?["error"] as? String ?? "That did not work", data: d)
    }
}

/// Settings of the light that fit a moment.
struct HMood: Identifiable {
    var id: String, symbol: String, set: String
    static let all = [
        HMood(id: "Reading", symbol: "book.fill", set: "main=1&bright=100&temp=55&ring=0"),
        HMood(id: "Evening", symbol: "sunset.fill", set: "main=1&bright=30&temp=5&ring=1&hue=30&sat=90&glow=40"),
        HMood(id: "Movie", symbol: "film.fill", set: "main=0&ring=1&hue=240&sat=100&glow=30"),
        HMood(id: "Relax", symbol: "leaf.fill", set: "main=0&ring=1&hue=28&sat=100&glow=60"),
        HMood(id: "Fresh", symbol: "sun.max.fill", set: "main=1&bright=100&temp=90&ring=1&hue=190&sat=60&glow=100"),
        HMood(id: "Night", symbol: "moon.stars.fill", set: "main=0&ring=1&hue=12&sat=100&glow=4"),
    ]
}
/// The six colours under the slider.
let hSwatches: [(name: String, hue: Int)] = [("Red", 0), ("Orange", 30), ("Yellow", 56), ("Green", 120), ("Blue", 240), ("Purple", 280)]

enum HText {
    static func left(_ end: Double, _ now: Date) -> String {
        let m = max(0, Int((end - now.timeIntervalSince1970) / 60 + 0.5))
        return m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min"
    }
    static func up(_ s: Int) -> String { s >= 172_800 ? "\(s / 86400) days" : s >= 7200 ? "\(s / 3600) hours" : "\(max(1, s / 60)) min" }
    static func age(_ at: Date, _ now: Date) -> String? { let m = Int(now.timeIntervalSince(at) / 60); return m < 40 ? nil : m < 120 ? "\(m) min old" : "\(m / 60) h old" }
    static func dish(_ d: HDish, _ now: Date) -> String {
        switch d.state {
        case "setup": "Not connected yet"
        case "waiting": "Waiting for your permission"
        case "locked": "Switch Tailscale on"
        case "none": "Not found"
        case "offline": "Not reachable"
        case "off": "Off"
        case "ready": d.door == true ? "On, door open" : "On"
        case "run": d.end.map { left($0, now) + " left" } ?? "Running"
        case "later": d.begin.map { "Starts in " + left($0, now) } ?? "Starts later"
        case "pause": "Paused"
        case "done": "Finished"
        case "help": "Needs you"
        case "stopping": "Stopping"
        default: "Unknown"
        }
    }
    /// Minutes that the dryer still needs. Counts down by itself between two answers.
    static func minutes(_ d: HDryer, _ now: Date) -> Int? { d.end.map { max(0, Int(($0 - now.timeIntervalSince1970) / 60 + 0.5)) } ?? d.mins }
    static func dryer(_ d: HDryer, _ now: Date = Date()) -> String {
        switch d.state {
        case "offline": return "Not reachable"
        case "ok":
            if d.on != true && d.running != true { return d.job == "Finish" ? "Finished" : "Off" }
            switch d.run {
            case "pause": return "Paused"
            case "active": if let m = minutes(d, now) { return (m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min") + " left" }; return "Running"
            default: return "On, ready"
            }
        default: return "Unknown"
        }
    }
}

enum HColor {
    static func hex(_ v: UInt32) -> Color { Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
    static let ink = hex(0xF2EDE1), dim = hex(0xA9BEB7), amber = hex(0xF5B64C), dark = hex(0x1D1503), card = hex(0x173530), well = hex(0x0F2724), line = hex(0x28504A), ground = hex(0x0E211E)
    static let back = LinearGradient(colors: [hex(0x143029), hex(0x0B1B19)], startPoint: .top, endPoint: .bottom)
    static func ring(_ r: HRing) -> Color { Color(hue: Double(r.hue % 360) / 360, saturation: Double(r.sat) / 100, brightness: 1) }
    /// Dark letters on bright colours, white ones on blue and purple.
    static func on(_ r: HRing) -> Color { (r.hue > 215 && r.hue < 335 || r.hue < 12 || r.hue >= 345) && r.sat > 45 ? .white : dark }
    /// From warm to cool, 0 to 100.
    static func white(_ t: Int) -> Color {
        let a = (255.0, 171.0, 74.0), m = (255.0, 243.0, 220.0), z = (185.0, 220.0, 255.0)
        let (f, g, p) = t < 55 ? (a, m, Double(t) / 55) : (m, z, Double(t - 55) / 45)
        return Color(.sRGB, red: (f.0 + (g.0 - f.0) * p) / 255, green: (f.1 + (g.1 - f.1) * p) / 255, blue: (f.2 + (g.2 - f.2) * p) / 255)
    }
}
