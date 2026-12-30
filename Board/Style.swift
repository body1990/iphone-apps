import SwiftUI
import WidgetKit

/// The colours of the widgets. `flat`: iOS paints everything in one colour (tinted home screen), so only strength is left to tell things apart.
struct WStyle {
    var ground = "black", colors = "green", order = "mine", flat = false

    init(_ look: WLook? = nil, ground: String? = nil, colors: String? = nil, order: String? = nil) {
        self.ground = ground ?? look?.ground ?? "black"; self.colors = colors ?? look?.colors ?? "green"; self.order = order ?? look?.order ?? "mine"
    }
    private var light: Bool { ground == "light" && !flat }
    private func c(_ v: UInt32, _ l: UInt32? = nil) -> Color {
        let x = light ? l ?? v : v
        return Color(.sRGB, red: Double(x >> 16 & 255) / 255, green: Double(x >> 8 & 255) / 255, blue: Double(x & 255) / 255)
    }
    var back: LinearGradient {
        let two: [Color] = switch ground {
        case "graphite": [c(0x23272F), c(0x16191F)]
        case "navy": [c(0x12234A), c(0x081128)]
        case "light": [c(0xFFFFFF), c(0xF1F4F8)]
        default: [c(0x0E121A), c(0x07090D)]
        }
        return LinearGradient(colors: two, startPoint: .top, endPoint: .bottom)
    }
    var ink: Color { flat ? .white : c(0xEEF1F5, 0x10151D) }
    var gray: Color { flat ? .white.opacity(0.7) : c(0xA3AEBD, 0x55606E) }
    var dim: Color { flat ? .white.opacity(0.55) : c(0x8792A3, 0x667180) }
    var panel: Color { flat ? .white.opacity(0.14) : ground == "navy" ? c(0x223563) : c(0x242C38, 0xE3E8EF) }
    var accent: Color { flat ? .white : c(0xF7931A, 0xB85F00) }
    var up: Color { flat ? .white : colors == "blue" ? c(0x4DA3FF, 0x0B63C5) : colors == "grey" ? c(0xEEF1F5, 0x10151D) : c(0x1FCB8B, 0x0A7F55) }
    var down: Color { flat ? .white.opacity(0.55) : colors == "blue" ? c(0xFF9F45, 0xA85500) : colors == "grey" ? c(0x8792A3, 0x7A8593) : c(0xFF5C70, 0xC22840) }
    func tone(_ d: Double) -> Color { d > 0 ? up : d < 0 ? down : gray }

    /// A tile of the heat map: the bigger the move, the stronger the colour. White text stays readable on all of them.
    func heat(_ d: Double) -> Color {
        let s = d == 0 ? 0 : min(1, 0.3 + abs(d) / 4.5)
        if flat { return .white.opacity(d > 0 ? 0.12 + 0.3 * s : 0.06 + 0.1 * s) }
        let none: (Double, Double, Double) = (48, 58, 73)
        let full: (Double, Double, Double) = switch (colors, d > 0) {
        case ("blue", true): (20, 98, 190)
        case ("blue", false): (170, 84, 10)
        case ("grey", true): (104, 118, 140)
        case ("grey", false): (30, 35, 44)
        case (_, true): (10, 127, 85)
        default: (179, 37, 60)
        }
        func m(_ a: Double, _ b: Double) -> Double { (a + (b - a) * s) / 255 }
        return Color(.sRGB, red: m(none.0, full.0), green: m(none.1, full.1), blue: m(none.2, full.2))
    }
    func disc(_ s: String) -> Color {
        if flat { return .white.opacity(0.2) }
        let name = s.replacingOccurrences(of: ".P", with: "")
        let known: [String: UInt32] = ["ETH": 0x627EEA, "BTC": 0xF7931A, "SOL": 0x14B98B, "HYPE": 0x2BA79B, "QNT": 0x5B6472, "BNB": 0xC99400, "XRP": 0x4A5568, "DOGE": 0xB59A30, "ADA": 0x2A5ADA, "LINK": 0x2A5ADA, "AVAX": 0xD9363E, "TRX": 0xD9363E,
                                       "Au/Ag": 0x7C8698, "USDJPY": 0xC2410C, "GOLD": 0xB58A20, "XAU": 0xB58A20, "SILVER": 0x7C8698, "XAG": 0x7C8698, "SLV": 0x5C7FA3, "NVDA": 0x5E9500, "INTC": 0x0068B5, "SKHY": 0xD9480F, "SPCX": 0x3B5BDB, "AMD": 0xC92A2A,
                                       "BE": 0x2F9E44, "ARM": 0x0B7285, "ANT": 0xB8643C, "VIX": 0x7048E8, "GOOGL": 0x3367D6, "STRN": 0x6741D9]
        let rest: [UInt32] = [0x4A5568, 0x3B5BDB, 0x0B7285, 0x7048E8, 0xB8643C, 0x2F9E44, 0x9C3D6E]
        let v = known[name] ?? rest[name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % rest.count]
        return Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
    func hue(_ i: Int) -> Color {
        if flat { return .white.opacity([1, 0.85, 0.7, 0.6, 0.5, 0.42, 0.36][i % 7]) }
        return [c(0x5AA9FF, 0x1565C0), c(0xF7931A, 0xB85F00), c(0xC792FF, 0x7B3FC4), c(0x35D6C0, 0x00796B), c(0xFF8CC6, 0xC2267E), c(0xFFD84D, 0x8A6A00), c(0xB5EA52, 0x4E7A00)][i % 7]
    }
    func sorted(_ r: [WRow]) -> [WRow] {
        order == "moves" ? r.sorted { abs($0.d) > abs($1.d) } : order == "best" ? r.sorted { $0.d > $1.d } : r
    }
}

enum WFam: String { case small, medium, large, circle, rect, inline }

/// What a tap on an arrow does. The widgets fill this in; the pictures in the app show the arrows only.
enum WTap { case turn(String, Int), again }
private struct WTapKey: EnvironmentKey { static let defaultValue: (WTap, AnyView) -> AnyView = { $1 } }
extension EnvironmentValues { var wTap: (WTap, AnyView) -> AnyView { get { self[WTapKey.self] } set { self[WTapKey.self] = newValue } } }

/// One day in 24 candles.
struct WCandles: View {
    let c: [[Int]], style: WStyle
    var body: some View {
        Canvas { g, size in
            let b = c.filter { $0.count == 4 }
            guard !b.isEmpty else { return }
            let step = size.width / CGFloat(max(24, b.count)), start = size.width - step * CGFloat(b.count), wide = max(1.6, step * 0.62)
            func y(_ v: Int) -> CGFloat { 1 + CGFloat(v) / 1000 * (size.height - 2) }
            for up in [true, false] {
                var thin = Path(), thick = Path()
                for (i, x) in b.enumerated() where (x[3] <= x[0]) == up {
                    let m = start + step * (CGFloat(i) + 0.5), top = y(min(x[0], x[3])), low = y(max(x[0], x[3]))
                    thin.move(to: CGPoint(x: m, y: y(x[1]))); thin.addLine(to: CGPoint(x: m, y: y(x[2])))
                    thick.addRect(CGRect(x: m - wide / 2, y: top, width: wide, height: max(1.2, low - top)))
                }
                let col = up ? style.up : style.down
                g.stroke(thin, with: .color(col), lineWidth: max(0.8, wide * 0.22)); g.fill(thick, with: .color(col))
            }
        }
        .accessibilityHidden(true)
    }
}

struct WDisc: View {
    let s: String, style: WStyle; var size: CGFloat = 32
    var body: some View {
        Text(String(s.prefix(1))).font(.system(size: size * 0.46, weight: .bold, design: .rounded)).foregroundStyle(.white)
            .frame(width: size, height: size).background(style.disc(s), in: Circle()).accessibilityHidden(true)
    }
}

/// The title line: what it is, how old, one page back and forth, ask again.
struct WHead: View {
    let title: String, style: WStyle, fam: WFam
    var old: String?, slot = "", page = 0, pages = 1
    @Environment(\.wTap) private var tap
    private func key(_ symbol: String, _ say: String, _ t: WTap) -> some View {
        tap(t, AnyView(Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(style.gray).frame(width: 30, height: 28).contentShape(Rectangle()).accessibilityLabel(say))).buttonStyle(.plain)
    }
    var body: some View {
        HStack(spacing: 0) {
            Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(style.ink).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 4)
            if let old { Text(old).font(.system(size: 11, weight: .medium)).foregroundStyle(style.accent).lineLimit(1).minimumScaleFactor(0.7) }
            if pages > 1 {
                if fam != .small { key("chevron.left", "Page back", .turn(slot, (page + pages - 1) % pages)) }
                key("chevron.right", "Next page", .turn(slot, (page + 1) % pages))
            }
            if fam != .small { key("arrow.clockwise", "Refresh", .again) }
        }
        .frame(height: 24).padding(.trailing, fam == .small && pages < 2 ? 0 : -8)
    }
}

/// When there is nothing to show: the reason and what to do, in plain words.
struct WEmpty: View {
    let got: WGot, style: WStyle
    private var words: (String, String, String) {
        switch got.trouble {
        case .update: ("arrow.down.circle", "Update the BTC site", "It does not know the widgets yet.")
        case .address: ("questionmark.circle", "Open the app once", "The address of the Pi is missing.")
        case .line: ("wifi.slash", "No connection to the Pi", "I try again by myself.")
        case nil: ("list.bullet", "The list is empty", "Add coins in the app, under Markets.")
        }
    }
    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: words.0).font(.system(size: 22, weight: .medium)).foregroundStyle(style.accent)
            Text(words.1).font(.system(size: 14, weight: .bold)).foregroundStyle(style.ink)
            Text(words.2).font(.system(size: 12)).foregroundStyle(style.gray)
        }
        .multilineTextAlignment(.center).minimumScaleFactor(0.8).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
