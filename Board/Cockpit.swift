import SwiftUI

/// The Cockpit (idea 6): a whole page of the home screen. What to do, Bitcoin, eight coins, the night alarm, four buttons.
struct CockpitTaps {
    var again: (AnyView) -> AnyView = { $0 }
    var night: (Bool) -> AnyView = { AnyView(NightKnob(on: $0)) }
}
struct NightKnob: View {
    let on: Bool
    var body: some View { Capsule().fill(on ? Hue.green : Hue.c(0x33425A)).frame(width: 52, height: 31).overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).padding(2.5) }.accessibilityHidden(true) }
}

struct CockpitBoard: View {
    let got: NowGot; var now = Date(), flat = false, taps = CockpitTaps()
    private var f: NowFeed? { got.feed }
    /// The words of the start screen, shorter: "Nothing to do today." -> "Nothing to do".
    private func title(_ h: NowHead) -> String { h.kind == "quiet" ? "Nothing to do" : h.t.hasSuffix(".") ? String(h.t.dropLast()) : h.t }
    private func under(_ h: NowHead) -> String { h.kind == "quiet" ? (f?.notes ?? []).first ?? "no crash, no smoke, all quiet" : h.b }
    private func card(_ c: Color, _ strong: Bool = false) -> Color { flat ? .white.opacity(strong ? 0.3 : 0.13) : c }

    var body: some View {
        if let f {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    Link(destination: WLink.page("start")) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title(f.head)).font(.system(size: 26, weight: .bold)).foregroundStyle(flat ? .white : f.head.kind == "smoke" ? Hue.down : f.head.kind == "quiet" ? Hue.ink : Hue.c(0xFFB45C)).lineLimit(2).minimumScaleFactor(0.75)
                            Text(under(f.head)).font(.system(size: 14)).foregroundStyle(flat ? .white.opacity(0.75) : Hue.mute).lineLimit(2).minimumScaleFactor(0.85)
                        }
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    taps.again(AnyView(Image(systemName: "arrow.clockwise").font(.system(size: 16, weight: .semibold)).foregroundStyle(Hue.ink).frame(width: 42, height: 42).background(card(Hue.card2), in: Circle()).accessibilityLabel("Refresh")))
                }
                Spacer(minLength: 8)
                Link(destination: WLink.page("path")) {
                    VStack(spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(WText.price(f.btc.p)).font(.system(size: 29, weight: .bold)).foregroundStyle(Hue.ink)
                            if let old = WText.age(got.at, now) { Text(old).font(.system(size: 12, weight: .medium)).foregroundStyle(Hue.c(0xFFC27A)) }
                            Spacer()
                            Text(WText.change(f.btc.d, 1)).font(.system(size: 19, weight: .bold)).foregroundStyle(flat ? .white : Hue.tone(f.btc.d))
                        }
                        .monospacedDigit()
                        BtcLine(bars: f.bars ?? [], flat: flat).frame(height: 66)
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel("Bitcoin \(WText.price(f.btc.p)), \(WText.change(f.btc.d, 1))")
                }
                Spacer(minLength: 8)
                VStack(spacing: 6) {
                    ForEach([0, 4], id: \.self) { r in
                        HStack(spacing: 6) {
                            ForEach(Array((f.tiles ?? []).dropFirst(r).prefix(4))) { t in
                                Link(destination: WLink.coin(t.k)) {
                                    VStack(alignment: .leading, spacing: 5) { Text(t.s).font(.system(size: 13, weight: .semibold)); Text(WText.change(t.d, 1)).font(.system(size: 14, weight: .bold)).monospacedDigit() }
                                        .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 9).frame(maxWidth: .infinity, minHeight: 54, maxHeight: 54, alignment: .leading)
                                        .background(flat ? .white.opacity(t.d < 0 ? 0.1 : 0.24) : Hue.tile(t.d), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                        }
                    }
                }
                Spacer(minLength: 8)
                HStack {
                    Link(destination: WLink.page("night")) { VStack(alignment: .leading, spacing: 2) { Text("Night alarm").font(.system(size: 16, weight: .semibold)).foregroundStyle(Hue.ink); Text(f.night.on ? "odds of a ring tonight: \(f.night.odds)" : "off, the iPhone stays quiet").font(.system(size: 13)).foregroundStyle(flat ? .white.opacity(0.75) : Hue.mute).lineLimit(1).minimumScaleFactor(0.8) } }
                    Spacer(minLength: 8)
                    taps.night(f.night.on)
                }
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    key("cart", "Buy list", "scan", true); key("mic", "Ask", "talk"); key("magnifyingglass", "Coin", "score"); key("bitcoinsign.circle", "Bitcoin", "path")
                }
            }
            .padding(18)
        } else { WEmpty(got: WGot(trouble: got.trouble ?? .line), style: WStyle()) }
    }
    private func key(_ symbol: String, _ name: String, _ page: String, _ hot: Bool = false) -> some View {
        Link(destination: WLink.page(page)) {
            VStack(spacing: 6) { Image(systemName: symbol).font(.system(size: 18, weight: .semibold)); Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8) }
                .foregroundStyle(hot && !flat ? Hue.c(0x1C0F00) : Hue.ink).frame(maxWidth: .infinity, minHeight: 62).background(card(hot ? Hue.orange : Hue.card2, hot), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// Bitcoin over 72 hours, as a line. A bar is time, open, high, low, close.
struct BtcLine: View {
    let bars: [[Double]]; var flat = false
    var body: some View {
        Canvas { g, size in
            let p = bars.compactMap { $0.count > 4 ? $0[4] : nil }
            guard p.count > 1, let lo = p.min(), let hi = p.max(), hi > lo else { return }
            var l = Path()
            for (i, v) in p.enumerated() { let q = CGPoint(x: size.width * CGFloat(i) / CGFloat(p.count - 1), y: 3 + (size.height - 6) * (hi - v) / (hi - lo)); i == 0 ? l.move(to: q) : l.addLine(to: q) }
            var a = l; a.addLine(to: CGPoint(x: size.width, y: size.height)); a.addLine(to: CGPoint(x: 0, y: size.height)); a.closeSubpath()
            let c = flat ? Color.white : Hue.orange
            g.fill(a, with: .color(c.opacity(0.17))); g.stroke(l, with: .color(c), style: StrokeStyle(lineWidth: 2.2, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
