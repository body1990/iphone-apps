import SwiftUI

// What stands on every widget. The same views are used by the widgets and by the test, which takes pictures of all of them.

enum VKind: String, CaseIterable {
    case everything, lab, hologram, clock, factory, heart, oxygen, night, climb, pills, dna, battery
    var title: String { ["everything": "Everything", "lab": "Body lab", "hologram": "Hologram", "clock": "Body clock", "factory": "Body factory", "heart": "Heart engine", "oxygen": "Oxygen engine", "night": "Night lab", "climb": "The climb", "pills": "Pill box", "dna": "DNA age", "battery": "Body battery"][rawValue] ?? "" }
    var say: String {
        switch self {
        case .everything: "Heart, sleep, energy, oxygen, steps, age and medicines on one page."
        case .lab: "Your body on a whole page, with everything that counts today."
        case .hologram: "Your body with the four numbers that matter."
        case .clock: "Your whole day in one dial: steps, pulse, sleep and bedtime."
        case .factory: "What your body has done since midnight."
        case .heart: "How often your heart has beaten today."
        case .oxygen: "VO2 max in real litres of oxygen."
        case .night: "Every stage of last night."
        case .climb: "Your score as a mountain, with the next camp."
        case .pills: "Today's medicines. Tick them right here."
        case .dna: "Your health age. The pale rungs are the years you won."
        case .battery: "Your readiness fills the body."
        }
    }
    /// The page of the app that a tap opens
    var page: String { ["everything": "", "lab": "scan", "hologram": "scan", "clock": "", "factory": "day", "heart": "heart", "oxygen": "heart", "night": "sleep", "climb": "improve", "pills": "meds", "dna": "age", "battery": "ready"][rawValue] ?? "" }
    var bleed: Bool { self == .climb }
    /// Made of boxes: they need an even ground, or some of them fade into it
    var boxes: Bool { [.everything, .lab, .pills].contains(self) }
    func tone(_ i: Ink) -> RGB { switch self { case .heart: i.heart; case .oxygen: i.fit; case .night, .dna: i.sleep; default: i.accent } }
}

func n0(_ v: Double) -> String { Int(v.rounded()).formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US"))) }
func n1(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en_US"))) }
func hm(_ h: Double) -> String { let m = Int((h * 60).rounded()); return "\(m / 60) h " + String(format: "%02d", m % 60) }
func oclock(_ h: Double) -> String { let m = ((Int((h * 60).rounded()) % 1440) + 1440) % 1440; return String(format: "%02d:%02d", m / 60, m % 60) }

struct VBack: View {
    let kind: VKind, ink: Ink
    var body: some View { ZStack { if kind.boxes { ink.ground.c } else { ink.card.c; RadialGradient(colors: [kind.tone(ink).a(ink.dark ? 0.2 : 0.16), kind.tone(ink).a(0)], center: UnitPoint(x: 0.2, y: 0), startRadius: 0, endRadius: 330) } } }
}

struct VBoard: View {
    let kind: VKind, got: VGot
    var now = Date()
    /// Makes a medicine something to tick. It gets both faces, open and taken. Without it a tap opens the app.
    var press: ((VPill, @escaping (Bool) -> AnyView) -> AnyView)? = nil
    @Environment(\.colorScheme) private var scheme
    /// The home screen is tinted or clear
    var flat = false
    private var ink: Ink { Ink(dark: flat || scheme == .dark, flat: flat) }

    var body: some View {
        if let c = got.code { ask(c) } else if let f = got.feed {
            board(f).overlay(alignment: .bottom) {
                // only when the Pi could not be reached: how old this is
                if got.trouble != nil, now.timeIntervalSince(got.at) > 5400 { Text(old).font(.system(size: 10, weight: .bold)).foregroundStyle(ink.card.c).padding(.horizontal, 8).padding(.vertical, 3).background(ink.ink.a(0.85), in: Capsule()).padding(.bottom, 3) }
            }
        } else { say("antenna.radiowaves.left.and.right.slash", got.trouble ?? "No connection") }
    }
    private var old: String { let h = Int(now.timeIntervalSince(got.at) / 3600); return h < 48 ? "\(max(1, h)) h old" : "\(h / 24) days old" }

    private func ask(_ code: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: "lock.fill").font(.system(size: 17)).foregroundStyle(ink.accent.c)
            Text("Open My Health and tap Allow").font(.system(size: 13, weight: .semibold)).foregroundStyle(ink.ink.c).multilineTextAlignment(.center)
            Text(code).font(.system(size: 26, weight: .bold).width(.expanded)).foregroundStyle(ink.accent.c)
        }.padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func say(_ symbol: String, _ t: String) -> some View {
        VStack(spacing: 7) { Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(ink.ink3.c); Text(t).font(.system(size: 13, weight: .semibold)).foregroundStyle(ink.ink2.c).multilineTextAlignment(.center) }.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func board(_ f: VFeed) -> some View {
        switch kind {
        case .hologram: stage(f, big: false)
        case .clock: clock(f)
        case .heart: heart(f)
        case .oxygen: oxygen(f)
        case .night: night(f)
        case .dna: dna(f)
        case .battery: battery(f)
        case .climb: climb(f)
        case .factory: factory(f)
        case .lab: lab(f)
        case .pills: pills(f)
        case .everything: everything(f)
        }
    }

    // MARK: small parts

    private func label(_ symbol: String, _ t: String, _ c: RGB, _ size: CGFloat = 13) -> some View {
        HStack(spacing: 5) { Image(systemName: symbol).font(.system(size: size, weight: .bold)).foregroundStyle(c.c); Text(t).font(.system(size: size, weight: .bold)).foregroundStyle(ink.ink2.c) }.lineLimit(1).minimumScaleFactor(0.75).frame(height: size * 1.4)
    }
    private func num(_ v: String, _ u: String = "", _ size: CGFloat = 30) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(v).font(.system(size: size, weight: .heavy).width(.expanded)).foregroundStyle(ink.ink.c).tracking(-0.6)
            if !u.isEmpty { Text(u).font(.system(size: max(10.5, size * 0.44), weight: .semibold)).foregroundStyle(ink.ink2.c) }
        }.lineLimit(1).minimumScaleFactor(0.55).monospacedDigit()
    }
    private func small(_ t: String, _ size: CGFloat = 12.5, _ lines: Int = 2) -> some View { Text(LocalizedStringKey(t)).font(.system(size: size, weight: .medium)).foregroundStyle(ink.ink2.c).lineLimit(lines).minimumScaleFactor(0.75) }
    private func bar(_ x: Double, _ c: RGB, _ h: CGFloat = 9) -> some View {
        GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(ink.track); Capsule().fill(c.c).frame(width: max(h, g.size.width * min(1, max(0, x)))) } }.frame(height: h)
    }
    private func tile<V: View>(_ v: V) -> some View { v.padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(ink.tile, in: RoundedRectangle(cornerRadius: 21, style: .continuous)) }
    private func ends(_ t: String) -> some View { Text(t).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(ink.ink3.c).lineLimit(1).monospacedDigit() }
    /// The colour of a stage beside its time
    private func key(_ stage: Int, _ t: String) -> some View { HStack(spacing: 5) { Circle().fill(ink.stages[stage].c).frame(width: 7, height: 7); small(t, 11.5, 1) } }
    private func beats(_ f: VFeed) -> String { f.beats(now).map { n0(($0 / 100).rounded() * 100) } ?? "–" }
    private func total(_ f: VFeed) -> Double { f.today(now) ? f.total : 0 }

    // MARK: the body with its four numbers

    private func stage(_ f: VFeed, big: Bool) -> some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height, side = w * (big ? 0.15 : 0.2), top: CGFloat = big ? 2 : 18, tall = h - (big ? 14 : 34), mid = w * 0.28
            ZStack(alignment: .topLeading) {
                Canvas { g, _ in
                    let s = Art.figure(&g, CGRect(x: side, y: top, width: w - 2 * side, height: tall), ink, top: ink.accent, low: ink.fit, marks: true)
                    let rows: [(CGPoint, Double, Bool, RGB)] = [(s[0], 0.1, true, ink.sleep), (s[1], 0.37, true, ink.heart), (s[2], 0.23, false, ink.fit), (s[3], 0.68, false, ink.act)]
                    for (p, y, left, c) in rows { let x = left ? mid : w - mid, at = top + y * tall; Art.line(&g, [CGPoint(x: x, y: at), CGPoint(x: left ? x + 10 : x - 10, y: at), p], c.a(0.75), 1) }
                }
                tag("Sleep", f.night.map { hm($0.hours) } ?? "–", "", top + 0.1 * tall, w, true)
                tag("Resting pulse", f.rhr.map(n0) ?? "–", "bpm", top + 0.37 * tall + 20, w, true)
                tag("VO2 max", f.vo2.map(n1) ?? "–", "", top + 0.23 * tall + 16, w, false)
                tag("Steps today", n0(total(f)), "", top + 0.68 * tall + 16, w, false)
            }
        }
    }
    private func tag(_ name: String, _ v: String, _ u: String, _ y: CGFloat, _ w: CGFloat, _ left: Bool) -> some View {
        VStack(alignment: left ? .leading : .trailing, spacing: 0) { Text(name).font(.system(size: 12, weight: .semibold)).foregroundStyle(ink.ink2.c); num(v, u, 22) }
            .frame(width: w * 0.34, height: 46, alignment: left ? .leading : .trailing).offset(x: left ? 16 : w - 16 - w * 0.34, y: y - 23)
    }

    // MARK: one thing each

    private func clock(_ f: VFeed) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { label("clock.fill", f.bed.map { "Lights out \(oclock($0.off))" } ?? "Your day", ink.accent); Spacer(); small("**\(n0(total(f)))** steps") }.padding(.horizontal, 3)
            dial(f, 34)
        }.padding(14)
    }
    private func dial(_ f: VFeed, _ size: CGFloat) -> some View {
        ZStack { Canvas { g, s in Art.clock(&g, s, f, now, ink) }; VStack(spacing: 0) { num(f.score.map(n0) ?? "–", "", size); small("health score", 11.5) }.offset(y: -2) }
    }
    private func heart(_ f: VFeed) -> some View {
        HStack(spacing: 4) {
            Canvas { g, s in Art.glow(&g, s.width / 2, s.height / 2, 80, ink.heart, 0.4); Art.organ(&g, s.width / 2, s.height / 2 + 2, 108, 54, ink, ink.heart2, ink.heart, n: 30, tilt: 0.2, levels: Art.heartLevel) }.frame(width: 138)
            VStack(alignment: .leading, spacing: 2) {
                label("heart.fill", "Your heart today", ink.heart); num(beats(f)); small("beats since midnight, about")
                Canvas { g, s in if f.today(now) { Art.pulse(&g, s, f.hr, ink.heart2, until: VDay.hour(now) * 60) } }.frame(height: 38)
                small("at rest **\(f.rhr.map(n0) ?? "–")** · HRV **\(f.hrv.map(n0) ?? "–")** ms")
            }.padding(.trailing, 15)
        }.frame(maxHeight: .infinity)
    }
    private func litres(_ f: VFeed) -> Double? { guard let v = f.vo2, let k = f.kg else { return nil }; return v * k / 1000 }
    private func goal(_ f: VFeed) -> Double { f.vo2goal ?? ((f.vo2 ?? 35) + 5) }
    private func oxygen(_ f: VFeed) -> some View {
        HStack(spacing: 4) {
            Canvas { g, s in Art.glow(&g, s.width / 2, s.height / 2, 82, ink.fit, 0.35); Art.organ(&g, s.width / 2, s.height / 2 + 4, 118, 60, ink, ink.accent, ink.fit, n: 32, tilt: 0.3, levels: Art.lungLevel) }.frame(width: 138)
            VStack(alignment: .leading, spacing: 3) {
                label("lungs.fill", "Your oxygen engine", ink.fit); num(litres(f).map(n1) ?? f.vo2.map(n1) ?? "–", litres(f) == nil ? "" : "litres"); small(litres(f) == nil ? "VO2 max" : "of oxygen a minute at full effort")
                bar((f.vo2 ?? 0) / goal(f), ink.fit).padding(.vertical, 5); small("VO2 max **\(f.vo2.map(n1) ?? "–")**, goal **\(n0(goal(f)))**")
            }.padding(.trailing, 15)
        }.frame(maxHeight: .infinity)
    }
    private func sum(_ f: VFeed, _ stage: Double) -> String { hm((f.night?.segs ?? []).filter { $0.count > 2 && $0[2] == stage }.reduce(0) { $0 + $1[1] - $1[0] }) }
    private var nightName: String { "Last night" }
    private func night(_ f: VFeed) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) { label("moon.fill", nightName, ink.sleep); num(f.night.map { hm($0.hours) } ?? "–", f.night == nil ? "" : "min") }
                Spacer(); VStack(alignment: .trailing, spacing: 2) { small("deep **\(sum(f, 0))**"); small("REM **\(sum(f, 2))**") }
            }
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) { ForEach(["Awake", "REM", "Light", "Deep"], id: \.self) { ends($0).frame(maxHeight: .infinity) } }
                Canvas { g, s in Art.night(&g, s, f.night?.segs ?? [], ink) }
            }
            small("Deep sleep: body. REM: memory and mood", 11.5)
        }.padding(.horizontal, 16).padding(.vertical, 13)
    }
    private func won(_ a: VAge?) -> Double { a.map { $0.diff < 0 ? min(0.5, -$0.diff / max(1, $0.age - $0.diff)) : 0 } ?? 0 }
    private func dna(_ f: VFeed) -> some View {
        ZStack(alignment: .topLeading) {
            Canvas { g, s in Art.dna(&g, s.width - 38, s.height, 23, ink, won: won(f.age)) }
            VStack(alignment: .leading, spacing: 1) {
                label("hourglass", "Health age", ink.sleep, 12); num(f.age.map { n1($0.age) } ?? "–", "", 27); Spacer()
                Text(f.age.map { "\(n1(abs($0.diff))) years" } ?? "").font(.system(size: 13, weight: .bold)).foregroundStyle(ink.ink.c); small(f.age.map { $0.diff <= 0 ? "younger" : "older" } ?? "needs a week")
            }.padding(14).frame(width: 118, alignment: .leading)
        }
    }
    private func energy(_ f: VFeed) -> RGB { guard let r = f.ready else { return ink.accent }; return r.value >= 79 ? ink.good : r.value >= 60 ? ink.accent : ink.warn }
    private func battery(_ f: VFeed) -> some View {
        ZStack(alignment: .topLeading) {
            GeometryReader { q in Canvas { g, s in Art.figure(&g, CGRect(x: s.width - 92, y: 6, width: 92, height: s.height - 10), ink, top: energy(f), low: energy(f), fill: Double(f.ready?.value ?? 0) / 100, step: 1.7) }.frame(width: q.size.width, height: q.size.height) }
            VStack(alignment: .leading, spacing: 1) {
                label("bolt.fill", "Charged", energy(f), 12); num(f.ready.map { "\($0.value)" } ?? "–", f.ready == nil ? "" : "%", 27); Spacer()
                Text(f.ready?.word ?? "").font(.system(size: 13, weight: .bold)).foregroundStyle(ink.ink.c); small(f.ready?.sport?.split(separator: ",").first.map(String.init) ?? "today")
            }.padding(14).frame(width: 104, alignment: .leading)
        }
    }
    private func climb(_ f: VFeed) -> some View {
        ZStack(alignment: .topLeading) {
            Canvas { g, s in Art.climb(&g, s, f, ink) }
            VStack(alignment: .leading, spacing: 1) { label("mountain.2.fill", "Health score", ink.accent); num(f.score.map(n0) ?? "–"); small(f.camp.map { "next camp **+\(n1($0.gain))**" } ?? "at the top") }.padding(15)
            if let c = f.camp { Text(c.title).font(.system(size: 12, weight: .bold)).foregroundStyle(ink.ink.c).lineLimit(2).padding(.horizontal, 10).padding(.vertical, 6).background(ink.flat ? Color.white.opacity(0.2) : ink.card.a(0.84), in: RoundedRectangle(cornerRadius: 12)).frame(maxWidth: 170, alignment: .trailing).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing) }
        }
    }
    private func factory(_ f: VFeed) -> some View {
        let m = VDay.hour(now) * 60, b = f.beats(now), r = f.resp ?? 15, s = total(f)
        return VStack(alignment: .leading, spacing: 0) {
            HStack { label("gauge.medium", "Your body since midnight", ink.accent); Spacer(); small(oclock(VDay.hour(now))) }
            Spacer(minLength: 4); made("heart.fill", ink.heart, beats(f), "heartbeats", "")
            Spacer(minLength: 4); made("drop.fill", ink.heart, b.map { n0(($0 * 0.07 / 10).rounded() * 10) + " L" } ?? "–", "of blood pumped", "about 70 ml a beat")
            Spacer(minLength: 4); made("lungs.fill", ink.fit, n0((r * m / 100).rounded() * 100), "breaths", "\(n0(r)) a minute")
            Spacer(minLength: 4); made("figure.walk", ink.act, n0(s), "steps", "≈ \(n1(s * 0.00072)) km")
            Spacer(minLength: 4); made("sparkles", ink.sleep, n0(m * 60 * 2.3 / 1000) + " billion", "new blood cells", "usual for an adult")
        }.padding(17)
    }
    private func made(_ symbol: String, _ c: RGB, _ v: String, _ t: String, _ why: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(c.c).frame(width: 42, height: 42).background(c.a(0.16), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 0) { num((t == "steps" || v == "–" ? "" : "≈ ") + v, "", 22); small(t) }
            Spacer(minLength: 4); Text(why).font(.system(size: 11.5)).foregroundStyle(ink.ink3.c).multilineTextAlignment(.trailing).frame(maxWidth: 84, alignment: .trailing)
        }
    }

    // MARK: medicines

    /// Not hours ahead: nobody should tick the evening in the morning by mistake.
    private func due(_ p: VPill, _ f: VFeed) -> Bool {
        let t = p.time.split(separator: ":").compactMap { Double($0) }
        return p.state.isEmpty && f.today(now) && t.count == 2 && t[0] + t[1] / 60 <= VDay.hour(now) + 2
    }
    private func pill(_ p: VPill, _ f: VFeed, _ size: CGFloat) -> AnyView {
        let on = due(p, f)
        // the same switch before and after the tick: iOS then only turns it over
        if on || p.done, let press { return press(p) { AnyView(pillFace(p, $0, on, size)) } }
        return AnyView(pillFace(p, p.done, on, size))
    }
    private func pillFace(_ p: VPill, _ done: Bool, _ on: Bool, _ size: CGFloat) -> some View {
        VStack(spacing: 3) {
            Image(systemName: done ? "checkmark" : p.state == "skipped" ? "minus" : "pills.fill").font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(ink.flat ? Color.white : done || on ? ink.card.c : ink.accent.c)
                .frame(width: size, height: size).background(ink.flat ? Color.white.opacity(done || on ? 0.32 : 0.14) : done ? ink.good.c : on ? ink.accent.c : ink.accent.a(0.16), in: RoundedRectangle(cornerRadius: size * 0.35, style: .continuous))
            Text(p.time).font(.system(size: 13.5, weight: .bold)).foregroundStyle(ink.ink.c); Text(p.name).font(.system(size: 11, weight: .medium)).foregroundStyle(ink.ink2.c).lineLimit(1)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel("\(p.name) \(p.time), \(done ? "taken" : on ? "tick as taken" : "later")")
    }
    /// What is next comes first; what is long done falls out when there is no room.
    private func row(_ f: VFeed, _ n: Int) -> [VPill] { if f.meds.count <= n { return f.meds }; let open = f.meds.firstIndex { $0.state.isEmpty } ?? f.meds.count - n; return Array(f.meds[max(0, min(open, f.meds.count - n))...].prefix(n)) }
    private func pillHead(_ f: VFeed) -> some View { HStack { label("pills.fill", "Medicines", ink.accent); Spacer(); if f.today(now), !f.meds.isEmpty { small("**\(f.meds.filter(\.done).count) of \(f.meds.count)** taken") } } }
    private func pills(_ f: VFeed) -> some View {
        VStack(spacing: 9) {
            pillHead(f)
            if !f.today(now) || f.meds.isEmpty { Spacer(); small(f.today(now) ? "Nothing to take today. Add medicines in the app." : "Opens a new day soon"); Spacer() } else {
                HStack(spacing: 9) { ForEach(row(f, 3)) { p in pill(p, f, 40).padding(.vertical, 9).frame(maxHeight: .infinity).background(ink.tile, in: RoundedRectangle(cornerRadius: 18, style: .continuous)) } }
            }
        }.padding(15)
    }

    // MARK: whole pages (iOS 27)

    private func cell(_ l: String, _ v: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 1) { small(l, 11, 1); num(v, "", 17); small(s, 10.5, 1) }.padding(9).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(ink.tile, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
    private func lab(_ f: VFeed) -> some View {
        let next = f.today(now) ? f.meds.first { $0.state.isEmpty } : nil
        return VStack(spacing: 6) {
            HStack { label("figure.stand", "Body lab", ink.accent); Spacer(); small("score **\(f.score.map(n0) ?? "–")** of 100") }.padding(.horizontal, 17)
            stage(f, big: true)
            HStack(spacing: 7) {
                cell("Charged", f.ready.map { "\($0.value)%" } ?? "–", f.ready?.word ?? "")
                cell("Health age", f.age.map { n1($0.age) } ?? "–", f.age.map { "\(n1(abs($0.diff))) \($0.diff <= 0 ? "younger" : "older")" } ?? "")
                cell("Lights out", f.bed.map { oclock($0.off) } ?? "–", f.bed.map { "up at \(oclock($0.up))" } ?? "")
                if let p = next { cell("Medicine", p.time, p.name) } else { cell("HRV", f.hrv.map(n0) ?? "–", "ms, nerves") }
            }.frame(height: 80).padding(.horizontal, 13)
        }.padding(.vertical, 15)
    }

    private func everything(_ f: VFeed) -> some View {
        VStack(spacing: 7) {
            HStack(spacing: 7) {
                tile(HStack(spacing: 0) { VStack(alignment: .leading, spacing: 0) { label("mountain.2.fill", "Score", ink.accent, 11.5); num(f.score.map(n0) ?? "–", "", 23) }; Spacer(minLength: 0) })
                tile(VStack(alignment: .leading, spacing: 0) { label("hourglass", "Health age", ink.sleep, 11.5); num(f.age.map { n1($0.age) } ?? "–", "", 23) })
                tile(VStack(alignment: .leading, spacing: 0) { label("bed.double.fill", "Lights out", ink.sleep, 11.5); num(f.bed.map { oclock($0.off) } ?? "–", "", 23) })
            }.frame(height: 64)
            HStack(spacing: 7) {
                tile(VStack(alignment: .leading, spacing: 1) {
                    label("heart.fill", "Heart", ink.heart); num(f.rhr.map(n0) ?? "–", "at rest", 25)
                    Canvas { g, s in if f.today(now) { Art.pulse(&g, s, f.hr, ink.heart2, until: VDay.hour(now) * 60) } }.frame(maxHeight: .infinity).padding(.top, 4)
                    HStack { ends("0:00"); Spacer(); ends(oclock(VDay.hour(now))) }.padding(.bottom, 3)
                    small("**\(beats(f))** beats", 11.5); small("HRV **\(f.hrv.map(n0) ?? "–")** ms", 11.5)
                })
                tile(VStack(alignment: .leading, spacing: 1) {
                    label("moon.fill", nightName, ink.sleep); num(f.night.map { hm($0.hours) } ?? "–", "", 25)
                    Canvas { g, s in Art.night(&g, s, f.night?.segs ?? [], ink) }.frame(maxHeight: .infinity).padding(.top, 4).padding(.bottom, 5)
                    key(0, "deep **\(sum(f, 0))**"); key(2, "REM **\(sum(f, 2))**")
                })
            }.frame(maxHeight: .infinity).layoutPriority(1)
            HStack(spacing: 7) {
                tile(ZStack(alignment: .topLeading) {
                    Canvas { g, s in Art.figure(&g, CGRect(x: s.width - 62, y: -8, width: 66, height: s.height + 18), ink, top: energy(f), low: energy(f), fill: Double(f.ready?.value ?? 0) / 100, step: 2.2) }
                    VStack(alignment: .leading, spacing: 1) { label("bolt.fill", "Charged", energy(f)); num(f.ready.map { "\($0.value)" } ?? "–", f.ready == nil ? "" : "%", 25); Spacer(minLength: 0); small("**\(f.ready?.word ?? "")**", 11.5); small(f.ready?.sport?.split(separator: ",").first.map(String.init) ?? "", 11.5) }.padding(.trailing, 44)
                })
                tile(ZStack(alignment: .topLeading) {
                    Canvas { g, s in Art.organ(&g, s.width - 27, s.height / 2 + 12, 62, 30, ink, ink.accent, ink.fit, n: 18, tilt: 0.3, levels: Art.lungLevel) }
                    VStack(alignment: .leading, spacing: 1) { label("lungs.fill", "Oxygen", ink.fit); num(f.vo2.map(n1) ?? "–", "", 25); Spacer(minLength: 0); small("VO2 max, goal **\(n0(goal(f)))**", 11.5); bar((f.vo2 ?? 0) / goal(f), ink.fit, 7).padding(.top, 2) }.padding(.trailing, 54)
                })
            }.frame(height: 122)
            tile(HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) { label("figure.walk", "Steps", ink.act); num(n0(total(f)), "", 23) }.frame(width: 96, alignment: .leading)
                Canvas { g, s in Art.bars(&g, s, f.today(now) ? f.steps : [], VDay.hour(now), ink) }
            }).frame(height: 66)
            if f.today(now), !f.meds.isEmpty {
                tile(HStack(spacing: 4) { ForEach(row(f, 4)) { pill($0, f, 32) } }).frame(height: 86)
            } else if let c = f.camp {
                tile(HStack(spacing: 10) { Image(systemName: "flag.fill").foregroundStyle(ink.accent.c); VStack(alignment: .leading, spacing: 1) { small("Your next step, **+\(n1(c.gain)) points**", 11.5); Text(c.title).font(.system(size: 14, weight: .bold)).foregroundStyle(ink.ink.c).lineLimit(1).minimumScaleFactor(0.7) } }.frame(maxHeight: .infinity)).frame(height: 58)
            }
        }.padding(11)
    }
}

// MARK: an invented person, for the gallery of widgets and for the pictures of the test

extension VFeed {
    static func sample(_ now: Date = Date()) -> VFeed {
        let h = VDay.hour(now), today = 740_000.0
        var f = VFeed(day: VDay.name(now), score: 84, exact: 84.2)
        f.hist = (0...52).map { (i: Int) -> [Double?] in
            let x = Double(i), v = 68 + x * 0.31 + 3 * sin(x * 0.7) + 2 * sin(x * 0.27)
            return [today - 364 + 7 * x, v, v + 4, v - 6, v + 8, v - 2, v + 3]
        }
        f.camp = VCamp(gain: 3.6, title: "More easy minutes")
        f.hr = stride(from: 0.0, to: h * 60 - 5, by: 5).map { (m: Double) -> [Double] in
            let t = m / 60, day = t < 6.7 ? 55.0 : 74.0, run = t > 17 && t < 18 ? 55.0 : 0
            return [m, day + run + 7 * sin(t * 2.1) + 5 * sin(t * 7)]
        }
        f.steps = (0..<24).map { (i: Int) -> Double in Double(i) < h && i > 6 ? 180 + 620 * abs(sin(Double(i) * 1.7)) : 0 }
        f.total = f.steps.reduce(0, +)
        f.sport = h > 18 ? [[17, 52]] : []
        var segs: [[Double]] = [], t = -0.9
        for (k, m) in [(3, 6), (1, 40), (0, 36), (1, 45), (2, 14), (3, 5), (1, 34), (0, 28), (1, 50), (2, 26), (1, 42), (0, 14), (1, 38), (2, 34), (1, 40), (3, 4), (1, 22), (2, 38)] { segs.append([t, t + Double(m) / 60, Double(k)]); t += Double(m) / 60 }
        f.night = VNight(day: f.day, hours: 7.1, segs: segs)
        f.rhr = 56; f.hrv = 52; f.vo2 = 43.9; f.vo2goal = 48; f.kg = 78; f.resp = 15
        f.age = VAge(age: 36.4, diff: -4.6); f.ready = VReady(value: 74, key: "moderate", sport: "Strength, whole body"); f.bed = VBed(up: 6.9, off: -0.65)
        f.meds = [VPill(med: 1, time: "08:00", name: "Testamol", state: "taken"), VPill(med: 2, time: oclock(max(0.2, h - 0.5)), name: "Vitamin", state: ""), VPill(med: 3, time: "23:30", name: "Magnesium", state: "")]
        return f
    }
}
