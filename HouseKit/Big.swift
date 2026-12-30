import SwiftUI
import WidgetKit

// The big widgets with every control (numbers 11, 15, 16 and 17 of the samples) and the small one for the dryer's water (number 1).

struct HBig: View {
    let kind: HKind, f: HFeed
    var now = Date(), flat = false, armed: Set<String> = []

    // MARK: small helpers

    private var l: HLight { f.lights.first ?? HLight(name: "Light") }
    private var ink: Color { .white }
    private var dim: Color { .white.opacity(0.68) }
    private var pad: Color { .white.opacity(flat ? 0.14 : 0.13) }
    private var tileBack: Color { flat ? .white.opacity(0.08) : HColor.hex(0x25292E) }
    private let water = HColor.hex(0x4C9BF5), red = HColor.hex(0xE5534B), mint = HColor.hex(0x7FD8B0), sky = HColor.hex(0x8DB8F5), tube = HColor.hex(0xE33127)
    private func tone(_ c: Color) -> Color { flat ? .white : c }

    private func t(_ s: String, _ size: CGFloat = 13, _ w: Font.Weight = .bold) -> some View { Text(s).font(.system(size: size, weight: w)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6) }
    private func i(_ s: String, _ size: CGFloat = 15) -> some View { Image(systemName: s).font(.system(size: size, weight: .semibold)) }

    /// A button with a face. Without a path it is only the face, dimmed: nothing to tap right now.
    @ViewBuilder private func key<L: View>(_ path: String?, _ say: String, on: Bool = false, fill: Color = .white, front: Color = HColor.dark, h: CGFloat = 36, r: CGFloat = 12, @ViewBuilder _ label: () -> L) -> some View {
        let face = label().foregroundStyle(on && !flat ? front : ink).padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: h - 6, maxHeight: h + 4)
            .background(on ? (flat ? Color.white.opacity(0.36) : fill) : pad, in: RoundedRectangle(cornerRadius: r, style: .continuous))
        if let path { HKey(press: HPress(path: path), say: say) { face } } else { face.opacity(0.4).accessibilityLabel(say) }
    }
    private func pair(_ symbol: String, _ text: String, _ size: CGFloat = 13) -> some View { HStack(spacing: 4) { i(symbol, size + 1); t(text, size) } }
    private func toggle(_ path: String, _ say: String, _ on: Bool, _ c: Color = HColor.hex(0x43B56C)) -> some View {
        HKey(press: HPress(path: path), say: say + (on ? ", on" : ", off")) {
            Capsule().fill(on ? (flat ? Color.white.opacity(0.5) : c) : .white.opacity(0.2)).frame(width: 46, height: 28)
                .overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).frame(width: 24, height: 24).padding(2) }
        }
    }
    private func bar(_ p: Double, _ c: Color, _ h: CGFloat = 14) -> some View {
        GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(.white.opacity(0.16)); if p > 0 { Capsule().fill(tone(c)).frame(width: max(h, g.size.width * min(1, p / 100))) } } }.frame(height: h)
    }
    private func head<R: View>(_ symbol: String, _ title: String, _ c: Color, @ViewBuilder _ right: () -> R) -> some View {
        HStack(spacing: 5) { i(symbol, 16).foregroundStyle(tone(c)); t(title, 14, .heavy); Spacer(minLength: 2); right() }.foregroundStyle(ink).frame(height: 28)
    }
    private func tile<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6, content: c).padding(9).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(tileBack, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: light

    private func lamp(_ q: String) -> String { "light/0/set?" + q }
    private func less(_ v: Int, _ low: Int) -> Int { max(low, v > 20 ? v - 20 : v > 10 ? 10 : v > 5 ? 5 : low) }
    private func more(_ v: Int) -> Int { min(100, v < 5 ? 5 : v < 10 ? 10 : v < 20 ? 20 : v + 20) }
    private var warm: Color { HColor.white(l.temp ?? 40) }
    private var ring: HRing { l.ring ?? HRing(on: false, hue: 0, sat: 0, bright: 0) }
    private func mainKey(_ h: CGFloat = 36, _ size: CGFloat = 12) -> some View {
        key(lamp("main=\(l.lit ? 0 : 1)"), "Main light, " + (l.lit ? "on" : "off"), on: l.lit, fill: warm, h: h) { pair(l.lit ? "lightbulb.fill" : "lightbulb", "Main", size) }
    }
    private func backKey(_ h: CGFloat = 36, _ size: CGFloat = 12) -> some View {
        key(l.ring == nil ? nil : lamp("ring=\(ring.on ? 0 : 1)"), "Background light, " + (ring.on ? "on" : "off"), on: ring.on, fill: HColor.ring(ring), front: HColor.on(ring), h: h) { pair("light.recessed.3.fill", "Back", size) }
    }
    /// From warm to cold. Widgets know no sliding, so it is a row of places to tap.
    private func strip(_ n: Int = 5, _ h: CGFloat = 32) -> some View {
        let all = (0..<n).map { $0 * 100 / (n - 1) }, here = all.min { abs($0 - (l.temp ?? 40)) < abs($1 - (l.temp ?? 40)) }
        return HStack(spacing: 0) {
            ForEach(all, id: \.self) { v in
                HKey(press: HPress(path: lamp("temp=\(v)")), say: "Warm to cold, \(v)%") {
                    ZStack { Rectangle().fill(.white.opacity(0.02)); if l.lit && v == here { Circle().fill(.white).frame(width: 20, height: 20).overlay { Circle().strokeBorder(HColor.hex(0x23262B), lineWidth: 4) } } }
                }
            }
        }
        .frame(minHeight: h - 4, maxHeight: h + 2)
        .background(LinearGradient(colors: flat ? [.white.opacity(0.12), .white.opacity(0.42)] : [0, 28, 55, 78, 100].map(HColor.white), startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    private func steps(_ v: Int, _ q: String, _ symbol: String, _ say: String, _ h: CGFloat = 34) -> some View {
        HStack(spacing: 0) {
            HKey(press: HPress(path: lamp("\(q)=\(less(v, 1))")), say: say + " less") { i("minus", 14).frame(maxWidth: .infinity, maxHeight: .infinity) }
            HStack(spacing: 3) { i(symbol, 11); t("\(v)%") }.fixedSize().accessibilityLabel("\(say) \(v)%")
            HKey(press: HPress(path: lamp("\(q)=\(more(v))")), say: say + " more") { i("plus", 14).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }.foregroundStyle(ink).frame(minHeight: h - 6, maxHeight: h + 4).background(pad, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    private static let hues = hSwatches.filter { $0.name != "Yellow" }
    private func colours(_ h: CGFloat = 30) -> some View {
        HStack(spacing: 0) {
            ForEach(Self.hues, id: \.hue) { s in
                let here = ring.on && abs(ring.hue - s.hue) < 8
                HKey(press: HPress(path: lamp("hue=\(s.hue)&sat=100")), say: s.name) {
                    Circle().fill(Color(hue: Double(s.hue) / 360, saturation: 0.85, brightness: 1).opacity(flat ? 0.5 : 1)).frame(width: 20, height: 20)
                        .overlay { if here { Circle().strokeBorder(.white, lineWidth: 2.5).frame(width: 27, height: 27) } }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }.frame(minHeight: h - 3, maxHeight: h + 2)
    }

    // MARK: TV

    private var tvOn: Bool { f.tv.on == true }
    private var tvPath: String { tvOn ? "off" : "on" }
    private func youtube(_ h: CGFloat = 40, _ size: CGFloat = 14, _ r: CGFloat = 12) -> some View {
        key("tv/open/youtube.leanback.v4", "Open YouTube", on: true, fill: tube, front: .white, h: h, r: r) { pair("play.rectangle.fill", "YouTube", size) }
    }
    private func volume(_ h: CGFloat = 40) -> some View {
        let v = f.tv.volume ?? 0, on = tvOn && f.tv.volume != nil, quiet = f.tv.muted == true
        return Group {
            if on {
                HStack(spacing: 0) {
                    HKey(press: HPress(path: "tv/volume/\(max(0, v - 2))"), say: "Quieter") { i("minus", 14).frame(maxWidth: .infinity, maxHeight: .infinity) }
                    HKey(press: HPress(path: "tv/mute/\(quiet ? 0 : 1)"), say: quiet ? "Sound on" : "Sound off") { HStack(spacing: 3) { i(quiet ? "speaker.slash.fill" : "speaker.wave.2.fill", 13); t("\(v)", 14) }.frame(maxWidth: .infinity, maxHeight: .infinity) }
                    HKey(press: HPress(path: "tv/volume/\(min(100, v + 2))"), say: "Louder") { i("plus", 14).frame(maxWidth: .infinity, maxHeight: .infinity) }
                }
            } else { HStack(spacing: 5) { i("speaker.fill", 13); t(tvOn ? "Waking up" : "TV is off", 12) }.opacity(0.5).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }.foregroundStyle(ink).frame(minHeight: h - 6, maxHeight: h + 6).background(pad, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    private func app(_ a: HApp) -> some View {
        key("tv/open/" + a.id, "Open " + a.name, h: 44) { VStack(spacing: 2) { i(a.symbol, 15); t(a.label, 11) } }
    }

    // MARK: dryer

    private var d: HDryer? { f.dryer?.state == "ok" ? f.dryer : nil }
    private var full: Bool { d?.tank == true }
    private var level: Double { full ? 100 : Double(d?.water ?? 0) }
    private var wet: Color { full ? red : water }
    /// The dryer says only full or not full. The number is what the Pi has learned, so it is always "about".
    private var waterText: String { d == nil ? "No answer" : full ? "Full, empty it" : d?.water.map { "about \($0)%" } ?? "Not full" }
    private var waterShort: String { d == nil ? "–" : full ? "Full" : d?.water.map { "~\($0)%" } ?? "OK" }
    private var dryerText: String { f.dryer.map { HText.dryer($0, now) } ?? "No answer" }
    /// Short enough for the corner of a tile.
    private var dryerShort: String { guard let d else { return "–" }; return d.run == "pause" ? "Paused" : d.running == true ? HText.minutes(d, now).map { $0 >= 60 ? "\($0 / 60) h \($0 % 60)" : "\($0) min" } ?? "On" : d.on == true ? "On" : "Off" }
    private func dryerKeys(_ h: CGFloat = 36, words: Bool = false) -> some View {
        Group {
            if let d, d.on == true || d.running == true || d.run == "pause", d.remote == true {
                let run = d.running == true, wait = d.run == "pause", sure = armed.contains("dryer")
                HStack(spacing: 6) {
                    key(run ? "dryer/pause" : wait ? "dryer/resume" : "dryer/start", run ? "Pause the dryer" : wait ? "Dryer goes on" : "Start the dryer", h: h) { pair(run ? "pause.fill" : "play.fill", run ? "Pause" : wait ? "Go on" : "Start", 12.5) }
                    if run || wait {
                        // stopping loses the programme, so it needs a second tap
                        key(sure ? "dryer/stop" : "arm/dryer", sure ? "Really stop the dryer" : "Stop the dryer", on: sure, fill: HColor.amber, h: h) { if sure { t("Sure?", 12.5) } else if words { pair("stop.fill", "Stop", 12.5) } else { i("stop.fill", 14) } }.frame(maxWidth: words ? .infinity : 50)
                    }
                }
            } else {
                Text(d == nil ? "The dryer does not answer" : d?.on == true || d?.running == true ? "Press Smart Control on the dryer" : "Switch it on at the dryer, then press Smart Control").font(.system(size: 11, weight: .semibold)).foregroundStyle(dim).lineLimit(2).minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, minHeight: h - 6, maxHeight: h + 4, alignment: .leading)
            }
        }
    }
    private func drum(_ h: CGFloat = 32, _ text: String? = "Drum light") -> some View {
        let on = d?.drumlight == true
        return key(d == nil ? nil : "dryer/light/" + (on ? "Off" : "On"), "Drum light, " + (on ? "on" : "off"), on: on, fill: HColor.amber, h: h) { if let text { pair(on ? "lightbulb.fill" : "lightbulb", text, 12) } else { i(on ? "lightbulb.fill" : "lightbulb") } }
    }
    private func waterRow(_ h: CGFloat = 14) -> some View {
        VStack(spacing: 5) {
            HStack { t("Water", 12, .semibold).foregroundStyle(dim); Spacer(minLength: 4); t(waterText, 12).foregroundStyle(full && !flat ? HColor.hex(0xFF9A93) : ink) }.frame(height: 15)
            bar(level, wet, h)
        }.accessibilityElement(children: .ignore).accessibilityLabel("Water tank, " + waterText)
    }

    // MARK: dishwasher and Pis

    private var dishBusy: Bool { ["run", "later", "pause", "done", "help"].contains(f.dish.state) }
    private var dishShort: String {
        switch f.dish.state {
        case "run": f.dish.end.map { let m = max(0, Int(($0 - now.timeIntervalSince1970) / 60 + 0.5)); return m >= 60 ? "\(m / 60) h \(m % 60)" : "\(m) min" } ?? "On"
        case "pause": "Paused"
        case "done": "Done"
        case "ready": "On"
        case "off": "Off"
        default: ""
        }
    }
    private var dishNote: String { f.dish.program ?? (f.dish.state == "ready" ? (f.dish.remote == true ? "Ready to start" : "Remote Start is off") : f.dish.state == "off" ? "Ready" : f.dish.state == "done" ? "You can empty it" : f.dish.state == "setup" ? "Not connected yet" : " ") }
    /// The note under the big words, when it says something else than they do.
    private var dishMore: String { dishNote == HText.dish(f.dish, now) ? " " : dishNote }
    @ViewBuilder private func dishKey(_ h: CGFloat = 36) -> some View {
        if let a = f.dish.next { HKey(press: a.press, say: "Dishwasher, " + a.name) { t(a.name, 12.5).foregroundStyle(ink).padding(.horizontal, 5).frame(maxWidth: .infinity, minHeight: h - 6, maxHeight: h + 4).background(pad, in: RoundedRectangle(cornerRadius: 12, style: .continuous)) } }
        else if ["setup", "waiting"].contains(f.dish.state) { Link(destination: URL(string: "myhome://dish")!) { t("Connect", 12.5).foregroundStyle(ink).frame(maxWidth: .infinity, minHeight: h - 6, maxHeight: h + 4).background(pad, in: RoundedRectangle(cornerRadius: 12, style: .continuous)) } }
    }
    @ViewBuilder private func dishOff(_ h: CGFloat = 36) -> some View {
        if f.dish.state == "ready", f.dish.next?.press.path != "dish/off" { key("dish/off", "Dishwasher off", h: h) { pair("power", "Switch off", 12.5) } }
    }
    private func pi(_ p: HPi, _ size: CGFloat = 12) -> some View {
        HStack(spacing: 5) { Circle().fill(p.on ? tone(HColor.hex(0x55C27A)) : tone(red)).frame(width: 7, height: 7); t(p.name + (p.on ? " \(p.temp ?? 0)°" : " off"), size) }.foregroundStyle(ink).frame(maxWidth: .infinity)
    }
    private func pis(_ size: CGFloat = 12) -> some View { Link(destination: URL(string: "myhome://pi")!) { HStack(spacing: 4) { ForEach(f.pis) { pi($0, size) } } } }

    // MARK: faces

    var body: some View {
        switch kind {
        case .water: waterSmall
        case .squares: squares.padding(12)
        case .every: every.padding(12)
        case .remote: remote.padding(14)
        default: house
        }
    }

    /// Number 1
    private var waterSmall: some View {
        HStack(spacing: 14) {
            GeometryReader { g in
                RoundedRectangle(cornerRadius: 15, style: .continuous).fill(.white.opacity(0.16))
                    .overlay(alignment: .bottom) { Rectangle().fill(tone(wet)).frame(height: g.size.height * level / 100) }
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            }.frame(width: 38)
            VStack(alignment: .leading, spacing: 1) {
                i("drop.fill", 25).foregroundStyle(tone(wet))
                Spacer(minLength: 0)
                t(full || d == nil ? "Water tank" : d?.water == nil ? "Dryer water" : "about", 12, .semibold).foregroundStyle(dim)
                t(full ? "Full" : d == nil ? "No answer" : d?.water.map { "\($0)%" } ?? "OK", 34, .heavy)
                t(full ? "Empty it now" : d == nil ? "Dryer" : d?.water == nil ? "Not full" : "Dryer water", 12, .semibold).foregroundStyle(dim)
            }.foregroundStyle(ink).frame(maxWidth: .infinity, alignment: .leading)
        }.padding(16).accessibilityElement(children: .ignore).accessibilityLabel("Dryer water tank, " + waterText)
    }

    /// Number 11
    private var squares: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                tile {
                    head("lightbulb.fill", "Light", HColor.amber) { t(l.on == nil ? "No answer" : l.lit ? "\(l.bright ?? 100)%" : "Off", 12, .semibold).foregroundStyle(dim) }
                    HStack(spacing: 6) { mainKey(); backKey() }
                    strip()
                    steps(l.bright ?? 100, "bright", "sun.max.fill", "Brightness")
                }
                tile {
                    head("tv.fill", "TV", sky) { toggle(tvPath, "TV", tvOn) }
                    youtube(46, 15); Spacer(minLength: 0); volume(46)
                }
            }
            GridRow {
                tile {
                    head("dryer.fill", "Dryer", full ? red : water) { t(dryerShort, 12, .semibold).foregroundStyle(dim) }
                    waterRow(); Spacer(minLength: 0); dryerKeys(); drum()
                }
                tile {
                    head("dishwasher.fill", "Dishes", mint) { t(dishShort, 12, .semibold).foregroundStyle(dim) }
                    VStack(alignment: .leading, spacing: 5) { t(dishNote, 12, .semibold).foregroundStyle(dim); bar(f.dish.state == "run" ? f.dish.progress ?? 0 : 0, mint) }
                    Spacer(minLength: 0); dishKey(); pis(10).frame(height: 28)
                }
            }
        }
    }

    /// Number 15
    private var every: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                tile {
                    head("lightbulb.fill", "Light", HColor.amber) { if l.on == nil { t("No answer", 12, .semibold).foregroundStyle(dim) } }
                    HStack { t("Main"); Spacer(minLength: 2); toggle(lamp("main=\(l.lit ? 0 : 1)"), "Main light", l.lit, HColor.hex(0xE0A23A)) }.foregroundStyle(ink)
                    strip(); steps(l.bright ?? 100, "bright", "sun.max.fill", "Brightness")
                    Spacer(minLength: 0)
                    HStack { t("Background"); Spacer(minLength: 2); toggle(lamp("ring=\(ring.on ? 0 : 1)"), "Background light", ring.on, HColor.ring(ring)) }.foregroundStyle(ink)
                    colours(); steps(ring.bright, "glow", "light.recessed.3.fill", "Background brightness")
                }
                tile {
                    head("tv.fill", "TV", sky) { toggle(tvPath, "TV", tvOn) }
                    youtube(50, 16); volume(44)
                    Spacer(minLength: 0)
                    let more = Array(f.tv.buttons.dropFirst().prefix(3))                    // two side by side, the third under them
                    HStack(spacing: 6) { ForEach(more.prefix(2)) { app($0) } }
                    if more.count > 2 { app(more[2]) }
                }
            }.frame(maxHeight: .infinity)
            HStack(spacing: 8) {
                tile {
                    head("dryer.fill", "Dryer", full ? red : water) { t(dryerShort, 12, .semibold).foregroundStyle(dim) }
                    waterRow(); dryerKeys(38)
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        ForEach(["Less", "Normal", "More"], id: \.self) { v in
                            key(d?.remote == true ? "dryer/dry/" + v : nil, "Dryness " + v, on: d?.dry == v, fill: HColor.hex(0xE9EEF4), h: 32, r: 10) { t(v, 11.5) }
                        }
                    }
                    drum()
                }
                tile {
                    head("dishwasher.fill", "Dishwasher", mint) { EmptyView() }
                    t(HText.dish(f.dish, now), 17, .heavy).foregroundStyle(ink).frame(height: 21)
                    VStack(alignment: .leading, spacing: 5) { t(dishMore, 12, .semibold).foregroundStyle(dim); bar(f.dish.state == "run" ? f.dish.progress ?? 0 : 0, mint) }
                    Spacer(minLength: 0); dishKey(38); dishOff(34)
                }
            }.frame(height: 216)
            pis().frame(height: 30).padding(.horizontal, 10).background(tileBack, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
    }

    /// Number 16
    private var remote: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                VStack(spacing: 8) {
                    backKey(46, 12)
                    let at = Self.hues.firstIndex { abs($0.hue - ring.hue) < 8 } ?? -1, next = Self.hues[(at + 1) % Self.hues.count]
                    key(lamp("hue=\(next.hue)&sat=100"), "Next background colour, " + next.name, h: 46) { pair("paintpalette.fill", "Colour", 12) }
                    steps(ring.bright, "glow", "light.recessed.3", "Background brightness", 40)
                }.frame(width: 104)
                wheel.frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
            }.layoutPriority(1)
            HStack(spacing: 10) {
                let v = f.tv.volume ?? 0, on = tvOn && f.tv.volume != nil
                VStack(spacing: 0) {
                    if on { HKey(press: HPress(path: "tv/volume/\(min(100, v + 2))"), say: "Louder") { i("plus", 18).frame(maxWidth: .infinity, maxHeight: .infinity) } } else { i("plus", 18).opacity(0.35).frame(maxHeight: .infinity) }
                    t(on ? "\(v)" : "–", 16, .heavy)
                    if on { HKey(press: HPress(path: "tv/volume/\(max(0, v - 2))"), say: "Quieter") { i("minus", 18).frame(maxWidth: .infinity, maxHeight: .infinity) } } else { i("minus", 18).opacity(0.35).frame(maxHeight: .infinity) }
                }.foregroundStyle(ink).frame(width: 58).background(pad, in: Capsule())
                VStack(spacing: 10) {
                    youtube(58, 19, 20)
                    HStack(spacing: 10) {
                        key(tvPath, "TV, " + (tvOn ? "on" : "off"), on: tvOn, fill: mint, h: 52, r: 20) { pair("power", tvOn ? "Turn TV off" : "Turn TV on", 14) }
                        key(on ? "tv/mute/\(f.tv.muted == true ? 0 : 1)" : nil, f.tv.muted == true ? "Sound on" : "Sound off", on: on && f.tv.muted == true, h: 52, r: 20) { i(f.tv.muted == true ? "speaker.slash.fill" : "speaker.wave.2.fill", 18) }.frame(width: 70)
                    }
                }
            }.frame(minHeight: 108, maxHeight: 124)
            VStack(spacing: 8) {
                HStack { t("Dryer", 16, .heavy); Spacer(); t(dryerText, 13).foregroundStyle(dim) }.foregroundStyle(ink)
                Spacer(minLength: 0)
                HStack { t("Water tank", 12, .semibold).foregroundStyle(dim); Spacer(); t(waterText, 13).foregroundStyle(full && !flat ? HColor.hex(0xFF9A93) : ink) }
                HStack(spacing: 4) { ForEach(0..<10, id: \.self) { n in RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Double(n) * 10 + 5 <= level ? tone(wet) : .white.opacity(0.16)) } }.frame(height: 18).accessibilityHidden(true)
                Spacer(minLength: 0)
                HStack(spacing: 8) { dryerKeys(40, words: true); drum(40, nil).frame(width: 52) }
            }.padding(13).frame(maxHeight: .infinity).background(flat ? Color.white.opacity(0.08) : HColor.hex(0x17181B), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
    /// Top brighter, bottom darker, left warmer, right colder, the middle switches.
    private var wheel: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height), b = l.bright ?? 100, c = l.temp ?? 40, front = l.lit && !flat ? HColor.hex(0x2B2115) : Color.white
            let turn = AngularGradient(stops: [.init(color: HColor.white(0), location: 0), .init(color: HColor.white(55), location: 0.25), .init(color: HColor.white(100), location: 0.5), .init(color: HColor.white(60), location: 0.75), .init(color: HColor.white(0), location: 1)], center: .center, startAngle: .degrees(180), endAngle: .degrees(540))
            ZStack {
                if l.lit && !flat { Circle().fill(turn) } else { Circle().fill(.white.opacity(l.lit ? 0.32 : 0.18)) }
                Group {
                    HKey(press: HPress(path: lamp("bright=\(more(b))")), say: "Brighter") { i("plus", 21).frame(width: s * 0.34, height: s * 0.27) }.offset(y: -s * 0.355)
                    HKey(press: HPress(path: lamp("bright=\(less(b, 1))")), say: "Darker") { i("minus", 21).frame(width: s * 0.34, height: s * 0.27) }.offset(y: s * 0.355)
                    HKey(press: HPress(path: lamp("temp=\(max(0, c - 20))")), say: "Warmer") { i("flame.fill", 19).frame(width: s * 0.27, height: s * 0.34) }.offset(x: -s * 0.355)
                    HKey(press: HPress(path: lamp("temp=\(min(100, c + 20))")), say: "Colder") { i("snowflake", 20).frame(width: s * 0.27, height: s * 0.34) }.offset(x: s * 0.355)
                }.foregroundStyle(front)
                HKey(press: HPress(path: lamp("main=\(l.lit ? 0 : 1)")), say: "Main light, " + (l.lit ? "on" : "off")) {
                    VStack(spacing: 2) { i(l.lit ? "lightbulb.fill" : "lightbulb", 25).foregroundStyle(l.lit ? tone(warm) : dim); t(l.on == nil ? "–" : l.lit ? "\(b)%" : "Off", 16, .heavy).foregroundStyle(ink) }
                        .frame(width: s * 0.43, height: s * 0.43).background(flat ? Color.black.opacity(0.45) : HColor.hex(0x26282D), in: Circle())
                }
            }.frame(width: s, height: s).position(x: g.size.width / 2, y: g.size.height / 2)
        }
    }

    /// Number 17
    private var house: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, roof = h * 0.145, low = h * 0.36
            VStack(spacing: 0) {
                ZStack(alignment: .bottom) { Roof().fill(flat ? Color.white.opacity(0.16) : HColor.hex(0x8A4B3C)); pis(11).frame(width: w * 0.6).padding(.bottom, 9) }.frame(height: roof).padding(.top, 6).padding(.horizontal, 5)
                VStack(spacing: 6) {
                    living.frame(maxHeight: .infinity)
                    HStack(spacing: 6) { laundry; kitchen.frame(width: w * 0.36) }.frame(height: low)
                }
                .padding(6).background(flat ? Color.white.opacity(0.06) : HColor.hex(0x0C1424), in: UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20, style: .continuous))
                .padding(.horizontal, 12).padding(.bottom, 12)
            }
        }
    }
    private var living: some View {
        let wall: LinearGradient = ring.on && !flat ? LinearGradient(colors: [Color(hue: Double(ring.hue % 360) / 360, saturation: 0.85, brightness: 0.62), Color(hue: Double(ring.hue % 360) / 360, saturation: 0.85, brightness: 0.32)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [flat ? .white.opacity(ring.on ? 0.2 : 0.08) : HColor.hex(0x26334C)], startPoint: .top, endPoint: .bottom)
        let glass = Color.black.opacity(0.34)
        return HStack(spacing: 10) {
            VStack(spacing: 6) {
                Spacer(minLength: 34)
                HStack(spacing: 6) { mainKey(); backKey() }.background(glass, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                strip()
                steps(l.bright ?? 100, "bright", "sun.max.fill", "Brightness").background(glass, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                colours()
            }
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    if l.lit { Beam().fill(LinearGradient(colors: [tone(warm).opacity(0.75 * Double(l.bright ?? 100) / 100), .clear], startPoint: .top, endPoint: .bottom)).padding(.top, 20).padding(.horizontal, -6) }
                    VStack(spacing: 0) { Rectangle().fill(.white.opacity(0.5)).frame(width: 3, height: 9); UnevenRoundedRectangle(topLeadingRadius: 15, bottomLeadingRadius: 3, bottomTrailingRadius: 3, topTrailingRadius: 15).fill(l.lit ? tone(warm) : .white.opacity(0.25)).frame(width: 58, height: 15) }
                }.padding(.top, -9)
            }
            VStack(spacing: 6) {
                VStack(spacing: 3) { i(tvOn ? "tv.fill" : "tv", 26); t(tvOn ? "TV is on" : "TV is off", 14, .heavy) }.foregroundStyle(ink.opacity(tvOn ? 1 : 0.6))
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(flat ? Color.white.opacity(tvOn ? 0.3 : 0.08) : tvOn ? HColor.hex(0x2F6FC9) : HColor.hex(0x10151F), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.black.opacity(0.75), lineWidth: 4) }
                key(tvPath, "TV, " + (tvOn ? "on" : "off")) { pair("power", tvOn ? "Switch off" : "Switch on", 12.5) }.background(glass, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                youtube(38); volume(38).background(glass, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }.padding(9).background(wall, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
    private var laundry: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { t("Dryer", 14, .heavy); Spacer(minLength: 4); t(dryerShort, 12) }.foregroundStyle(ink)
            HStack(spacing: 10) {
                GeometryReader { g in
                    let s = min(g.size.width, g.size.height)
                    Circle().fill(d?.drumlight == true && !flat ? HColor.hex(0x6B5A35) : .black.opacity(0.45))
                        .overlay(alignment: .bottom) { Rectangle().fill(tone(wet).opacity(flat ? 0.45 : 1)).frame(height: s * level / 100) }.clipShape(Circle())
                        .overlay { Circle().strokeBorder(flat ? Color.white.opacity(0.7) : HColor.hex(0xDCE4EE), lineWidth: 6) }
                        .overlay { t(waterShort, 15, .heavy).foregroundStyle(ink).padding(.horizontal, 9) }.frame(width: s, height: s).position(x: g.size.width / 2, y: g.size.height / 2)
                }.frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 6) {
                    Text(full ? "Empty the water tank" : "Water in the tank").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(full ? ink : dim).lineLimit(2).minimumScaleFactor(0.8)
                    drum(34, nil)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxHeight: .infinity)
            dryerKeys(34)
        }.padding(9).background(flat ? Color.white.opacity(0.1) : HColor.hex(0x2C3F5E), in: UnevenRoundedRectangle(topLeadingRadius: 7, bottomLeadingRadius: 14, bottomTrailingRadius: 7, topTrailingRadius: 7, style: .continuous))
    }
    private var kitchen: some View {
        VStack(alignment: .leading, spacing: 6) {
            t("Dishwasher", 14, .heavy); t(HText.dish(f.dish, now), 15, .bold); t(dishMore, 11.5, .semibold).foregroundStyle(dim)
            bar(f.dish.state == "run" ? f.dish.progress ?? 0 : 0, mint, 11)
            Spacer(minLength: 0); dishKey(34); dishOff(34)
        }.foregroundStyle(ink).padding(9).frame(maxHeight: .infinity).background(flat ? Color.white.opacity(0.1) : HColor.hex(0x2F5250), in: UnevenRoundedRectangle(topLeadingRadius: 7, bottomLeadingRadius: 7, bottomTrailingRadius: 14, topTrailingRadius: 7, style: .continuous))
    }
}

private struct Roof: Shape { func path(in r: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: r.midX, y: r.minY + 4)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath() } } }
private struct Beam: Shape { func path(in r: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: r.midX - 24, y: r.minY)); p.addLine(to: CGPoint(x: r.midX + 24, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath() } } }

extension HKind {
    var big: Bool { [.water, .squares, .every, .remote, .house].contains(self) }
    /// What lies behind the widget.
    @ViewBuilder func back(_ f: HFeed?) -> some View {
        switch self {
        case .water: f?.dryer?.tank == true ? HColor.hex(0x3B1718) : HColor.hex(0x141A22)
        case .squares, .every: HColor.hex(0x14171B)
        case .remote: LinearGradient(colors: [HColor.hex(0x3A3D42), HColor.hex(0x232529)], startPoint: .top, endPoint: .bottom)
        case .house: HColor.hex(0x141E33)
        default: HColor.back
        }
    }
}
extension HDish {
    /// What a button can do right now.
    var next: (name: String, press: HPress)? {
        let first = programs?.first { $0.key.hasSuffix("Eco50") } ?? programs?.first
        return switch state {
        case "off": ("Switch on", HPress(path: "dish/on"))
        case "ready": remote == true && door != true && first != nil ? ("Start " + first!.name, HPress(path: "dish/start", program: first!.key)) : ("Switch off", HPress(path: "dish/off"))
        case "run": ("Pause", HPress(path: "dish/pause"))
        case "pause": ("Go on", HPress(path: "dish/resume"))
        case "done": ("Switch off", HPress(path: "dish/off"))
        default: nil
        }
    }
}
