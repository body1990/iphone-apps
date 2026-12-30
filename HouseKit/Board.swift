import SwiftUI
import WidgetKit

// The faces of the widgets. The app draws the same ones on its page "Widgets".

enum HKind: String, CaseIterable, Identifiable {
    case water, squares, every, remote, house, home, light, tv, dish, dryer, pi     // the newest first, so they are found
    var id: String { rawValue }
    var title: String { switch self { case .water: "Dryer water"; case .squares: "Four squares"; case .every: "Four squares, full page"; case .remote: "Remote control"; case .house: "My house"; case .home: "My Home"; case .light: "Light"; case .tv: "TV"; case .dish: "Dishwasher"; case .dryer: "Dryer"; case .pi: "Pis" } }
    var say: String {
        switch self {
        case .water: "NEW, number 1. How full the water tank of the dryer is. Red when it is full."
        case .squares: "NEW, number 11. Light, TV, dryer and dishwasher, every square with its controls."
        case .every: "NEW, number 15. Fills a whole page: both lights, colours, YouTube, sound, dryer, water level, dishwasher."
        case .remote: "NEW, number 16. Fills a whole page: a wheel for the light, big buttons for the TV, the dryer below."
        case .house: "NEW, number 17. Fills a whole page: your rooms, with the lamp, the TV, the dryer and the dishwasher."
        case .home: "Everything in one place: light, TV, dishwasher, dryer and both Pis."
        case .light: "Main lighting and secondary lighting: on, off, colour, brightness, moods."
        case .tv: "On, off, volume and your apps."
        case .dish: "How long it still runs. On, off, start, pause."
        case .dryer: "Is it running and how long still. Live, no fee."
        case .pi: "Temperature of both Pis, restart, ad blocker."
        }
    }
    var fams: [HFam] { switch self { case .home: [.medium, .large]; case .light: [.small, .medium, .large]; case .tv, .pi: [.small, .medium]; case .dish, .dryer, .water: [.small]; case .squares: [.large]; case .every, .remote, .house: [.page] } }
}
enum HFam: String { case small, medium, large, page, circle }

private struct HTapKey: EnvironmentKey { static let defaultValue: (HPress, AnyView) -> AnyView = { $1 } }
extension EnvironmentValues { var hTap: (HPress, AnyView) -> AnyView { get { self[HTapKey.self] } set { self[HTapKey.self] = newValue } } }

/// Something to tap. In a widget it is a button, in the pictures of the app only its face.
struct HKey<L: View>: View {
    let press: HPress, say: String
    @ViewBuilder var label: L
    @Environment(\.hTap) private var tap
    var body: some View { tap(press, AnyView(label.contentShape(Rectangle()).accessibilityElement(children: .ignore).accessibilityLabel(say))).buttonStyle(.plain) }
}

struct HTile: View {
    let symbol: String, title: String, sub: String, on: Bool, flat: Bool
    var fill = HColor.amber, ink = HColor.dark, tall = false
    var body: some View {
        let lit = on && !flat, front = lit ? ink : flat ? .white : HColor.ink
        let icon = Image(systemName: symbol).font(.system(size: tall ? 18 : 17, weight: .semibold)).foregroundStyle(front).frame(width: 24, height: 22)
        let words = VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(front)
            Text(sub).font(.system(size: 11.5, weight: .medium)).foregroundStyle(lit ? ink.opacity(0.8) : flat ? .white.opacity(0.75) : HColor.dim)
        }.lineLimit(1).minimumScaleFactor(0.72)
        Group {
            if tall { VStack(alignment: .leading, spacing: 3) { icon; Spacer(minLength: 0); words } } else { HStack(spacing: 7) { icon; words } }
        }
        .padding(.horizontal, 9).padding(.vertical, tall ? 8 : 0).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(lit ? AnyShapeStyle(fill) : AnyShapeStyle(Color.white.opacity(flat ? (on ? 0.32 : 0.1) : 0.09)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct HBoard: View {
    let kind: HKind, fam: HFam, got: HGot
    var now = Date(), flat = false, failed: String? = nil, armed: Set<String> = []

    private let gap: CGFloat = 8
    private var ink: Color { flat ? .white : HColor.ink }
    private var dim: Color { flat ? .white.opacity(0.7) : HColor.dim }
    private var pad: Color { .white.opacity(flat ? 0.12 : 0.09) }

    var body: some View {
        if fam == .circle { circle } else if let f = got.feed {
            Group {
                if kind.big { HBig(kind: kind, f: f, now: now, flat: flat, armed: armed) } else { switch (kind, fam) {
                case (.light, .small): lightSmall(f)
                case (.light, .medium): light(f)
                case (.light, _): lightLarge(f)
                case (.home, .large): VStack(spacing: gap) { light(f).frame(height: 134); tiles(f, 2, light: false) }
                case (.home, _): tiles(f, 3, light: true)
                case (.tv, .small): tvMain(f.tv)
                case (.tv, _): HStack(spacing: gap) { tvMain(f.tv); tvApps(f.tv) }
                case (.dish, _): dish(f.dish)
                case (.dryer, _): dryerSmall(f.dryer)
                case (.pi, .small): VStack(spacing: gap) { ForEach(f.pis) { piRow($0) } }
                case (.pi, _): HStack(spacing: gap) { ForEach(f.pis) { piColumn($0) } }
                default: EmptyView()
                } }
            }
            .padding(kind.big ? 0 : 12).frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) { if let t = note { Text(t).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(HColor.dark).lineLimit(2).multilineTextAlignment(.center).padding(.horizontal, 10).padding(.vertical, 5).background(HColor.ink, in: Capsule()).padding(6) } }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "wifi.slash").font(.system(size: 22, weight: .semibold)).foregroundStyle(flat ? .white : HColor.amber)
                Text("No connection").font(.system(size: 14, weight: .bold)).foregroundStyle(ink)
                Text("Switch Tailscale on").font(.system(size: 12)).foregroundStyle(dim)
                HKey(press: HPress(path: "again"), say: "Try again") { Text("Try again").font(.system(size: 13, weight: .semibold)).foregroundStyle(ink).padding(.horizontal, 14).frame(height: 32).background(pad, in: Capsule()) }
            }.padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    /// Only when a tap failed, or when the picture is too old to be true.
    private var note: String? { failed ?? HText.age(got.at, now) }

    // MARK: light

    private func path(_ q: String) -> HPress { HPress(path: "light/0/set?" + q) }
    private func mainTile(_ l: HLight, tall: Bool = false) -> some View {
        HKey(press: path("main=\(l.lit ? 0 : 1)"), say: "Main light, " + (l.lit ? "on" : "off")) {
            HTile(symbol: l.lit ? "lightbulb.fill" : "lightbulb", title: "Main light", sub: l.on == nil ? "No answer" : l.lit ? "On, \(l.bright ?? 100)%" : "Off", on: l.lit, flat: flat, tall: tall)
        }
    }
    @ViewBuilder private func ringTile(_ l: HLight, tall: Bool = false) -> some View {
        if let r = l.ring {
            HKey(press: path("ring=\(r.on ? 0 : 1)"), say: "Colour light, " + (r.on ? "on" : "off")) {
                HTile(symbol: r.on ? "light.recessed.3.fill" : "light.recessed.3", title: "Colour light", sub: r.on ? "On, \(r.bright)%" : "Off", on: r.on, flat: flat, fill: HColor.ring(r), ink: HColor.on(r), tall: tall)
            }
        } else { HTile(symbol: "light.recessed.3", title: "Colour light", sub: "No answer", on: false, flat: flat, tall: tall) }
    }
    /// − value +. A tap moves 20 steps, at the dark end finer.
    private func steps(_ symbol: String, _ say: String, _ v: Int, _ q: String, low: Int = 1) -> some View {
        let less = max(low, v > 20 ? v - 20 : v > 10 ? 10 : v > 5 ? 5 : low), more = min(100, v < 5 ? 5 : v < 10 ? 10 : v < 20 ? 20 : v + 20)
        return HStack(spacing: 0) {
            HKey(press: path("\(q)=\(less)"), say: say + " less") { Image(systemName: "minus").font(.system(size: 14, weight: .bold)).foregroundStyle(ink).frame(maxWidth: .infinity, maxHeight: .infinity) }
            HStack(spacing: 3) { Image(systemName: symbol).font(.system(size: 11, weight: .semibold)); Text("\(v)%").font(.system(size: 13, weight: .semibold)).monospacedDigit() }.foregroundStyle(dim).lineLimit(1).fixedSize().accessibilityLabel("\(say) \(v)%")
            HKey(press: path("\(q)=\(more)"), say: say + " more") { Image(systemName: "plus").font(.system(size: 14, weight: .bold)).foregroundStyle(ink).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .frame(maxWidth: .infinity).frame(height: 34).background(pad, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    private func swatches(_ l: HLight) -> some View {
        HStack(spacing: 0) {
            ForEach(hSwatches, id: \.hue) { s in
                let here = l.ring.map { $0.on && abs($0.hue - s.hue) < 8 } ?? false
                HKey(press: path("hue=\(s.hue)&sat=100"), say: s.name) {
                    Circle().fill(Color(hue: Double(s.hue) / 360, saturation: 1, brightness: 1).opacity(flat ? 0.5 : 1)).frame(width: 20, height: 20)
                        .overlay { if here { Circle().strokeBorder(.white, lineWidth: 2.5).frame(width: 27, height: 27) } }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }.frame(height: 34)
    }
    private func lightSmall(_ f: HFeed) -> some View {
        let l = f.lights.first ?? HLight(name: "Light")
        return VStack(spacing: gap) { mainTile(l); ringTile(l) }
    }
    private func light(_ f: HFeed) -> some View {
        let l = f.lights.first ?? HLight(name: "Light")
        return HStack(spacing: gap) {
            VStack(spacing: gap) { mainTile(l); steps("sun.max.fill", "Brightness", l.bright ?? 100, "bright"); steps("thermometer.medium", "Cool", l.temp ?? 50, "temp", low: 0) }
            VStack(spacing: gap) { ringTile(l); swatches(l); steps("sun.max.fill", "Brightness", l.ring?.bright ?? 100, "glow") }
        }
    }
    private func lightLarge(_ f: HFeed) -> some View {
        VStack(spacing: gap) {
            light(f).frame(height: 134)
            HStack(spacing: gap) {
                Text("Saturation").font(.system(size: 13, weight: .semibold)).foregroundStyle(ink).frame(maxWidth: .infinity, alignment: .leading)
                steps("drop.fill", "Saturation", f.lights.first?.ring?.sat ?? 100, "sat", low: 0)
            }
            Text("Moods").font(.system(size: 13, weight: .semibold)).foregroundStyle(ink).frame(maxWidth: .infinity, alignment: .leading)
            Grid(horizontalSpacing: gap, verticalSpacing: gap) {
                ForEach(0..<2, id: \.self) { r in GridRow { ForEach(HMood.all[(r * 3)..<(r * 3 + 3)]) { m in HKey(press: path(m.set), say: "Mood " + m.id) { small(m.symbol, m.id) } } } }
            }
        }
    }
    private func small(_ symbol: String, _ t: String) -> some View {
        VStack(spacing: 3) { Image(systemName: symbol).font(.system(size: 16, weight: .semibold)); Text(t).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7) }
            .foregroundStyle(ink).padding(.horizontal, 4).frame(maxWidth: .infinity, maxHeight: .infinity).background(pad, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: everything

    private func tiles(_ f: HFeed, _ columns: Int, light: Bool) -> some View {
        let l = f.lights.first ?? HLight(name: "Light")
        var all: [AnyView] = light ? [AnyView(mainTile(l, tall: true)), AnyView(ringTile(l, tall: true))] : []
        all += [AnyView(tvTile(f.tv)), AnyView(dishTile(f.dish)), AnyView(dryerTile(f.dryer)), AnyView(pisTile(f.pis))]
        return Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            ForEach(0..<(all.count / columns), id: \.self) { r in GridRow { ForEach(0..<columns, id: \.self) { c in all[r * columns + c] } } }
        }
    }
    private func tvTile(_ t: HTV) -> some View {
        HKey(press: HPress(path: t.on == true ? "off" : "on"), say: "TV, " + (t.on == true ? "on" : "off")) {
            HTile(symbol: t.on == true ? "tv.fill" : "tv", title: "TV", sub: t.on == true ? "On" : t.on == false ? "Off" : "No answer", on: t.on == true, flat: flat, fill: HColor.hex(0x7CC0EE), tall: true)
        }
    }
    @ViewBuilder private func dishTile(_ d: HDish) -> some View {
        let busy = ["run", "later", "pause", "done", "help"].contains(d.state), on = busy || d.state == "ready"
        let face = HTile(symbol: on ? "dishwasher.fill" : "dishwasher", title: "Dishwasher", sub: HText.dish(d, now), on: on, flat: flat, fill: HColor.hex(0x8FD9B6), tall: true)
        if d.state == "off" || d.state == "ready" { HKey(press: HPress(path: d.state == "off" ? "dish/on" : "dish/off"), say: "Dishwasher, " + HText.dish(d, now)) { face } }
        else { Link(destination: URL(string: "myhome://dish")!) { face } }
    }
    private func dryerTile(_ d: HDryer?) -> some View {
        let on = d?.running == true
        return Link(destination: URL(string: "myhome://dryer")!) { HTile(symbol: on ? "dryer.fill" : "dryer", title: "Dryer", sub: d.map { HText.dryer($0, now) } ?? "No answer", on: on, flat: flat, fill: HColor.hex(0xC6B2F2), tall: true) }
    }
    private func pisTile(_ p: [HPi]) -> some View {
        let hot = p.compactMap(\.temp).max() ?? 0, off = p.filter { !$0.on }.count
        return Link(destination: URL(string: "myhome://pi")!) { HTile(symbol: off > 0 ? "exclamationmark.triangle.fill" : "cpu.fill", title: "Pis", sub: off > 0 ? "\(off) not reachable" : "Both on, \(hot)°", on: off > 0, flat: flat, fill: HColor.hex(0xFFB3A5), tall: true) }
    }

    // MARK: TV

    private func tvMain(_ t: HTV) -> some View {
        VStack(spacing: gap) {
            tvTile(t)
            if t.on == true, let v = t.volume {
                HStack(spacing: 0) {
                    HKey(press: HPress(path: "tv/volume/\(max(0, v - 2))"), say: "Quieter") { Image(systemName: "minus").font(.system(size: 14, weight: .bold)).foregroundStyle(ink).frame(maxWidth: .infinity, maxHeight: .infinity) }
                    HKey(press: HPress(path: "tv/mute/\(t.muted == true ? 0 : 1)"), say: t.muted == true ? "Sound on" : "Sound off") {
                        HStack(spacing: 3) { Image(systemName: t.muted == true ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size: 12, weight: .semibold)); Text("\(v)").font(.system(size: 14, weight: .semibold)).monospacedDigit() }.foregroundStyle(t.muted == true && !flat ? HColor.amber : dim).frame(maxHeight: .infinity).padding(.horizontal, 6)
                    }
                    HKey(press: HPress(path: "tv/volume/\(min(100, v + 2))"), say: "Louder") { Image(systemName: "plus").font(.system(size: 14, weight: .bold)).foregroundStyle(ink).frame(maxWidth: .infinity, maxHeight: .infinity) }
                }.frame(height: 42).background(pad, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }.frame(maxWidth: .infinity)
    }
    private func tvApps(_ t: HTV) -> some View {
        let all = t.buttons
        return Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            ForEach(0..<2, id: \.self) { r in GridRow { ForEach(0..<2, id: \.self) { c in let i = r * 2 + c
                if i < all.count { HKey(press: HPress(path: "tv/open/" + all[i].id), say: "Open " + all[i].name) { small(all[i].symbol, all[i].label) } } else { Color.clear }
            } } }
        }.opacity(t.on == true ? 1 : 0.45).frame(maxWidth: .infinity)
    }

    // MARK: dishwasher

    private func dish(_ d: HDish) -> some View {
        let act = d.next
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) { Image(systemName: "dishwasher.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(flat ? .white : HColor.hex(0x8FD9B6)); Text("Dishwasher").font(.system(size: 13, weight: .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.8) }
            Spacer(minLength: 0)
            Text(HText.dish(d, now)).font(.system(size: 19, weight: .bold)).foregroundStyle(ink).lineLimit(2).minimumScaleFactor(0.65)
            if let p = d.progress, d.state == "run" { ProgressView(value: min(100, max(0, p)), total: 100).tint(flat ? .white : HColor.hex(0x8FD9B6)) }
            Text(d.program ?? (d.state == "ready" && d.remote != true ? "Remote Start is off" : d.state == "setup" ? "Tap to connect" : d.state == "done" ? "You can empty it" : " ")).font(.system(size: 12, weight: .medium)).foregroundStyle(dim).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if let act { HKey(press: act.press, say: act.name) { Text(act.name).font(.system(size: 13, weight: .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 34).background(pad, in: RoundedRectangle(cornerRadius: 12, style: .continuous)) } }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: dryer (read only, no fee)

    private func dryerSmall(_ d: HDryer?) -> some View {
        let run = d?.running == true
        let act: (String, HPress)? = {
            guard d?.remote == true, let d, d.state == "ok" else { return nil }
            if d.running == true { return ("Pause", HPress(path: "dryer/pause")) }
            if d.run == "pause" { return ("Resume", HPress(path: "dryer/resume")) }
            if d.on == true { return ("Start", HPress(path: "dryer/start")) }
            return nil
        }()
        let tankFull = d?.tank == true
        let foot: String = { guard let d, d.state == "ok" else { return " " }; if tankFull { return "Tank full — empty it" }; if d.remote != true { return "Smart Control off" }; if run { return d.program?.isEmpty == false ? d.program! : "Drying" }; return d.program?.isEmpty == false ? d.program! : " " }()
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) { Image(systemName: run ? "dryer.fill" : "dryer").font(.system(size: 16, weight: .semibold)).foregroundStyle(flat ? .white : HColor.hex(0xC6B2F2)); Text("Dryer").font(.system(size: 13, weight: .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.8) }
            Spacer(minLength: 0)
            Text(d.map { HText.dryer($0, now) } ?? "No answer").font(.system(size: 19, weight: .bold)).foregroundStyle(ink).lineLimit(2).minimumScaleFactor(0.65)
            if run, let p = d?.percent { ProgressView(value: Double(min(100, max(0, p))), total: 100).tint(flat ? .white : HColor.hex(0xC6B2F2)) }
            Text(foot).font(.system(size: 12, weight: tankFull ? .bold : .medium)).foregroundStyle(tankFull ? HColor.hex(0xE06A6A) : dim).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if let act { HKey(press: act.1, say: "Dryer, " + act.0) { Text(act.0).font(.system(size: 13, weight: .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity).frame(height: 34).background(pad, in: RoundedRectangle(cornerRadius: 12, style: .continuous)) } }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Pis

    private func piRow(_ p: HPi) -> some View {
        HStack(spacing: 8) {
            Image(systemName: p.on ? "cpu.fill" : "exclamationmark.triangle.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(flat ? .white : p.on ? HColor.hex(0x8FD9B6) : HColor.hex(0xFFB3A5))
            VStack(alignment: .leading, spacing: 0) {
                Text(p.name).font(.system(size: 13, weight: .bold)).foregroundStyle(ink)
                Text(p.on ? "\(p.temp ?? 0)°, " + HText.up(p.up ?? 0) : "Not reachable").font(.system(size: 11.5, weight: .medium)).foregroundStyle(dim)
            }.lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 9).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).background(pad, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    private func piColumn(_ p: HPi) -> some View {
        let sure = armed.contains(p.name)
        return VStack(spacing: gap) {
            piRow(p)
            if p.control == true, p.on {
                HStack(spacing: gap) {
                    HKey(press: HPress(path: sure ? "pi/\(p.name)/restart" : "arm/" + p.name), say: sure ? "Really restart \(p.name)" : "Restart \(p.name)") {
                        Text(sure ? "Tap again" : "Restart").font(.system(size: 13, weight: .bold)).foregroundStyle(sure && !flat ? HColor.dark : ink).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity).frame(height: 42).background(sure && !flat ? HColor.amber : pad, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    if let h = p.hole {
                        HKey(press: HPress(path: "pi/\(p.name)/" + (h ? "hole-off" : "hole-on")), say: h ? "Ad blocker off for 5 minutes" : "Ad blocker on") {
                            Label(h ? "On" : "Off", systemImage: h ? "shield.fill" : "shield.slash").font(.system(size: 13, weight: .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity).frame(height: 42).background(pad, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                }
            } else if p.on { Text("Memory \(p.mem ?? 0)%, card \(p.disk ?? 0)%").font(.system(size: 12, weight: .medium)).foregroundStyle(dim).lineLimit(1).minimumScaleFactor(0.7).frame(height: 42) }
        }.frame(maxWidth: .infinity)
    }

    // MARK: lock screen

    private var circle: some View {
        let l = got.feed?.lights.first, on = l?.on == true
        return HKey(press: HPress(path: on ? "light/0/off" : "light/0/on"), say: on ? "Light, on" : "Light, off") {
            Image(systemName: on ? "lightbulb.fill" : "lightbulb").font(.system(size: 24, weight: .semibold)).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
