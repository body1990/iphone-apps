import SwiftUI
import WidgetKit

enum WKind: String, CaseIterable, Identifiable {
    case watch, heat, range, race, coin, btc, buys
    var id: String { rawValue }
    var title: String { switch self { case .watch: "Watchlist"; case .heat: "Heat Map"; case .range: "Day Range"; case .race: "Race"; case .coin: "One Coin"; case .btc: "Bitcoin Today"; case .buys: "Coins to Buy" } }
    var say: String {
        switch self {
        case .watch: "Your list with the candles of 24 hours."
        case .heat: "Who rises and who falls, at one look."
        case .range: "Where the price stands between the low and the high of 24 hours."
        case .race: "The coins against each other since yesterday."
        case .coin: "One coin that you choose."
        case .btc: "Price, light, crash alarm and the chances of the next days."
        case .buys: "What the scanner says right now, with what a loss cost."
        }
    }
    var fams: [WFam] { switch self { case .coin: [.small, .medium]; case .buys: [.medium, .large]; default: [.small, .medium, .large] } }
}

/// One widget, drawn from what the Pi said.
struct WBoard: View {
    let kind: WKind, fam: WFam, got: WGot
    var style = WStyle(), page = 0, slot = "", now = Date()
    @Environment(\.widgetRenderingMode) private var mode

    private var look: WStyle { var s = style; s.flat = s.flat || mode != .fullColor; return s }
    private var old: String? { WText.age(got.at, now) }

    var body: some View {
        switch fam {
        case .circle, .rect, .inline: WLock(kind: kind, fam: fam, got: got, style: look)
        default:
            main.padding(kind == .heat ? 9 : 14).frame(maxWidth: .infinity, maxHeight: .infinity).environment(\.colorScheme, style.ground == "light" ? .light : .dark)
        }
    }
    @ViewBuilder private var main: some View {
        let rows = got.feed?.rows ?? []
        switch kind {
        case .watch where !rows.isEmpty: WWatch(rows: look.sorted(rows), title: got.feed?.title ?? "Watchlist", fam: fam, style: look, page: page, slot: slot, old: old)
        case .heat where !rows.isEmpty: WHeat(rows: rows.sorted { abs($0.d) > abs($1.d) }, title: got.feed?.title ?? "Watchlist", fam: fam, style: look, page: page, slot: slot, old: old)
        case .range where !rows.isEmpty: WRange(rows: look.sorted(rows), title: got.feed?.title ?? "Watchlist", fam: fam, style: look, page: page, slot: slot, old: old)
        case .race where !rows.isEmpty: WRace(rows: rows, title: got.feed?.title ?? "Watchlist", fam: fam, style: look, page: page, slot: slot, old: old)
        case .coin where !rows.isEmpty: WOne(r: rows[0], fam: fam, style: look, old: old)
        case .btc where !rows.isEmpty: WBitcoin(r: rows[0], f: got.feed!, fam: fam, style: look, old: old)
        case .buys where got.feed?.buys != nil: WBuys(f: got.feed!, fam: fam, style: look, old: old)
        default: WEmpty(got: got, style: look)
        }
    }
}

/// Pages of a list.
private func cut<T>(_ a: [T], _ n: Int, _ page: Int) -> (rows: [T], page: Int, pages: Int) {
    let pages = max(1, (a.count + n - 1) / n), p = max(0, page) % pages
    return (Array(a.dropFirst(p * n).prefix(n)), p, pages)
}
private func spoken(_ r: WRow) -> String { "\(r.n == "Spot" ? r.s : r.n), \(WText.price(r.p)), \(WText.change(r.d))" }

// MARK: 1 Watchlist

struct WWatch: View {
    let rows: [WRow], title: String, fam: WFam, style: WStyle, page: Int, slot: String, old: String?
    private var per: Int { fam == .large ? 6 : 2 }

    var body: some View {
        let x = cut(rows, per, page)
        VStack(spacing: fam == .large ? 6 : 4) {
            WHead(title: title, style: style, fam: fam, old: old, slot: slot, page: x.page, pages: x.pages)
            VStack(spacing: 0) {
                ForEach(x.rows) { r in Link(destination: WLink.coin(r.k)) { fam == .small ? AnyView(tight(r)) : AnyView(wide(r)) }.accessibilityLabel(spoken(r)) }
                ForEach(x.rows.count..<per, id: \.self) { _ in Color.clear }
            }
        }
    }
    private func tight(_ r: WRow) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Text(r.s).font(.system(size: 14, weight: .bold)).foregroundStyle(style.ink); Spacer(minLength: 2)
                Text(WText.change(r.d)).font(.system(size: 14, weight: .bold)).foregroundStyle(style.tone(r.d)).monospacedDigit().layoutPriority(1).widgetAccentable()
            }
            HStack(spacing: 8) {
                Text(WText.price(r.p)).font(.system(size: 13)).foregroundStyle(style.gray).monospacedDigit().layoutPriority(1); Spacer(minLength: 0)
                WCandles(c: r.c, style: style).frame(maxWidth: 62).frame(height: 20)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7).frame(maxHeight: .infinity).contentShape(Rectangle())
    }
    private func wide(_ r: WRow) -> some View {
        HStack(spacing: 10) {
            WDisc(s: r.s, style: style)
            VStack(alignment: .leading, spacing: 1) {
                Text(r.s).font(.system(size: 15, weight: .bold)).foregroundStyle(style.ink)
                Text(r.n).font(.system(size: 12.5)).foregroundStyle(style.gray)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            WCandles(c: r.c, style: style).frame(width: 92, height: 36)
            VStack(alignment: .trailing, spacing: 1) {
                Text(WText.price(r.p)).font(.system(size: 15, weight: .semibold)).foregroundStyle(style.ink)
                Text(WText.change(r.d)).font(.system(size: 13, weight: .bold)).foregroundStyle(style.tone(r.d)).widgetAccentable()
            }
            .monospacedDigit().frame(width: 72, alignment: .trailing)
        }
        .lineLimit(1).minimumScaleFactor(0.7).frame(maxHeight: .infinity).contentShape(Rectangle())
    }
}

// MARK: 2 Heat map

struct WHeat: View {
    let rows: [WRow], title: String, fam: WFam, style: WStyle, page: Int, slot: String, old: String?
    @Environment(\.wTap) private var tap
    private let gap: CGFloat = 5
    private var room: Int { fam == .small ? 4 : fam == .medium ? 7 : 24 }

    /// Where the tiles lie, in parts of the whole.
    private static func places(_ n: Int, _ fam: WFam) -> [CGRect] {
        func fill(_ n: Int, _ lines: Int, _ y0: Double) -> [CGRect] {          // n tiles in some lines, each line filled from edge to edge
            var out: [CGRect] = []; let h = (1 - y0) / Double(lines)
            for l in 0..<lines { let k = n / lines + (l >= lines - n % lines ? 1 : 0); for i in 0..<k { out.append(CGRect(x: Double(i) / Double(k), y: y0 + Double(l) * h, width: 1 / Double(k), height: h)) } }
            return out
        }
        guard n > 0 else { return [] }
        switch fam {
        case .small: return fill(n, n > 2 ? 2 : n, 0)
        case .medium:
            if n < 4 { return fill(n, 1, 0) }
            let left = 0.345
            return [CGRect(x: 0, y: 0, width: left, height: 1)] + fill(n - 1, n > 4 ? 2 : 1, 0).map { CGRect(x: left + $0.minX * (1 - left), y: $0.minY, width: $0.width * (1 - left), height: $0.height) }
        default:
            if n < 9 { return fill(n, (n + 1) / 2, 0) }
            let lines = (n - 6 + 5) / 6, h = 1 / Double(lines + 2), t = 1.0 / 3
            let top = [CGRect(x: 0, y: 0, width: t, height: 2 * h), CGRect(x: t, y: 0, width: t, height: h), CGRect(x: 2 * t, y: 0, width: t, height: h), CGRect(x: t, y: h, width: t, height: h),
                       CGRect(x: 2 * t, y: h, width: t / 2, height: h), CGRect(x: 2.5 * t, y: h, width: t / 2, height: h)]
            return top + fill(n - 6, lines, 2 * h)
        }
    }

    var body: some View {
        let many = rows.count > room, per = many ? room - 1 : room, x = cut(rows, per, page), rest = rows.count - (x.page + 1) * per
        let tiles = Self.places(x.rows.count + (many ? 1 : 0), fam)
        VStack(spacing: 5) {
            if fam == .large { WHead(title: "\(title): \(rows.filter { $0.d > 0 }.count) up, \(rows.filter { $0.d < 0 }.count) down", style: style, fam: fam, old: old).padding(.horizontal, 6) }
            GeometryReader { g in
                ZStack(alignment: .topLeading) {
                    ForEach(Array(tiles.enumerated()), id: \.offset) { i, t in
                        let w = t.width * (g.size.width + gap) - gap, h = t.height * (g.size.height + gap) - gap
                        Group {
                            if i < x.rows.count { Link(destination: WLink.coin(x.rows[i].k)) { tile(x.rows[i], w, h) }.accessibilityLabel(spoken(x.rows[i])) }
                            else { tap(.turn(slot, (x.page + 1) % x.pages), AnyView(more(rest > 0 ? "\(rest) more" : "Start"))).buttonStyle(.plain) }
                        }
                        .frame(width: max(0, w), height: max(0, h)).offset(x: t.minX * (g.size.width + gap), y: t.minY * (g.size.height + gap))
                    }
                }
            }
        }
    }
    private func tile(_ r: WRow, _ w: CGFloat, _ h: CGFloat) -> some View {
        let big = h > 100 && w > 80, thin = w < 62
        return VStack(spacing: big ? 4 : 1) {
            Text(r.s).font(.system(size: big ? 20 : thin ? 12 : 14, weight: .bold))
            if big { Text(WText.price(r.p)).font(.system(size: 14)).opacity(0.85) }
            Text(thin ? String(WText.change(r.d, 1).dropLast()) : WText.change(r.d, big ? 2 : 1)).font(.system(size: big ? 19 : thin ? 11.5 : 13, weight: .semibold)).widgetAccentable()
        }
        .foregroundStyle(.white).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(style.heat(r.d), in: RoundedRectangle(cornerRadius: big ? 14 : 10, style: .continuous))
    }
    private func more(_ t: String) -> some View {
        VStack(spacing: 3) { Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(style.accent); Text(t).font(.system(size: 11.5, weight: .medium)).foregroundStyle(style.gray) }
            .lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, maxHeight: .infinity).background(style.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

// MARK: 3 Day range

/// A line from the low to the high with the price on it.
struct WLine: View {
    let r: WRow, style: WStyle
    var body: some View {
        GeometryReader { g in
            let at = r.hi > r.lo ? min(1, max(0, (r.p - r.lo) / (r.hi - r.lo))) : 0.5, x = 6 + at * (g.size.width - 12)
            ZStack(alignment: .leading) {
                Capsule().fill(style.panel).frame(height: 5)
                Capsule().fill(style.tone(r.d).opacity(0.75)).frame(width: x, height: 5)
                Circle().fill(style.tone(r.d)).padding(2.5).background(style.ink, in: Circle()).frame(width: 12, height: 12).offset(x: x - 6)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12).accessibilityHidden(true)
    }
}

struct WRange: View {
    let rows: [WRow], title: String, fam: WFam, style: WStyle, page: Int, slot: String, old: String?
    private var per: Int { fam == .large ? 6 : 2 }

    var body: some View {
        let x = cut(rows, per, page)
        VStack(spacing: fam == .large ? 6 : 4) {
            WHead(title: fam == .small ? title : "\(title), low to high", style: style, fam: fam, old: old, slot: slot, page: x.page, pages: x.pages)
            VStack(spacing: 0) {
                ForEach(x.rows) { r in Link(destination: WLink.coin(r.k)) { row(r) }.accessibilityLabel(spoken(r) + ", low \(WText.price(r.lo)), high \(WText.price(r.hi))") }
                ForEach(x.rows.count..<per, id: \.self) { _ in Color.clear }
            }
        }
    }
    private func row(_ r: WRow) -> some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(r.s).font(.system(size: 15, weight: .bold)).foregroundStyle(style.ink).layoutPriority(1)
                if fam != .small { Text(r.n).font(.system(size: 12.5)).foregroundStyle(style.gray) }
                Spacer(minLength: 2)
                Text(WText.price(r.p)).font(.system(size: 15, weight: .semibold)).foregroundStyle(fam == .small ? style.tone(r.d) : style.ink).layoutPriority(1)
                if fam != .small { Text(WText.change(r.d)).font(.system(size: 13, weight: .bold)).foregroundStyle(style.tone(r.d)).frame(width: 64, alignment: .trailing).widgetAccentable() }
            }
            if fam == .small { WLine(r: r, style: style) } else {
                HStack(spacing: 8) {
                    Text(WText.price(r.lo)).frame(width: 54, alignment: .leading); WLine(r: r, style: style); Text(WText.price(r.hi)).frame(width: 54, alignment: .trailing)
                }
                .font(.system(size: 12)).foregroundStyle(style.dim)
            }
        }
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(maxHeight: .infinity).contentShape(Rectangle())
    }
}

// MARK: 4 Race

struct WRace: View {
    let rows: [WRow], title: String, fam: WFam, style: WStyle, page: Int, slot: String, old: String?
    @Environment(\.wTap) private var tap

    /// The sections of the list, each one is a race of its own.
    private var races: [(name: String, rows: [WRow])] {
        var names: [String] = []
        for r in rows where !names.contains(r.g ?? "") { names.append(r.g ?? "") }
        var out: [(name: String, rows: [WRow])] = []
        for n in names {
            let a = rows.filter { ($0.g ?? "") == n && $0.c.count > 1 }.sorted { $0.d > $1.d }
            if !a.isEmpty { out.append((name: !n.isEmpty ? n : names.count > 1 ? "Rest" : title, rows: a)) }
        }
        return out
    }
    /// Percent since the first hour. The last point is the change that stands beside it.
    private static func lane(_ r: WRow) -> [Double] {
        func v(_ y: Int) -> Double { r.hi - Double(y) / 1000 * (r.hi - r.lo) }
        guard let o = r.c.first?.first.map(v), o > 0 else { return [0, r.d] }
        var a: [Double] = [0]
        for x in r.c.dropLast() where x.count == 4 { a.append((v(x[3]) / o - 1) * 100) }
        a.append(r.d)
        return a
    }
    /// The best, the worst, and what fits between them.
    private static func pick(_ r: [WRow], _ n: Int) -> [WRow] {
        guard r.count > n else { return r }
        if n == 2 { return [r[0], r[r.count - 1]] }
        if n == 3 { return [r[0], r[r.count / 2], r[r.count - 1]] }
        return Array(r.prefix(n - 2) + r.suffix(2))
    }

    var body: some View {
        let all = races, p = all.isEmpty ? 0 : max(0, page) % all.count
        if all.isEmpty { WEmpty(got: WGot(), style: style) } else {
            let l = Self.pick(all[p].rows, fam == .small ? 2 : fam == .medium ? 3 : 7), lanes = l.map(Self.lane), v = lanes.flatMap { $0 }, hi = max(v.max() ?? 0, 0.3), lo = min(v.min() ?? 0, -0.3)
            VStack(spacing: 6) {
                if fam == .large && all.count > 1 { chips(all.map(\.name), p) } else {
                    WHead(title: fam == .small ? all[p].name : "\(all[p].name), 24 hours", style: style, fam: fam, old: old, slot: slot, page: p, pages: all.count)
                }
                if fam == .small {
                    art(lanes, hi, lo)
                    ForEach(Array(l.enumerated()), id: \.offset) { i, r in Link(destination: WLink.coin(r.k)) { name(r, i) }.frame(height: 18) }
                } else {
                    HStack(spacing: 10) {
                        art(lanes, hi, lo)
                        GeometryReader { g in
                            let h = min(34, g.size.height / CGFloat(l.count)), tops = Self.tops(l.map(\.d), hi, lo, g.size.height, h)
                            ZStack(alignment: .topLeading) {
                                ForEach(Array(l.enumerated()), id: \.offset) { i, r in Link(destination: WLink.coin(r.k)) { name(r, i).frame(height: h) }.offset(y: tops[i]) }
                            }
                        }
                        .frame(width: 104)
                    }
                }
            }
        }
    }
    /// The names stand at the ends of their lines, moved apart where they would touch.
    private static func tops(_ d: [Double], _ hi: Double, _ lo: Double, _ high: CGFloat, _ h: CGFloat) -> [CGFloat] {
        var t = d.map { 5 + CGFloat((hi - $0) / (hi - lo)) * (high - 10) - h / 2 }, edge: CGFloat = 0
        for i in t.indices { t[i] = max(t[i], edge); edge = t[i] + h }
        edge = high
        for i in t.indices.reversed() { t[i] = min(t[i], edge - h); edge = t[i] }
        return t
    }
    private func name(_ r: WRow, _ i: Int) -> some View {
        HStack(spacing: 4) {
            Text(r.s).font(.system(size: 14, weight: .bold)).foregroundStyle(style.hue(i)); Spacer(minLength: 2)
            Text(WText.change(r.d, 1)).font(.system(size: 13.5, weight: .medium)).foregroundStyle(style.ink).monospacedDigit().layoutPriority(1)
        }
        .lineLimit(1).minimumScaleFactor(0.7).contentShape(Rectangle()).accessibilityLabel(spoken(r))
    }
    private func art(_ lanes: [[Double]], _ hi: Double, _ lo: Double) -> some View {
        Canvas { g, size in
            func y(_ v: Double) -> CGFloat { 5 + CGFloat((hi - v) / (hi - lo)) * (size.height - 10) }
            var zero = Path(); zero.move(to: CGPoint(x: 0, y: y(0))); zero.addLine(to: CGPoint(x: size.width, y: y(0)))
            g.stroke(zero, with: .color(style.dim), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            for (i, a) in lanes.enumerated().reversed() where a.count > 1 {
                var p = Path(); p.addLines(a.enumerated().map { CGPoint(x: CGFloat($0.offset) / CGFloat(a.count - 1) * (size.width - 5), y: y($0.element)) })
                g.stroke(p, with: .color(style.hue(i)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                g.fill(Path(ellipseIn: CGRect(x: size.width - 8, y: y(a[a.count - 1]) - 3.5, width: 7, height: 7)), with: .color(style.hue(i)))
            }
        }
        .accessibilityHidden(true)
    }
    private func chips(_ names: [String], _ p: Int) -> some View {
        let on: Color = style.ground == "light" && !style.flat ? .white : .black
        return HStack(spacing: 6) {
            ForEach(Array(names.prefix(4).enumerated()), id: \.offset) { i, n in
                tap(.turn(slot, i), AnyView(Text(n).font(.system(size: 12.5, weight: .bold)).foregroundStyle(i == p ? on : style.ink).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 9).frame(height: 28).background(i == p ? style.accent : style.panel, in: RoundedRectangle(cornerRadius: 9, style: .continuous)))).buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            if let old { Text(old).font(.system(size: 11, weight: .medium)).foregroundStyle(style.accent).lineLimit(1).minimumScaleFactor(0.7) }
            tap(.again, AnyView(Image(systemName: "arrow.clockwise").font(.system(size: 13, weight: .semibold)).foregroundStyle(style.gray).frame(width: 28, height: 28).contentShape(Rectangle()).accessibilityLabel("Refresh"))).buttonStyle(.plain)
        }
    }
}

// MARK: 5 One coin

struct WOne: View {
    let r: WRow, fam: WFam, style: WStyle, old: String?
    var body: some View {
        Link(destination: WLink.coin(r.k)) {
            if fam == .small {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) { WDisc(s: r.s, style: style, size: 26); Text(r.s).font(.system(size: 16, weight: .bold)).foregroundStyle(style.ink); Spacer(minLength: 0); if let old { age(old) } }
                    WCandles(c: r.c, style: style).frame(maxHeight: .infinity)
                    price(24); change(15)
                }
            } else {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) { WDisc(s: r.s, style: style, size: 28); VStack(alignment: .leading, spacing: 0) { Text(r.s).font(.system(size: 16, weight: .bold)).foregroundStyle(style.ink); Text(r.n).font(.system(size: 12)).foregroundStyle(style.gray) } }
                        Spacer(minLength: 2); price(27); change(16); if let old { age(old) }
                    }
                    .frame(width: 118, alignment: .leading)
                    VStack(spacing: 6) {
                        WCandles(c: r.c, style: style).frame(maxHeight: .infinity)
                        WLine(r: r, style: style)
                        HStack { Text(WText.price(r.lo)); Spacer(); Text("24 h"); Spacer(); Text(WText.price(r.hi)) }.font(.system(size: 11.5)).foregroundStyle(style.dim).monospacedDigit()
                    }
                }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6).accessibilityLabel(spoken(r))
    }
    private func price(_ s: CGFloat) -> some View { Text(WText.price(r.p)).font(.system(size: s, weight: .bold, design: .rounded)).foregroundStyle(style.ink).monospacedDigit().contentTransition(.numericText()) }
    private func change(_ s: CGFloat) -> some View { Text(WText.change(r.d)).font(.system(size: s, weight: .bold)).foregroundStyle(style.tone(r.d)).monospacedDigit().widgetAccentable() }
    private func age(_ t: String) -> some View { Text(t).font(.system(size: 11, weight: .medium)).foregroundStyle(style.accent) }
}

// MARK: 6 Bitcoin today

struct WBitcoin: View {
    let r: WRow, f: WFeed, fam: WFam, style: WStyle, old: String?

    private var light: (String, Color) { f.light == nil ? ("Light: not ready", style.gray) : f.light! ? ("Bitcoin light: green", style.up) : ("Bitcoin light: red", style.down) }
    private var alarm: (String, Color) {
        switch f.crash { case "crash": ("Crash: buys now", style.accent); case "near": ("Bitcoin falls, get ready", style.accent); case "open": ("Crash buys are running", style.accent); case "quiet": ("Crash alarm: quiet", style.gray); default: ("Crash alarm: not ready", style.gray) }
    }
    private func flag(_ x: (String, Color)) -> some View { HStack(spacing: 6) { Circle().fill(x.1).frame(width: 8, height: 8); Text(x.0).font(.system(size: 12.5, weight: .medium)).foregroundStyle(style.ink) } }
    private var head: some View {
        HStack(spacing: 8) {
            WDisc(s: "BTC", style: style, size: 26); Text("Bitcoin").font(.system(size: 16, weight: .bold)).foregroundStyle(style.ink); Spacer(minLength: 0)
            if let old { Text(old).font(.system(size: 11, weight: .medium)).foregroundStyle(style.accent) }
        }
    }
    private func price(_ s: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(WText.price(r.p)).font(.system(size: s, weight: .bold, design: .rounded)).foregroundStyle(style.ink)
            Text(WText.change(r.d)).font(.system(size: 14, weight: .bold)).foregroundStyle(style.tone(r.d)).widgetAccentable()
        }
        .monospacedDigit()
    }
    private var levels: String { "First: ▲ \(WText.price(f.above ?? 0))   ▼ \(WText.price(f.below ?? 0))" }

    /// The chances of one day as one bar: the level above first, neither, the level below first.
    private func day(_ d: WDay, _ tall: Bool) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                Text(d.name).foregroundStyle(style.ink).fontWeight(.semibold).layoutPriority(1); Spacer(minLength: 2)
                Text("▲ \(Int(d.up))%").foregroundStyle(style.up); Text("▼ \(Int(d.dn))%").foregroundStyle(style.down)
            }
            .font(.system(size: tall ? 13 : 12, weight: .bold)).monospacedDigit()
            GeometryReader { g in
                let w = max(0, g.size.width - 4) / 100
                HStack(spacing: 2) {
                    Capsule().fill(style.up).frame(width: max(2, w * d.up)); Capsule().fill(style.panel); Capsule().fill(style.down).frame(width: max(2, w * d.dn))
                }
            }
            .frame(height: 5)
            if tall { Text("80 of 100 days end between \(WText.price(d.lo)) and \(WText.price(d.hi))").font(.system(size: 11.5)).foregroundStyle(style.dim).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(d.name): \(Int(d.up)) percent up to \(WText.price(f.above ?? 0)) first, \(Int(d.dn)) percent down to \(WText.price(f.below ?? 0)) first")
    }

    var body: some View {
        let days = f.days ?? []
        Group {
            if fam == .small {
                Link(destination: WLink.page("home")) {
                    VStack(alignment: .leading, spacing: 4) { head; WCandles(c: r.c, style: style).frame(maxHeight: .infinity); price(20); flag(f.crash == "quiet" || f.crash == nil ? light : alarm) }
                }
            } else if fam == .medium {
                HStack(spacing: 14) {
                    Link(destination: WLink.coin(r.k)) { VStack(alignment: .leading, spacing: 4) { head; WCandles(c: r.c, style: style).frame(maxHeight: .infinity); price(20); flag(f.crash == "quiet" || f.crash == nil ? light : alarm) } }.frame(width: 136)
                    Link(destination: WLink.page("path")) {
                        VStack(spacing: 0) {
                            if days.isEmpty { Text("The chances are not ready yet").font(.system(size: 12.5)).foregroundStyle(style.gray) } else {
                                ForEach(days.prefix(3), id: \.self) { day($0, false).frame(maxHeight: .infinity) }
                                Text(levels).font(.system(size: 11)).foregroundStyle(style.dim)
                            }
                        }
                        .frame(maxHeight: .infinity)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 9) {
                    Link(destination: WLink.coin(r.k)) { VStack(alignment: .leading, spacing: 5) { head; price(28); WCandles(c: r.c, style: style).frame(maxHeight: .infinity) } }
                    Link(destination: WLink.page("scan")) { HStack { flag(light); Spacer(minLength: 6); flag(alarm) } }
                    Rectangle().fill(style.panel).frame(height: 1)
                    Link(destination: WLink.page("path")) {
                        VStack(alignment: .leading, spacing: 8) {
                            if days.isEmpty { Text("The chances of the next days are not ready yet").font(.system(size: 12.5)).foregroundStyle(style.gray) } else {
                                Text(levels).font(.system(size: 12.5, weight: .medium)).foregroundStyle(style.gray).monospacedDigit()
                                ForEach(days.prefix(3), id: \.self) { day($0, true) }
                            }
                        }
                    }
                }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.65)
    }
}

// MARK: 7 Coins to buy

struct WBuys: View {
    let f: WFeed, fam: WFam, style: WStyle, old: String?

    private var title: String {
        let n = f.buys?.count ?? 0
        if f.crash == "crash" { return "Crash: \(n) buys now" }
        return n > 0 ? n == 1 ? "1 signal now" : "\(n) signals now" : f.crash == "near" ? "Get ready" : f.n ?? 0 == 0 ? "Reading the market" : "Nothing in a hurry"
    }
    private func buy(_ b: WCoin) -> some View {
        Link(destination: WLink.coin(b.k)) {
            HStack(spacing: 10) {
                WDisc(s: b.s, style: style, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) { Text(b.s).font(.system(size: 15, weight: .bold)).foregroundStyle(style.ink); Text(WText.price(b.p)).font(.system(size: 13)).foregroundStyle(style.gray) }
                    Text(b.why ?? "").font(.system(size: 12)).foregroundStyle(style.gray)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("won \(Int(b.won ?? 0)) of 100").font(.system(size: 13, weight: .bold)).foregroundStyle(style.up)
                    Text("a loss cost \(WText.change(b.loss ?? 0, 0))").font(.system(size: 12, weight: .semibold)).foregroundStyle(style.down)
                }
            }
            .monospacedDigit().frame(maxHeight: .infinity).contentShape(Rectangle())
        }
    }
    private func line(_ t: WCoin, _ i: Int) -> some View {
        Link(destination: WLink.coin(t.k)) {
            HStack(spacing: 8) {
                Text("\(i + 1)").font(.system(size: 12, weight: .semibold)).foregroundStyle(style.dim).frame(width: 18, alignment: .trailing)
                Text(t.s).font(.system(size: 14, weight: .bold)).foregroundStyle(style.ink); Spacer(minLength: 4)
                Text(WText.price(t.p)).font(.system(size: 13)).foregroundStyle(style.gray)
                Text(WText.change(t.d)).font(.system(size: 13, weight: .bold)).foregroundStyle(style.tone(t.d)).frame(width: 66, alignment: .trailing)
            }
            .monospacedDigit().frame(maxHeight: .infinity).contentShape(Rectangle())
        }
    }
    var body: some View {
        let b = f.buys ?? [], t = f.top ?? [], room = fam == .medium ? 2 : 3, shown = Array(b.prefix(room))
        VStack(alignment: .leading, spacing: 5) {
            WHead(title: title, style: style, fam: fam, old: old)
            Link(destination: WLink.page("scan")) {
                HStack(spacing: 6) {
                    Circle().fill(f.light == nil ? style.gray : f.light! ? style.up : style.down).frame(width: 8, height: 8)
                    Text(f.light == nil ? "Coin light: not ready" : f.light! ? "Coin light green: coins may run for weeks" : "Coin light red: do not hold coins for weeks").font(.system(size: 12.5, weight: .medium)).foregroundStyle(style.ink)
                    Spacer(minLength: 0)
                }
            }
            if !shown.isEmpty { VStack(spacing: 0) { ForEach(shown) { buy($0) } }.frame(maxHeight: fam == .large ? CGFloat(shown.count) * 44 : .infinity) }
            if fam == .large || shown.isEmpty {
                let n = fam == .medium ? 3 : max(3, 8 - shown.count * 2)
                Text("Top of the list, close to a coin flip").font(.system(size: 12)).foregroundStyle(style.dim)
                VStack(spacing: 0) { ForEach(Array(t.prefix(n).enumerated()), id: \.offset) { line($1, $0).frame(maxHeight: 36) }; Spacer(minLength: 0) }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
    }
}

// MARK: lock screen

/// Small and without colour: iOS paints these itself.
struct WLock: View {
    let kind: WKind, fam: WFam, got: WGot, style: WStyle
    var body: some View {
        let rows = got.feed?.rows ?? []
        if rows.isEmpty { Image(systemName: got.trouble == .line ? "wifi.slash" : "chart.bar.fill") } else if fam == .inline {
            Text("\(rows[0].s) \(WText.price(rows[0].p)) \(WText.change(rows[0].d, 1))")
        } else if fam == .circle {
            let r = rows[0]
            Gauge(value: r.hi > r.lo ? min(1, max(0, (r.p - r.lo) / (r.hi - r.lo))) : 0.5) { Text("") } currentValueLabel: {
                VStack(spacing: -1) { Text(r.s).font(.system(size: 13, weight: .bold)); Text(WText.change(r.d, 1).dropLast()).font(.system(size: 11, weight: .semibold)) }.minimumScaleFactor(0.6).lineLimit(1)
            }
            .gaugeStyle(.accessoryCircular).accessibilityLabel(spoken(r))
        } else if kind == .watch {
            VStack(spacing: 1) {
                ForEach(style.sorted(rows).prefix(3)) { r in
                    HStack(spacing: 4) { Text(r.s).fontWeight(.bold); Spacer(minLength: 2); Text(WText.price(r.p)); Text(WText.change(r.d, 1)).fontWeight(.bold).frame(width: 52, alignment: .trailing).widgetAccentable() }.accessibilityLabel(spoken(r))
                }
            }
            .font(.system(size: 14)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let r = rows[0]
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) { Text(r.s).fontWeight(.bold); Text(WText.price(r.p)).fontWeight(.semibold); Spacer(minLength: 0); Text(WText.change(r.d, 1)).fontWeight(.bold).widgetAccentable() }.font(.system(size: 15)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                WCandles(c: r.c, style: style).frame(maxHeight: .infinity)
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(spoken(r))
        }
    }
}
