import AVFoundation
import SwiftUI

/// The start screen (idea 7): one sentence that says what to do today, Bitcoin under the finger, tonight, the six rooms. It lies over the
/// pages, which are already loading behind it.
@MainActor final class Start: ObservableObject {
    @Published var got = NowGot(feed: WidgetPi.kept())
    @Published var seen = Set(UserDefaults.standard.array(forKey: "seen.two") as? [Int] ?? [])
    @Published var shut = UserDefaults.standard.bool(forKey: "shut.two")
    private(set) lazy var screen: UIViewController = { let c = UIHostingController(rootView: StartView(s: self)); c.view.backgroundColor = UIColor(Hue.ground)
        #if DEBUG
        c.view.isHidden = UserDefaults.standard.bool(forKey: "nostart")          // the tests of the pages
        #endif
        return c
    }()
    private var asking = false, tick: Task<Void, Never>?

    var on: Bool { !screen.view.isHidden }
    func show() {
        guard !on else { return }
        screen.view.alpha = 0; screen.view.isHidden = false; UIView.animate(withDuration: 0.2) { self.screen.view.alpha = 1 }
        AppDelegate.me?.shell.view.endEditing(true); load()
    }
    func hide() {
        guard on else { return }
        tick?.cancel()
        UIView.animate(withDuration: 0.2, animations: { self.screen.view.alpha = 0 }) { _ in self.screen.view.isHidden = true; self.screen.view.alpha = 1 }
    }
    /// The answer now, and every half minute while the screen is seen.
    func load() {
        tick?.cancel()
        tick = Task { while !Task.isCancelled, on, UIApplication.shared.applicationState != .background { got = await WidgetPi.now(within: 8); try? await Task.sleep(for: .seconds(30)) } }
    }
    func go(_ page: String) { Buzz.go("tick"); AppDelegate.me?.go("#" + page) }
    func open(_ n: Int) {
        seen.insert(n); UserDefaults.standard.set(Array(seen), forKey: "seen.two")
        switch n { case 1: go("night"); case 2, 3: go("slide"); case 4: go("film"); case 5: go("talk"); case 6: AppDelegate.me?.pi.sheet(WidgetsPage()); case 8: go("ask"); case 9: go("tm"); default: Buzz.go("tick") }
    }
    func close() { shut = true; UserDefaults.standard.set(true, forKey: "shut.two") }
}

struct StartView: View {
    @ObservedObject var s: Start
    static let new = ["Night Watch", "One slide", "Live trade", "The night in 10 seconds", "Talk to it", "Cockpit", "One clear answer", "Ask the Past", "Time Machine"]
    static let rooms = [("house", "Today", ""), ("cart", "Buy", "scan"), ("chart.bar", "Charts", "mkt"), ("bitcoinsign.circle", "Bitcoin", "path"), ("briefcase", "My money", "pf"), ("shield", "Safe", "mg")]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let f = s.got.feed { answer(f); if !s.shut { news }; ForEach(f.live ?? []) { t in button("slide") { TradeCard(t: t).modifier(Card()) } }; BtcCard(f: f); rows(f) } else { waiting }
                    Button { s.go("home") } label: { row("Everything about today", "news, chances, your money, all details", nil) }.buttonStyle(.plain).accessibilityIdentifier("today-details")
                }
                .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 20).frame(maxWidth: 620).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden).refreshable { s.got = await WidgetPi.now(within: 0) }
            bar
        }
        .foregroundStyle(Hue.ink).background(Hue.ground.ignoresSafeArea()).preferredColorScheme(.dark).dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func answer(_ f: NowFeed) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "en_GB")))).font(.system(size: 15)).foregroundStyle(Hue.mute)
            Text(f.head.t).font(.system(size: 39, weight: .bold)).tracking(-0.8).fixedSize(horizontal: false, vertical: true).foregroundStyle(f.head.kind == "smoke" ? Hue.down : f.head.kind == "quiet" ? Hue.ink : Hue.c(0xFFB45C)).accessibilityIdentifier("answer")
            Text(f.head.b).font(.system(size: 17)).foregroundStyle(Hue.soft).fixedSize(horizontal: false, vertical: true)
            ForEach(f.notes ?? [], id: \.self) { Label($0, systemImage: "exclamationmark.triangle").font(.system(size: 15)).foregroundStyle(Hue.c(0xFFC27A)) }
            if s.got.trouble != nil { Label("No connection to the Pi. This is from \(s.got.at == .distantPast ? "the last time" : s.got.at.formatted(date: .omitted, time: .shortened)).", systemImage: "wifi.slash").font(.system(size: 14)).foregroundStyle(Hue.c(0xFFC27A)) }
            if f.head.kind != "quiet", let page = f.head.page {
                Button { s.go(page == "slide" && f.head.k?.isEmpty == false ? "slide/" + f.head.k!.webSafe : page) } label: { Text(f.head.go ?? "Show me").font(.system(size: 18, weight: .bold)).foregroundStyle(Hue.c(0x1C0F00)).frame(maxWidth: .infinity, minHeight: 54).background(Hue.orange, in: Capsule()) }.buttonStyle(.plain).padding(.top, 4)
            }
        }
        .padding(.bottom, 2)
    }
    private var waiting: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(s.got.trouble == nil ? "One moment…" : s.got.trouble == .update ? "Update the BTC site." : "No connection to the Pi.").font(.system(size: 34, weight: .bold))
            Text(s.got.trouble == nil ? "I ask your Pi." : s.got.trouble == .update ? "This screen needs version 3.2 of the site at home. Everything else works." : "Is Tailscale on? I try again by myself.").foregroundStyle(Hue.soft)
        }
        .padding(.vertical, 30)
    }

    private var news: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text("NEW IN 2.0").font(.system(size: 13, weight: .bold)).foregroundStyle(Hue.orange); Spacer(); Button("Close") { withAnimation { s.close() } }.font(.system(size: 14, weight: .semibold)).foregroundStyle(Hue.mute).frame(minHeight: 32) }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Array(Self.new.enumerated()), id: \.offset) { i, name in
                        Button { s.open(i + 1) } label: {
                            HStack(spacing: 8) { Text("\(i + 1)").font(.system(size: 14, weight: .bold)).foregroundStyle(s.seen.contains(i + 1) ? Hue.soft : Hue.c(0x1C0F00)).frame(width: 28, height: 28).background(s.seen.contains(i + 1) ? Hue.c(0x33425A) : Hue.orange, in: Circle()); Text(name).font(.system(size: 15, weight: .semibold)) }
                                .padding(.leading, 6).padding(.trailing, 14).frame(height: 42).background(Hue.card2, in: Capsule())
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("new-\(i + 1)")
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).padding(.horizontal, -16)
        }
    }

    private func button(_ page: String, @ViewBuilder _ v: () -> some View) -> some View { Button { s.go(page) } label: { v() }.buttonStyle(.plain) }
    private func rows(_ f: NowFeed) -> some View {
        VStack(spacing: 14) {
            button("night") { row("Tonight", f.night.on ? "odds of a ring at night" : "the night alarm is off", f.night.on ? f.night.odds : "off") }.accessibilityIdentifier("tonight")
            if let n = f.film { button("film") { row("The night in 10 seconds", n.rang == 0 ? "quiet, nothing rang" : "\(n.rang) rang, \(n.sold) sold", "▶") } }
        }
    }
    private func row(_ a: String, _ b: String, _ c: String?) -> some View {
        HStack { VStack(alignment: .leading, spacing: 3) { Text(a).font(.system(size: 17, weight: .semibold)); Text(b).font(.system(size: 14)).foregroundStyle(Hue.mute) }; Spacer(minLength: 8); if let c { Text(c).font(.system(size: 19, weight: .bold)).monospacedDigit() } else { Image(systemName: "chevron.right").foregroundStyle(Hue.mute) } }
            .modifier(Card()).accessibilityElement(children: .combine)
    }

    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(Self.rooms, id: \.1) { r in
                Button { if !r.2.isEmpty { s.go(r.2) } } label: {
                    VStack(spacing: 4) { Image(systemName: r.0).font(.system(size: 20, weight: .medium)).frame(height: 24); Text(r.1).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8) }
                        .foregroundStyle(r.2.isEmpty ? Hue.orange : Hue.mute).frame(maxWidth: .infinity, minHeight: 50).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("room-" + r.1).accessibilityAddTraits(r.2.isEmpty ? .isSelected : [])
            }
        }
        .padding(.top, 6).background(Hue.ground).overlay(alignment: .top) { Rectangle().fill(Hue.rim).frame(height: 0.5) }
    }
}

struct Card: ViewModifier {
    func body(content: Content) -> some View { content.padding(15).frame(maxWidth: .infinity, alignment: .leading).background(Hue.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Hue.rim, lineWidth: 0.7)).contentShape(Rectangle()) }
}

/// Bitcoin: 72 hours in candles. The finger reads one of them.
struct BtcCard: View {
    let f: NowFeed
    @State private var finger: CGFloat?
    private let side: CGFloat = 56
    /// The last candle ends at the price of now.
    private var bars: [[Double]] {
        var b = (f.bars ?? []).filter { $0.count > 4 }
        if f.btc.p > 0, var l = b.popLast() { l[4] = f.btc.p; l[2] = max(l[2], f.btc.p); l[3] = min(l[3], f.btc.p); b.append(l) }
        return b
    }

    private func at(_ w: CGFloat) -> Int? { finger.map { max(0, min(bars.count - 1, Int($0 / max(1, (w - side)) * CGFloat(bars.count)))) } }
    private func said(_ w: CGFloat) -> String {
        guard let i = at(w), bars.indices.contains(i) else { return "Touch the chart and move your finger" }
        let b = bars[i], d = Date(timeIntervalSince1970: b[0])
        return "\(d.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "en_GB")))) \(d.formatted(date: .omitted, time: .shortened)): \(WText.price(b[4])), high \(WText.price(b[2])), low \(WText.price(b[3]))"
    }
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, i = at(w)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) { Text("Bitcoin").font(.system(size: 18, weight: .semibold)); Spacer(); Text(WText.change(f.btc.d, 1)).font(.system(size: 15, weight: .semibold)).foregroundStyle(Hue.tone(f.btc.d)); Text(WText.price(f.btc.p)).font(.system(size: 23, weight: .bold)) }.monospacedDigit()
                Text(said(w)).font(.system(size: 13.5)).foregroundStyle(i == nil ? Hue.mute : Hue.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
                Canvas { c, size in draw(&c, size, i) }.frame(height: 226).overlay(Finger(x: $finger))
                    .onChange(of: i) { _, n in if n != nil { Buzz.go("tick") } }
                    .accessibilityLabel("Bitcoin, 72 hourly candles").accessibilityIdentifier("candles")
            }
        }
        .frame(height: 288).modifier(Card())
    }
    private func draw(_ g: inout GraphicsContext, _ size: CGSize, _ sel: Int?) {
        guard bars.count > 1, let lo = bars.map({ $0[3] }).min(), let hi = bars.map({ $0[2] }).max(), hi > lo else { return }
        let w = size.width - side, h = size.height - 22, step = w / CGFloat(bars.count), wide = max(2, step * 0.62)
        func y(_ v: Double) -> CGFloat { 6 + (h - 12) * (hi - v) / (hi - lo) }
        // round prices at the side
        let raw = (hi - lo) / 3, mag = pow(10, floor(log10(raw))), unit = [1, 2, 5, 10].map { $0 * mag }.first { $0 >= raw } ?? raw, last = bars[bars.count - 1][4]
        for v in stride(from: (lo / unit).rounded(.up) * unit, through: hi, by: unit) {
            var p = Path(); p.move(to: CGPoint(x: 0, y: y(v))); p.addLine(to: CGPoint(x: w, y: y(v))); g.stroke(p, with: .color(.white.opacity(0.07)), lineWidth: 1)
            if abs(y(v) - y(last)) > 18 { g.draw(Text(WText.price(v)).font(.system(size: 12)).foregroundStyle(Hue.mute), at: CGPoint(x: w + 6, y: y(v)), anchor: .leading) }
        }
        var day = ""
        for (i, b) in bars.enumerated() {
            let x = step * (CGFloat(i) + 0.5), c = b[4] >= b[1] ? Hue.green : Hue.c(0xF0465B)
            var t = Path(); t.move(to: CGPoint(x: x, y: y(b[2]))); t.addLine(to: CGPoint(x: x, y: y(b[3]))); g.stroke(t, with: .color(c), lineWidth: 1)
            g.fill(Path(CGRect(x: x - wide / 2, y: y(max(b[1], b[4])), width: wide, height: max(1.2, abs(y(b[1]) - y(b[4]))))), with: .color(c))
            let d = Date(timeIntervalSince1970: b[0]), name = d.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "en_GB")))
            if name != day { if !day.isEmpty, x < w - 24 { g.draw(Text(name).font(.system(size: 12)).foregroundStyle(Hue.mute), at: CGPoint(x: x, y: size.height - 8)) }; day = name }
        }
        let tag = CGRect(x: w + 1, y: y(last) - 11, width: side - 1, height: 22)
        g.fill(Path(roundedRect: tag, cornerRadius: 6), with: .color(Hue.orange)); g.draw(Text(WText.price(last)).font(.system(size: 12, weight: .bold)).foregroundStyle(Hue.c(0x1C0F00)), at: CGPoint(x: tag.midX, y: tag.midY))
        if let i = sel, bars.indices.contains(i) {
            let x = step * (CGFloat(i) + 0.5); var p = Path(); p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: h)); g.stroke(p, with: .color(Hue.ink.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            let q = CGPoint(x: x, y: y(bars[i][4])); g.fill(Path(ellipseIn: CGRect(x: q.x - 4.5, y: q.y - 4.5, width: 9, height: 9)), with: .color(Hue.ink))
        }
    }
}

/// The finger on the chart: it reads after a short rest or when it moves sideways. Up and down still scrolls the page.
struct Finger: UIViewRepresentable {
    @Binding var x: CGFloat?
    func makeCoordinator() -> Hand { Hand() }
    func makeUIView(context: Context) -> UIView {
        let v = UIView(), h = context.coordinator, rest = UILongPressGestureRecognizer(target: h, action: #selector(Hand.moved)), side = UIPanGestureRecognizer(target: h, action: #selector(Hand.moved))
        rest.minimumPressDuration = 0.13; side.delegate = h; side.maximumNumberOfTouches = 1
        v.addGestureRecognizer(rest); v.addGestureRecognizer(side); h.say = { x = $0 }
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.say = { x = $0 } }

    @MainActor final class Hand: NSObject, UIGestureRecognizerDelegate {
        var say: (CGFloat?) -> Void = { _ in }
        @objc func moved(_ g: UIGestureRecognizer) { say(g.state == .began || g.state == .changed ? g.location(in: g.view).x : nil) }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return true }
            let v = p.velocity(in: p.view); return abs(v.x) > abs(v.y)
        }
    }
}

/// Small taps that the hand feels.
@MainActor enum Buzz {
    private static let tick = UISelectionFeedbackGenerator(), hit = UIImpactFeedbackGenerator(style: .heavy), note = UINotificationFeedbackGenerator()
    static func go(_ kind: String) { switch kind { case "good": note.notificationOccurred(.success); case "bad": note.notificationOccurred(.error); case "hit": hit.impactOccurred(); default: tick.selectionChanged() } }
}

/// The iPhone's own voice, in English and Arabic. A film that starts by itself respects the silent switch, a tap on Play is heard.
@MainActor enum Voice {
    private static let mouth = AVSpeechSynthesizer()
    static func say(_ text: String, _ lang: String, tapped: Bool) {
        mouth.stopSpeaking(at: .immediate); guard !text.isEmpty else { return }
        try? AVAudioSession.sharedInstance().setCategory(tapped ? .playback : .ambient, mode: tapped ? .spokenAudio : .default, options: tapped ? .duckOthers : [])
        let u = AVSpeechUtterance(string: text), v = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(lang) }
        u.voice = v.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: lang == "ar" ? "ar-001" : "en-GB")
        mouth.speak(u)
    }
}
