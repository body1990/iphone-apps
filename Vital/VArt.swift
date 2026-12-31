import SwiftUI

// The drawings: a body made of slices, organs, the clock of the day, the mountain. All of them stand still, a widget cannot move.

struct RGB {
    var r: Double, g: Double, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    init(_ hex: UInt32) { r = Double(hex >> 16 & 255) / 255; g = Double(hex >> 8 & 255) / 255; b = Double(hex & 255) / 255 }
    func a(_ x: Double) -> Color { Color(.sRGB, red: r, green: g, blue: b, opacity: x) }
    var c: Color { a(1) }
    func to(_ o: RGB, _ k: Double) -> RGB { RGB(r + (o.r - r) * k, g + (o.g - g) * k, b + (o.b - b) * k) }
}

/// The colours of the pages, in light and dark.
struct Ink {
    let dark: Bool
    /// The home screen is tinted or clear: iOS then keeps only how solid a colour is, so faces must be thin.
    var flat = false
    private func p(_ l: UInt32, _ d: UInt32) -> RGB { RGB(dark ? d : l) }
    var card: RGB { p(0xffffff, 0x0c171d) }
    var card2: RGB { p(0xeaf2f3, 0x15262f) }
    var card3: RGB { p(0xdbe6e8, 0x20363f) }
    var line: RGB { p(0xb6c7cb, 0x2f4b56) }
    var ink: RGB { p(0x081d23, 0xeef6f7) }
    var ink2: RGB { p(0x3f5962, 0xa9bfc6) }
    var ink3: RGB { p(0x5a737b, 0x8099a1) }
    var accent: RGB { p(0x08717a, 0x62e6d6) }
    var heart: RGB { p(0xe03e43, 0xeb6263) }
    var heart2: RGB { p(0xc92c35, 0xff8f88) }
    var fit: RGB { p(0x1f74d8, 0x338ced) }
    var fit2: RGB { p(0x1560bb, 0x7dc0ff) }
    var act: RGB { p(0x008f72, 0x00a888) }
    var act2: RGB { p(0x00785f, 0x35e3b9) }
    var sleep: RGB { p(0x6a4ce2, 0x9887ef) }
    var sleep2: RGB { p(0x5636cf, 0xbbb0ff) }
    var body: RGB { p(0xa87300, 0xd28e05) }
    var good: RGB { p(0x008a17, 0x35c24a) }
    var warn: RGB { p(0xb87900, 0xfbb315) }
    /// The ground of a widget with boxes, the boxes on it, and the empty part of a bar
    var ground: RGB { p(0xdde7ea, 0x071015) }
    var tile: Color { flat ? .white.opacity(0.12) : p(0xffffff, 0x15262f).c }
    var track: Color { flat ? .white.opacity(0.2) : card3.c }
    /// deep, light, REM, awake
    var stages: [RGB] { dark ? [RGB(0x6a4ce2), RGB(0x9887ef), RGB(0xcfc6fb), RGB(0xe76624)] : [RGB(0x3f27a8), RGB(0x7a60e6), RGB(0xb3a5f3), RGB(0xe2611f)] }
    /// fitness, sleep, activity, heart, body with their share of the score
    var layers: [(RGB, Double)] { [(fit, 25), (sleep, 25), (act, 25), (heart, 15), (body, 10)] }
}

private func clamp(_ x: Double, _ a: Double = 0, _ b: Double = 1) -> Double { max(a, min(b, x)) }

enum Art {
    typealias G = GraphicsContext

    static func glow(_ g: inout G, _ x: Double, _ y: Double, _ r: Double, _ c: RGB, _ a: Double) {
        g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .radialGradient(Gradient(colors: [c.a(a), c.a(0)]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
    }
    static func dot(_ g: inout G, _ p: CGPoint, _ r: Double, _ c: Color) { g.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(c)) }
    static func line(_ g: inout G, _ p: [CGPoint], _ c: Color, _ w: Double) { var q = Path(); q.addLines(p); g.stroke(q, with: .color(c), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round)) }
    /// The front or the back half of a flat ellipse
    static func half(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, front: Bool) -> Path {
        var p = Path()
        p.addArc(center: .zero, radius: 1, startAngle: .degrees(front ? 0 : 180), endAngle: .degrees(front ? 180 : 360), clockwise: false)
        return p.applying(CGAffineTransform(a: rx, b: 0, c: 0, d: ry, tx: x, ty: y))
    }
    /// A soft line through points
    static func soft(_ q: inout Path, _ p: [CGPoint], first: Bool = true) {
        guard let a = p.first, let z = p.last else { return }
        if first { q.move(to: a) } else { q.addLine(to: a) }
        if p.count > 2 { for i in 1..<(p.count - 1) { q.addQuadCurve(to: CGPoint(x: (p[i].x + p[i + 1].x) / 2, y: (p[i].y + p[i + 1].y) / 2), control: p[i]) } }
        q.addLine(to: z)
    }

    // MARK: organs

    private static func slice(_ g: inout G, _ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ c: RGB, fill: Double, back: Double, front: Double, _ w: Double) {
        g.fill(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry)), with: .color(c.a(fill)))
        g.stroke(half(x, y, rx, ry, front: false), with: .color(c.a(back)), lineWidth: w * 0.75)
        g.stroke(half(x, y, rx, ry, front: true), with: .color(c.a(front)), lineWidth: w)
    }
    /// levels(u): u from 0 (below) to 1 (top) gives the pieces of this level, from and to, 1 is half the width
    static func organ(_ g: inout G, _ cx: Double, _ cy: Double, _ h: Double, _ wide: Double, _ ink: Ink, _ top: RGB, _ low: RGB, n: Int, tilt: Double, levels: (Double) -> [(Double, Double)]) {
        var q = g; if ink.dark { q.blendMode = .plusLighter }
        for i in 0..<n {
            let u = (Double(i) + 0.5) / Double(n), y = cy + h / 2 - u * h, c = low.to(top, u)
            for (a, b) in levels(u) {
                let rx = max(0.6, (b - a) / 2 * wide)
                slice(&q, cx + (a + b) / 2 * wide, y, rx, rx * tilt + 0.6, c, fill: 0.09, back: 0.3, front: 0.9, h > 80 ? 1.3 : 0.9)
            }
        }
    }
    private static let outline: [(Double, Double)] = (0...360).map { i in
        let t = Double(i) / 180 * Double.pi, x = pow(sin(t), 3), y = 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)
        return (x, (y + 17) / 29)
    }
    static func heartLevel(_ u: Double) -> [(Double, Double)] {
        var x: [Double] = []
        for i in 1..<outline.count { let a = outline[i - 1], b = outline[i]; if (a.1 - u) * (b.1 - u) < 0 { x.append(a.0 + (b.0 - a.0) * (u - a.1) / (b.1 - a.1)) } }
        x.sort()
        return stride(from: 0, to: x.count - 1, by: 2).map { (x[$0], x[$0 + 1]) }
    }
    static func lungLevel(_ u: Double) -> [(Double, Double)] {
        let s = pow(sin(Double.pi * clamp(u * 0.86 + 0.1)), 0.62), out = 0.98 * s * (1 - 0.34 * pow(u, 2.2)), q = 0.16 + 0.1 * (1 - u) * (1 - u)
        let notch = u < 0.45 ? 0.13 * sin(u / 0.45 * Double.pi) : 0
        var l = [(-out, -q), (q + notch, out * 0.96)].filter { $0.1 - $0.0 > 0.04 }
        if u > 0.7 { l.append((-0.055, 0.055)) }
        return l
    }

    // MARK: the body. Height (0 soles, 100 top of the head), half width, half depth, distance from the middle

    private static let torso: [[Double]] = [[46.5, 9.2, 6.2], [51, 10.1, 6.9], [56, 9.6, 6.3], [61, 8.7, 5.6], [66, 9.5, 5.9], [71, 11, 6.6], [75, 11.9, 6.7], [79, 11.6, 5.7], [81.3, 9, 4.7], [83, 5, 3.9], [85, 3.3, 3.4], [87.3, 3.2, 3.4]]
    private static let head: [[Double]] = [[87.3, 3, 3.6], [89.3, 4, 4.7], [92, 4.7, 5.6], [95, 4.9, 5.9], [97.5, 4.3, 5.2], [99.2, 2.8, 3.4], [100, 0.6, 0.8]]
    private static let arm: [[Double]] = [[41, 0.9, 0.9, 18.4], [43.5, 1.7, 1.2, 18.3], [46, 1.8, 1.2, 18], [48.5, 1.5, 1.3, 17.6], [54, 2.1, 2, 16.9], [59, 2.5, 2.4, 16.1], [62, 2.3, 2.3, 15.6], [68, 2.8, 2.8, 14.7], [74, 3.1, 3.2, 13.8], [78, 3, 3.3, 12.9], [80.3, 1.9, 2.4, 12]]
    private static let leg: [[Double]] = [[0, 2.3, 4.6, 6.6], [2.5, 2.1, 3.6, 6.5], [5, 1.9, 2.2, 6.4], [12, 2.7, 2.9, 6.3], [19, 3.6, 3.9, 6.1], [24, 3.3, 3.4, 5.9], [28, 3.5, 3.6, 5.8], [36, 4.6, 4.9, 5.4], [43, 5.3, 5.9, 5.1], [47.5, 5.2, 6.1, 4.9]]
    private static func at(_ t: [[Double]], _ y: Double) -> [Double] {
        if y <= t[0][0] { return Array(t[0].dropFirst()) }
        for i in 1..<t.count where y <= t[i][0] {
            let a = t[i - 1], b = t[i], u = (y - a[0]) / (b[0] - a[0]), q = u * u * (3 - 2 * u)
            return (1..<a.count).map { a[$0] + (b[$0] - a[$0]) * q }
        }
        return Array(t[t.count - 1].dropFirst())
    }

    /// Draws the body into a box and says where head, heart, lungs and legs are.
    @discardableResult static func figure(_ g: inout G, _ box: CGRect, _ ink: Ink, top: RGB, low: RGB, fill: Double? = nil, marks: Bool = false, step: Double = 1.15) -> [CGPoint] {
        let s = (Double(box.height) - 26) / 103, cx = Double(box.midX), foot = Double(box.maxY) - 16, turn = -0.35, cs = cos(turn), sn = sin(turn), tilt = 0.17, thin = s < 1.9 ? 0.75 : 1.15
        glow(&g, cx, box.minY + box.height * 0.45, max(box.width * 0.5, 40), top, ink.dark ? 0.14 : 0.1)
        for i in 1...3 { let r = s * (9 + Double(i) * 5.5); g.stroke(Path(ellipseIn: CGRect(x: cx - r, y: foot - r * 0.2, width: 2 * r, height: r * 0.4)), with: .color(top.a(0.13 * Double(i))), lineWidth: 1) }
        func place(_ x: Double, _ y: Double, _ z: Double) -> CGPoint {
            let px = cx + (x * cs + z * sn) * s, deep = (z * cs - x * sn) * s * tilt
            return CGPoint(x: px, y: foot - y * s + deep)
        }
        var q = g; if ink.dark { q.blendMode = .plusLighter }
        func cut(_ x: Double, _ y: Double, _ a: Double, _ b: Double, _ seen: Double = 1) {
            let p = place(x, y, 0), rx = hypot(a * cs, b * sn) * s, ry = hypot(a * sn, b * cs) * s * tilt
            let on = fill == nil || y <= (fill ?? 1) * 100, al = on ? (ink.dark ? 0.62 : 0.56) * seen : 0.15
            slice(&q, p.x, p.y, rx, ry, low.to(top, y / 100), fill: 0.045, back: al * 0.4, front: al, thin)
        }
        for y in stride(from: 0.0, through: 47.5, by: step) { let v = at(leg, y); cut(-v[2], y, v[0], v[1], 0.85); cut(v[2], y, v[0], v[1], 0.85) }
        for y in stride(from: 41.0, through: 80.3, by: step) { let v = at(arm, y); cut(-v[2], y, v[0], v[1], 0.85); cut(v[2], y, v[0], v[1], 0.85) }
        for y in stride(from: 46.5, through: 87.3, by: step) { let v = at(torso, y); cut(0, y, v[0], v[1]) }
        for y in stride(from: 87.3, through: 100, by: step * 0.85) { let v = at(head, y); cut(0, y, v[0], v[1]) }
        let spots = [place(0, 95.5, 0.5), place(1.6, 72.5, 2.4), place(0, 73.5, 1), place(-5.8, 30, 1)]
        if marks {
            glow(&q, spots[0].x, spots[0].y, 5 * s, ink.sleep, 0.6)
            for x in [-4.6, 4.6] { let p = place(x, 73.5, 0); glow(&q, p.x, p.y, 5 * s, ink.fit, 0.55) }
            glow(&q, spots[1].x, spots[1].y, 6 * s, ink.heart, 0.65)
            for x in [-5.8, 5.8] { let p = place(x, 30, 1); glow(&q, p.x, p.y, 5 * s, ink.act, 0.55) }
            for p in spots { dot(&g, p, 2.1, ink.dark ? .white : ink.ink.c) }
        }
        return spots
    }

    // MARK: pictures of numbers

    /// A strand of DNA. The pale rungs at the top are the years that were won.
    static func dna(_ g: inout G, _ x: Double, _ h: Double, _ r: Double, _ ink: Ink, won: Double, n: Int = 19) {
        glow(&g, x, h / 2, h * 0.42, ink.sleep, 0.3)
        for i in 0..<n {
            let u = Double(i) / Double(n - 1), y = 8 + u * (h - 16), f = u * 7.4 + 0.5, z = cos(f), dx = sin(f) * r, al = u < won ? 0.24 : 1, big = r / 25
            line(&g, [CGPoint(x: x + dx, y: y), CGPoint(x: x - dx, y: y)], (i % 2 == 1 ? ink.sleep : ink.accent).a(0.55 * al), 2 * big)
            dot(&g, CGPoint(x: x + dx, y: y), (4 + 1.5 * z) * big, ink.sleep2.a((0.65 + 0.35 * z) * al))
            dot(&g, CGPoint(x: x - dx, y: y), (4 - 1.5 * z) * big, ink.accent.a((0.65 - 0.35 * z) * al))
        }
    }

    /// The pulse from midnight until now, over the whole width. Near points become one, so the line stays calm.
    static func pulse(_ g: inout G, _ size: CGSize, _ hr: [[Double]], _ c: RGB, until: Double) {
        let span = max(60, until), part = max(5, span / max(24, Double(size.width) / 3.2)), all = hr.filter { $0.count > 1 && $0[0] <= span }
        let v: [[Double]] = Dictionary(grouping: all) { Int($0[0] / part) }.values.map { (q: [[Double]]) -> [Double] in
            [q.reduce(0) { $0 + $1[0] } / Double(q.count), q.reduce(0) { $0 + $1[1] } / Double(q.count)]
        }.sorted { $0[0] < $1[0] }
        guard v.count > 2, let lo0 = v.map({ $0[1] }).min(), let hi0 = v.map({ $0[1] }).max() else { return }
        let lo = lo0 - 4, hi = hi0 + 4, w = Double(size.width), h = Double(size.height)
        let p = v.map { (q: [Double]) -> CGPoint in let y = (q[1] - lo) / (hi - lo); return CGPoint(x: 1.5 + q[0] / span * (w - 3), y: h - 3 - y * (h - 6)) }
        var q = Path(); soft(&q, p)
        var f = q; f.addLine(to: CGPoint(x: p[p.count - 1].x, y: size.height)); f.addLine(to: CGPoint(x: p[0].x, y: size.height)); f.closeSubpath()
        g.fill(f, with: .linearGradient(Gradient(colors: [c.a(0.32), c.a(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        g.stroke(q, with: .color(c.c), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    /// The stages of a night: a quiet track for each one, awake on top, deep sleep below
    static func night(_ g: inout G, _ size: CGSize, _ segs: [[Double]], _ ink: Ink) {
        let s = segs.filter { $0.count > 2 }; guard let a = s.first?[0], let b = s.last?[1], b > a else { return }
        let wide = Double(size.width), row = Double(size.height) / 4, bar = min(13, row * 0.72), c = ink.stages
        let Y = { (k: Int) -> Double in (3.5 - Double(k)) * row - bar / 2 }
        for k in 0..<4 { g.fill(Path(roundedRect: CGRect(x: 0, y: Y(k), width: wide, height: bar), cornerRadius: bar / 2), with: .color(c[k].a(ink.dark ? 0.16 : 0.12))) }
        for q in s {
            let k = max(0, min(3, Int(q[2]))), w = max(3, (q[1] - q[0]) / (b - a) * wide), x = min(wide - w, (q[0] - a) / (b - a) * wide)
            g.fill(Path(roundedRect: CGRect(x: x, y: Y(k), width: w, height: bar), cornerRadius: min(bar / 2, w / 2, 4)), with: .color(c[k].c))
        }
    }

    static func bars(_ g: inout G, _ size: CGSize, _ steps: [Double], _ now: Double, _ ink: Ink) {
        let most = max(1000, steps.max() ?? 0), w = Double(size.width) / 24, high = Double(size.height)
        for i in 0..<24 {
            let v = i < steps.count ? steps[i] : 0, h = v > 0 ? max(4, sqrt(v / most) * high) : 3
            let box = Path(roundedRect: CGRect(x: Double(i) * w + 1.5, y: high - h, width: w - 3, height: h), cornerRadius: min(3, h / 2))
            if v > 0 { g.fill(box, with: .linearGradient(Gradient(colors: [ink.act2.c, ink.act.a(0.7)]), startPoint: CGPoint(x: 0, y: high - h), endPoint: CGPoint(x: 0, y: high))) } else { g.fill(box, with: .color(ink.line.a(Double(i) > now ? 0.35 : 0.8))) }
        }
    }

    /// The last year as a ridge, coloured by what the score is made of, and the next camp
    static func climb(_ g: inout G, _ size: CGSize, _ f: VFeed, _ ink: Ink) {
        let w = Double(size.width), h = Double(size.height), row = f.hist.filter { $0.count > 6 && $0[0] != nil && $0[1] != nil }
        if !ink.flat { g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: ink.dark ? [RGB(0x0a1c33).c, RGB(0x0a2a33).c] : [RGB(0xbfdcea).c, RGB(0xeaf3f3).c]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h))) }
        guard row.count > 2, let t0 = row[0][0], let t1 = row[row.count - 1][0], t1 > t0 else { return }
        let now = f.exact ?? row[row.count - 1][1] ?? 0, gain = f.camp?.gain ?? 2, lo = (row.compactMap { $0[1] }.min() ?? 0) - 12, hi = now + gain + 6, cut = w * 0.7
        let X = { (d: Double) -> Double in (d - t0) / (t1 - t0) * cut }, Y = { (v: Double) -> Double in h - (v - lo) / (hi - lo) * (h - 62) }
        glow(&g, w * 0.88, Y(hi - 5), 120, ink.accent, 0.3)
        let rx = row.map { X($0[0] ?? t0) }, ry = row.map { Y($0[1] ?? lo) }, ridge = row.indices.map { CGPoint(x: rx[$0], y: ry[$0]) }
        let share = ink.layers.map { $0.1 / 100 }
        let part = { (x: [Double?], i: Int) -> Double in (x[i + 2] ?? 0) * share[i] }
        let all = row.map { (x: [Double?]) -> Double in max(0.001, part(x, 0) + part(x, 1) + part(x, 2) + part(x, 3) + part(x, 4)) }
        var base = row.map { _ in 0.0 }
        for i in 0..<5 {
            let below = base, next = row.indices.map { below[$0] + part(row[$0], i) / all[$0] }
            let at = { (j: Int, s: Double) -> CGPoint in CGPoint(x: rx[j], y: h - (h - ry[j]) * s) }
            var p = Path(); soft(&p, row.indices.map { at($0, next[$0]) }); soft(&p, row.indices.reversed().map { at($0, below[$0]) }, first: false); p.closeSubpath()
            g.fill(p, with: .color(ink.layers[i].0.a(0.68))); base = next
        }
        var p = Path(); soft(&p, ridge); let front = ink.dark ? Color.white : ink.ink.c
        g.stroke(p, with: .color(front), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
        guard f.camp != nil else { return }
        let a = CGPoint(x: cut, y: Y(now)), b = CGPoint(x: w * 0.9, y: Y(now + gain))
        var land = Path(); land.addLines([CGPoint(x: cut, y: h), a, b, CGPoint(x: w, y: b.y + 6), CGPoint(x: w, y: h)]); land.closeSubpath(); g.fill(land, with: .color(ink.accent.a(0.16)))
        var way = Path(); way.addLines([a, b]); g.stroke(way, with: .color(ink.accent.c), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [2, 6]))
        dot(&g, a, 5, front); line(&g, [b, CGPoint(x: b.x, y: b.y - 26)], ink.ink.c, 2)
        var flag = Path(); flag.addLines([CGPoint(x: b.x, y: b.y - 26), CGPoint(x: b.x + 18, y: b.y - 20), CGPoint(x: b.x, y: b.y - 13)]); flag.closeSubpath(); g.fill(flag, with: .color(ink.accent.c))
    }

    /// One day as a dial: noon on top, midnight below. Outside the steps, then the pulse, inside the night
    static func clock(_ g: inout G, _ size: CGSize, _ f: VFeed, _ now: Date, _ ink: Ink) {
        let c = Double(min(size.width, size.height)) / 2, R = c * 0.985, mx = Double(size.width) / 2, my = Double(size.height) / 2, live = f.today(now), hour = VDay.hour(now), mid = CGPoint(x: mx, y: my)
        let ang = { (h: Double) -> Double in h / 24 * 2 * Double.pi + Double.pi / 2 }
        let P = { (h: Double, r: Double) -> CGPoint in CGPoint(x: mx + cos(ang(h)) * r * R, y: my + sin(ang(h)) * r * R) }
        func ring(_ r: Double, _ a: Double, _ b: Double) -> Path { var p = Path(); p.addArc(center: mid, radius: r * R, startAngle: .radians(ang(a)), endAngle: .radians(ang(b)), clockwise: false); return p }
        func round(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: mx - r * R, y: my - r * R, width: 2 * r * R, height: 2 * r * R)) }
        g.stroke(round(0.895), with: .color(ink.card2.a(0.6)), lineWidth: R * 0.19)
        for r in [0.565, 0.665, 0.765] { g.stroke(round(r), with: .color(ink.line.a(0.55)), lineWidth: 1) }
        for i in 0..<24 { let q = i % 6 == 0; line(&g, [P(Double(i), 0.985), P(Double(i), q ? 0.95 : 0.968)], ink.ink3.a(q ? 0.8 : 0.3), q ? 1.6 : 1) }
        if live {
            let most = max(1500, f.steps.max() ?? 0)
            for (i, v) in f.steps.enumerated() where v > 0 {
                let a = P(Double(i) + 0.5, 0.82), b = P(Double(i) + 0.5, 0.84 + 0.145 * sqrt(v / most)); var p = Path(); p.addLines([a, b])
                g.stroke(p, with: .linearGradient(Gradient(colors: [ink.act.a(0.75), ink.act2.c]), startPoint: a, endPoint: b), style: StrokeStyle(lineWidth: R * 0.066, lineCap: .round))
            }
            let far = { (b: Double) -> Double in 0.565 + 0.2 * pow(clamp((b - 42) / 118), 0.8) }; var runs: [[(Double, Double)]] = []
            for q in f.hr where q.count > 1 { let h = q[0] / 60 + 0.04; if let l = runs.last?.last, h - l.0 <= 0.8 { runs[runs.count - 1].append((h, q[1])) } else { runs.append([(h, q[1])]) } }
            for r in runs where r.count > 1 {
                var p = Path(); p.addLines(r.map { P($0.0, far($0.1)) }); var a = p
                a.addArc(center: mid, radius: R * 0.565, startAngle: .radians(ang(r[r.count - 1].0)), endAngle: .radians(ang(r[0].0)), clockwise: true); a.closeSubpath()
                g.fill(a, with: .radialGradient(Gradient(colors: [ink.heart.a(0.12), ink.heart.a(0.85)]), center: mid, startRadius: R * 0.565, endRadius: R * 0.77))
                g.stroke(p, with: .color(ink.heart2.c), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
            }
            for s in f.sport where s.count > 1 { g.stroke(ring(0.787, s[0], s[0] + max(0.25, s[1] / 60)), with: .color(ink.fit2.c), style: StrokeStyle(lineWidth: 5, lineCap: .round)) }
        }
        if let n = f.night, n.day == VDay.name(now) { for s in n.segs where s.count > 2 { g.stroke(ring(0.515, s[0], s[1] + 0.015), with: .color(ink.stages[max(0, min(3, Int(s[2])))].c), lineWidth: R * 0.062) } }
        if let off = f.bed?.off {
            let o = (off + 24).truncatingRemainder(dividingBy: 24), b = o < hour - 12 ? o + 24 : o, q = P(o, 0.895)
            if b > hour { g.stroke(ring(0.8, hour, b), with: .color(ink.sleep2.a(0.8)), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1.5, 6])) }
            glow(&g, q.x, q.y, 22, ink.sleep, 0.55); dot(&g, q, 6.5, ink.sleep2.c); dot(&g, CGPoint(x: q.x + 3, y: q.y - 2), 5.2, ink.card2.c)
        }
        let tip = P(hour, 0.97); line(&g, [P(hour, 0.47), tip], ink.ink.a(0.9), 2); glow(&g, tip.x, tip.y, 16, ink.accent, 0.7); dot(&g, tip, 4.6, ink.accent.c)
        for i in [0, 6, 12, 18] { g.draw(Text("\(i)").font(.system(size: 11.5, weight: .semibold)).foregroundColor(ink.ink3.c), at: P(Double(i), 0.435)) }
    }
}
