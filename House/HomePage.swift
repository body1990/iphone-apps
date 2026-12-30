import SwiftUI

struct HomePage: View {
    let store: Store
    @State private var widgets = false
    @State private var place: String? = nil
    @Environment(\.openURL) private var open

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 16) {
                        if let t = store.trouble { Label(t, systemImage: "wifi.slash").font(.subheadline.weight(.semibold)).foregroundStyle(HColor.dark).padding(12).frame(maxWidth: .infinity).background(HColor.amber, in: RoundedRectangle(cornerRadius: 16, style: .continuous)) }
                        if let f = store.feed {
                            VStack(spacing: 16) { ForEach(Array(f.lights.enumerated()), id: \.offset) { i, l in LightCard(store: store, i: i, l: l) } }.id("light")
                            TVCard(store: store, tv: f.tv).id("tv")
                            DishCard(store: store, d: f.dish).id("dish")
                            DryerCard(store: store, d: f.dryer, open: dryer).id("dryer")
                            VStack(spacing: 16) { ForEach(f.pis) { PiCard(store: store, p: $0) } }.id("pi")
                        } else if store.trouble == nil { ProgressView().padding(60) }
                        Button { widgets = true } label: { Label("Widgets for the home screen", systemImage: "square.grid.2x2.fill").font(.headline).frame(maxWidth: .infinity, minHeight: 30) }.buttonStyle(.bordered).controlSize(.large)
                    }
                    .padding(16).padding(.bottom, 40).opacity(store.trouble == nil ? 1 : 0.85)
                }
                .refreshable { await store.load("?now") }
                .onChange(of: place) { _, p in if let p { withAnimation { reader.scrollTo(p, anchor: .top) }; place = nil } }
            }
            .background(HColor.ground.ignoresSafeArea()).navigationTitle("My Home")
            .overlay(alignment: .bottom) {
                if let n = store.note { Text(n).font(.subheadline.weight(.semibold)).foregroundStyle(HColor.ground).multilineTextAlignment(.center).padding(.horizontal, 18).padding(.vertical, 12).background(HColor.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous)).padding(20).transition(.opacity).accessibilityIdentifier("note") }
            }
            .animation(.easeOut(duration: 0.2), value: store.note)
        }
        .foregroundStyle(HColor.ink)
        .sheet(isPresented: $widgets) { WidgetsPage(got: HGot(feed: store.feed, at: store.at)) }
        .onOpenURL { u in
            guard u.scheme == "myhome", let h = u.host() else { return }
            if h == "dryer-card" { place = "dryer"; return }          // from the water widget: the card with the water, not the maker's app
            guard ["home", "light", "tv", "dish", "dryer", "pi"].contains(h) else { return }
            if h == "dryer" { dryer() }
            place = h
        }
        #if DEBUG
        .task { if UserDefaults.standard.bool(forKey: "boards") { try? await Task.sleep(for: .seconds(3)); WidgetsPage.draw(HGot(feed: store.feed, at: Date())) } }
        #endif
    }
    /// What the Pi can not do is done by the app of the maker.
    private func dryer() {
        open(URL(string: "smartthings://")!) { ok in if !ok { open(URL(string: "https://apps.apple.com/app/smartthings/id1222822904")!) } }
    }
}

// MARK: pieces

struct Card<C: View>: View {
    let symbol: String, title: String, sub: String
    var glow = HColor.dim
    @ViewBuilder var content: C
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 24, weight: .semibold)).foregroundStyle(glow).frame(width: 52, height: 52).background(HColor.well, in: RoundedRectangle(cornerRadius: 16, style: .continuous)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) { Text(title).font(.title3.bold()); Text(sub).font(.subheadline).foregroundStyle(HColor.dim) }.accessibilityElement(children: .combine)
                Spacer(minLength: 0)
            }
            content
        }
        .padding(18).background(HColor.card, in: RoundedRectangle(cornerRadius: 26, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(HColor.line, lineWidth: 1))
    }
}

/// The iPhone's own slider over a coloured track. It never takes the finger away from scrolling.
struct Track: UIViewRepresentable {
    var value: Int, range: ClosedRange<Int>, thumb: Color, name: String, set: (Int) -> Void
    final class Pilot: NSObject { var set: (Int) -> Void = { _ in }, last = -1; @objc func moved(_ s: UISlider) { let v = Int(s.value.rounded()); if v != last { last = v; set(v) } } }
    func makeCoordinator() -> Pilot { Pilot() }
    func makeUIView(context: Context) -> UISlider {
        let s = UISlider(); s.minimumTrackTintColor = .clear; s.maximumTrackTintColor = .clear
        s.addTarget(context.coordinator, action: #selector(Pilot.moved), for: .valueChanged); s.setContentHuggingPriority(.defaultLow, for: .horizontal); return s
    }
    func updateUIView(_ s: UISlider, context: Context) {
        context.coordinator.set = set; s.minimumValue = Float(range.lowerBound); s.maximumValue = Float(range.upperBound); s.accessibilityLabel = name; s.thumbTintColor = UIColor(thumb)
        if !s.isTracking, Int(s.value.rounded()) != value { s.setValue(Float(value), animated: false); context.coordinator.last = value }
    }
}
struct Slide: View {
    let title: String, value: Int
    var range = 1...100, track: LinearGradient? = nil, thumb = Color.white, unit = "%"
    let set: (Int) -> Void
    var body: some View {
        VStack(spacing: 4) {
            HStack { Text(title); Spacer(); if !unit.isEmpty { Text("\(value)\(unit)").monospacedDigit().foregroundStyle(HColor.ink) } }.font(.subheadline).foregroundStyle(HColor.dim).accessibilityHidden(true)
            Track(value: value, range: range, thumb: thumb, name: title, set: set).frame(height: 44)
                .background {
                    GeometryReader { g in
                        let p = CGFloat(value - range.lowerBound) / CGFloat(range.upperBound - range.lowerBound)
                        ZStack(alignment: .leading) {
                            Capsule().fill(track.map { AnyShapeStyle($0) } ?? AnyShapeStyle(HColor.well))
                            if track == nil { Capsule().fill(HColor.amber).frame(width: 14 + (g.size.width - 28) * p) }
                        }.frame(height: 12).frame(maxHeight: .infinity)
                    }
                }
        }
    }
}
private let rainbow = LinearGradient(colors: stride(from: 0.0, through: 1.0, by: 1 / 12).map { Color(hue: $0, saturation: 1, brightness: 1) }, startPoint: .leading, endPoint: .trailing)
private let warmth = LinearGradient(colors: [HColor.white(0), HColor.white(55), HColor.white(100)], startPoint: .leading, endPoint: .trailing)

/// A wide button of a card.
struct Do: View {
    let title: String, symbol: String
    var strong = false, act: () async -> Void
    @State private var busy = false
    init(_ title: String, _ symbol: String, strong: Bool = false, _ act: @escaping () async -> Void) { self.title = title; self.symbol = symbol; self.strong = strong; self.act = act }
    var body: some View {
        Button { busy = true; Task { await act(); busy = false } } label: {
            Label(title, systemImage: symbol).font(.headline).lineLimit(1).minimumScaleFactor(0.7).opacity(busy ? 0 : 1).overlay { if busy { ProgressView().tint(strong ? HColor.dark : HColor.ink) } }
                .foregroundStyle(strong ? HColor.dark : HColor.ink).padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 50).background(strong ? HColor.amber : HColor.well, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }.buttonStyle(.plain).disabled(busy)
    }
}

// MARK: cards

struct LightCard: View {
    let store: Store, i: Int, l: HLight
    private var glow: Color {
        if l.on != true { return HColor.dim }
        if l.lit { return HColor.white(l.temp ?? 40) }
        return l.ring.map { HColor.ring($0) } ?? HColor.amber
    }
    var body: some View {
        let r = l.ring, on = l.on == true
        let name = String(l.name.prefix(1)).uppercased() + String(l.name.dropFirst())
        let sub: String = l.on == nil ? (l.error ?? "No answer") : (on ? "On" : "Off")
        Card(symbol: on ? "lightbulb.fill" : "lightbulb", title: name, sub: sub, glow: glow) {
            Toggle(isOn: Binding(get: { l.lit }, set: { store.light(i, "main", $0 ? 1 : 0) })) { Text("Main lighting").font(.headline) }.tint(.green)
            if let b = l.bright { Slide(title: "Brightness", value: b) { store.light(i, "bright", $0) } }
            if let t = l.temp { Slide(title: "Warm to cool", value: t, range: 0...100, track: warmth, thumb: HColor.white(t)) { store.light(i, "temp", $0) } }
            if let r {
                Divider().overlay(HColor.line)
                Toggle(isOn: Binding(get: { r.on }, set: { store.light(i, "ring", $0 ? 1 : 0) })) { Text("Secondary lighting").font(.headline) }.tint(.green)
                Slide(title: "Shade", value: r.hue, range: 0...360, track: rainbow, thumb: Color(hue: Double(r.hue) / 360, saturation: 1, brightness: 1), unit: "") { store.light(i, "hue", $0) }
                HStack(spacing: 0) {
                    ForEach(hSwatches, id: \.hue) { s in
                        Button { store.light(i, ["hue": s.hue, "sat": 100]) } label: {
                            Circle().fill(Color(hue: Double(s.hue) / 360, saturation: 1, brightness: 1)).frame(width: 34, height: 34).overlay { if r.on, abs(r.hue - s.hue) < 8 { Circle().strokeBorder(.white, lineWidth: 3).frame(width: 44, height: 44) } }.frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel(s.name)
                    }
                }
                Slide(title: "Saturation", value: r.sat, range: 0...100, track: LinearGradient(colors: [.white, Color(hue: Double(r.hue) / 360, saturation: 1, brightness: 1)], startPoint: .leading, endPoint: .trailing)) { store.light(i, "sat", $0) }
                Slide(title: "Brightness of the colour", value: r.bright) { store.light(i, "glow", $0) }
                Divider().overlay(HColor.line)
                Text("Moods").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 10), count: 3), spacing: 10) {
                    ForEach(HMood.all) { m in
                        Button { store.mood(i, m) } label: { VStack(spacing: 6) { Image(systemName: m.symbol).font(.title3); Text(m.id).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7) }.frame(maxWidth: .infinity, minHeight: 70).background(HColor.well, in: RoundedRectangle(cornerRadius: 15, style: .continuous)) }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct TVCard: View {
    let store: Store, tv: HTV
    @State private var volume: Int? = nil
    @State private var sending: Task<Void, Never>?
    var body: some View {
        let on = tv.on == true
        Card(symbol: on ? "tv.fill" : "tv", title: "TV", sub: on ? "On" : tv.on == false ? "Off" : tv.paired == false ? "Not connected yet" : "No answer", glow: on ? HColor.hex(0x7CC0EE) : HColor.dim) {
            if tv.paired == false { Do("Connect to the TV", "link", strong: true) { store.say("Look at the TV and choose Yes with the remote"); _ = await store.tell("pair") } }
            HStack(spacing: 10) { Do("On", "power", strong: on) { _ = await store.tell("on") }; Do("Off", "moon.fill") { _ = await store.tell("off") } }
            if on, let v = tv.volume {
                Slide(title: "Volume", value: volume ?? v, range: 0...100, unit: "") { new in
                    volume = new; sending?.cancel()
                    sending = Task { try? await Task.sleep(for: .milliseconds(180)); if Task.isCancelled { return }; _ = await store.tell("tv/volume/\(new)", quiet: true); if !Task.isCancelled { volume = nil } }
                }
                Do(tv.muted == true ? "Sound on" : "Sound off", tv.muted == true ? "speaker.wave.2.fill" : "speaker.slash.fill", strong: tv.muted == true) { _ = await store.tell("tv/mute/\(tv.muted == true ? 0 : 1)") }
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 10), count: 2), spacing: 10) { ForEach(tv.apps ?? []) { a in Do(a.name, "play.fill") { _ = await store.tell("tv/open/" + a.id) } } }
            }
        }
    }
}

struct DishCard: View {
    let store: Store, d: HDish
    @AppStorage("program") private var program = ""
    @State private var delay = 0
    @State private var setup = false
    @State private var stop = false
    private var chosen: String { d.programs?.first { $0.key == program }?.key ?? d.programs?.first?.key ?? "" }
    var body: some View {
        Card(symbol: "dishwasher.fill", title: d.name ?? "Dishwasher", sub: HText.dish(d, Date()), glow: ["run", "ready", "later", "pause", "done"].contains(d.state) ? HColor.hex(0x8FD9B6) : HColor.dim) {
            if let t = d.text { Text(t).font(.subheadline).foregroundStyle(HColor.dim) }
            switch d.state {
            case "setup", "waiting": Do("Connect the dishwasher", "link", strong: true) { setup = true }
            case "off": Do("Switch on", "power", strong: true) { _ = await store.tell("dish/on") }
            case "ready", "done", "help":
                if let all = d.programs, !all.isEmpty {
                    HStack { Text("Program"); Spacer(); Picker("Program", selection: Binding(get: { chosen }, set: { program = $0 })) { ForEach(all) { Text($0.name).tag($0.key) } } }
                    HStack { Text("Start"); Spacer(); Picker("Start", selection: $delay) { Text("Now").tag(0); ForEach([1, 2, 3, 4, 6, 8, 10, 12], id: \.self) { Text("In \($0) h").tag($0) } } }
                    if d.remote != true { Text("To start it from here: press Remote Start on the dishwasher and close the door.").font(.footnote).foregroundStyle(HColor.amber) }
                    Do("Start", "play.fill", strong: d.remote == true) { _ = await store.tell("dish/start", ["program": chosen, "delay": delay * 3600]) }
                }
                Do("Switch off", "power") { _ = await store.tell("dish/off") }
            case "run", "later", "pause":
                if let p = d.program { Text(p).font(.headline) }
                if let p = d.progress { ProgressView(value: min(100, max(0, p)), total: 100).tint(HColor.hex(0x8FD9B6)) }
                HStack(spacing: 10) {
                    if d.state == "run" { Do("Pause", "pause.fill") { _ = await store.tell("dish/pause") } }
                    if d.state == "pause" { Do("Go on", "play.fill", strong: true) { _ = await store.tell("dish/resume") } }
                    Do("Stop", "stop.fill") { stop = true }
                }
            default: EmptyView()
            }
        }
        .confirmationDialog("Stop the program? The dishes are not clean then.", isPresented: $stop, titleVisibility: .visible) { Button("Stop the dishwasher", role: .destructive) { Task { _ = await store.tell("dish/stop") } } }
        .sheet(isPresented: $setup) { DishSetup(store: store) }
    }
}

/// Once: the free permission of Home Connect. Client ID and secret go only to the Pi.
struct DishSetup: View {
    let store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var open
    @State private var id = ""
    @State private var secret = ""
    @State private var wrong: String? = nil
    @State private var busy = false
    private var d: HDish? { store.feed?.dish }
    var body: some View {
        NavigationStack {
            Form {
                if d?.state == "waiting", let link = d?.link.flatMap(URL.init(string:)), link.scheme == "https" || link.host() == "100.66.0.1" {
                    Section { Text("Now allow it. Sign in with the same account as in your Home Connect app, then come back here."); if let c = d?.code, !c.isEmpty { LabeledContent("Code", value: c) }; Button("Open Home Connect") { open(link) }; HStack { ProgressView(); Text("Waiting for your permission").foregroundStyle(.secondary) } }
                } else {
                    Section("1. Get the free key, once") {
                        Link("Open developer.home-connect.com", destination: URL(string: "https://developer.home-connect.com/applications/add")!)
                        Text("Make an account with the same e-mail as in your Home Connect app. Then Applications, Register Application:")
                        Text("Application ID: My Home\nOAuth Flow: Device Flow\nHome Connect User Account: the e-mail of your Home Connect app").font(.subheadline)
                    }
                    Section("2. Copy both here") {
                        TextField("Client ID", text: $id); SecureField("Client Secret", text: $secret)
                        Button { busy = true; Task { wrong = await store.connect(id, secret); busy = false } } label: { if busy { ProgressView() } else { Text("Connect") } }.disabled(id.isEmpty || busy)
                        if let wrong { Text(wrong).foregroundStyle(HColor.amber) }
                    }
                    Section { Text("They go only to your own Pi. A new key works after about 15 minutes.").font(.footnote).foregroundStyle(.secondary) }
                }
            }
            .textInputAutocapitalization(.never).autocorrectionDisabled().navigationTitle("Dishwasher").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .foregroundStyle(Color.primary).preferredColorScheme(.dark)
        .onChange(of: d?.state) { _, s in if let s, s != "setup", s != "waiting", s != "locked" { store.say("The dishwasher is connected"); dismiss() } }
    }
}

struct DryerCard: View {
    let store: Store
    let d: HDryer?
    let open: () -> Void
    private var glow: Color {
        guard let d, d.state == "ok" else { return HColor.dim }
        return d.running == true ? HColor.hex(0xC6B2F2) : d.on == true ? HColor.ink : HColor.dim
    }
    var body: some View {
        let ok = d?.state == "ok", on = d?.on == true || d?.running == true
        Card(symbol: on ? "dryer.fill" : "dryer", title: "Dryer", sub: d.map { HText.dryer($0) } ?? "No answer", glow: glow) {
            if ok, let d {
                if d.tank == true {
                    Label("Water tank is full — empty the drawer.", systemImage: "drop.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                        .background(HColor.hex(0xC24A4A), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                if d.running == true || d.job == "Finish" {
                    let done = d.job == "Finish"
                    let phase = done ? "Dry" : (d.job == "Cooling" ? "Cooling" : d.job == "Drying" ? "Drying" : "Running")
                    VStack(spacing: 4) {
                        HStack { Text("Dryness").font(.subheadline).foregroundStyle(HColor.dim); Spacer(); Text(phase).font(.subheadline.weight(.semibold)).foregroundStyle(done ? HColor.hex(0x8FD9B6) : HColor.ink) }
                        ProgressView(value: done ? 100 : Double(min(100, max(0, d.percent ?? 0))), total: 100).tint(done ? HColor.hex(0x8FD9B6) : HColor.hex(0xC6B2F2))
                    }
                }
                HStack(spacing: 10) {
                    if d.running == true, let m = HText.minutes(d, Date()) { fact(m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m", "Left") }
                    else { fact((d.program?.isEmpty == false ? d.program! : "—"), "Program") }
                    fact(d.dry?.isEmpty == false ? d.dry! : "—", "Dry level")
                    if d.running == true { fact("\(d.watts ?? 0) W", "Power") }
                    fact(String(format: "%.1f kWh", Double(d.energy_wh ?? 0) / 1000), "Energy")
                }
                if d.remote == true {
                    HStack(spacing: 10) {
                        if d.running == true {
                            Do("Pause", "pause.fill") { _ = await store.tell("dryer/pause") }
                            Do("Stop", "stop.fill") { _ = await store.tell("dryer/stop") }
                        } else if d.run == "pause" {
                            Do("Resume", "play.fill", strong: true) { _ = await store.tell("dryer/resume") }
                            Do("Stop", "stop.fill") { _ = await store.tell("dryer/stop") }
                        } else {
                            Do("Start", "play.fill", strong: true) { _ = await store.tell("dryer/start") }
                        }
                    }
                    VStack(spacing: 4) {
                        HStack { Text("Dry level (how wet)").font(.subheadline).foregroundStyle(HColor.dim); Spacer() }
                        HStack(spacing: 8) { ForEach(["Less", "Normal", "More"], id: \.self) { dryBtn($0, d.dry) } }
                    }
                    Toggle(isOn: Binding(get: { d.wrinkle == true }, set: { v in Task { _ = await store.tell("dryer/wrinkle/\(v ? "On" : "Off")") } })) { Text("Wrinkle prevent").font(.headline) }.tint(.green)
                } else {
                    Label("Switch on Smart Control on the dryer to use the buttons here.", systemImage: "hand.tap.fill").font(.footnote).foregroundStyle(HColor.amber)
                }
                VStack(spacing: 4) {
                    HStack { Text("Beep volume").font(.subheadline).foregroundStyle(HColor.dim); Spacer() }
                    HStack(spacing: 8) { ForEach(["Off", "Low", "Med", "High"], id: \.self) { buzBtn($0, d.buzzer) } }
                }
                VStack(spacing: 4) {
                    HStack { Text("End melody").font(.subheadline).foregroundStyle(HColor.dim); Spacer() }
                    HStack(spacing: 8) { ForEach(["1", "2", "3"], id: \.self) { melBtn($0, d.melody) } }
                }
                Toggle(isOn: Binding(get: { d.drumlight == true }, set: { v in Task { _ = await store.tell("dryer/light/\(v ? "On" : "Off")") } })) { Text("Drum light").font(.headline) }.tint(.yellow)
                if d.kidslock == true { Label("Child lock is on (set it on the machine).", systemImage: "lock.fill").font(.footnote).foregroundStyle(HColor.dim) }
                Text("Live from the dryer over your home network — no cloud, no monthly fee.").font(.footnote).foregroundStyle(HColor.dim)
            } else {
                Text("The dryer did not answer. It may be switched off at the wall, or the Pi can not reach it right now.").font(.footnote).foregroundStyle(HColor.dim)
            }
            Do("Open SmartThings", "arrow.up.forward.app.fill") { open() }
        }
    }
    private func dryBtn(_ lvl: String, _ cur: String?) -> some View {
        let on = cur == lvl
        return Button { Task { _ = await store.tell("dryer/dry/\(lvl)") } } label: {
            Text(lvl).font(.subheadline.weight(.semibold)).foregroundStyle(on ? HColor.dark : HColor.ink).frame(maxWidth: .infinity).frame(height: 38)
                .background(on ? HColor.amber : HColor.well, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }.buttonStyle(.plain)
    }
    private func buzBtn(_ lvl: String, _ cur: String?) -> some View {
        let on = cur == lvl
        return Button { Task { _ = await store.tell("dryer/buzzer/\(lvl)") } } label: {
            Text(lvl == "Off" ? "Mute" : lvl).font(.subheadline.weight(.semibold)).foregroundStyle(on ? HColor.dark : HColor.ink).frame(maxWidth: .infinity).frame(height: 38)
                .background(on ? HColor.amber : HColor.well, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }.buttonStyle(.plain)
    }
    private func melBtn(_ v: String, _ cur: String?) -> some View {
        let on = cur == v
        return Button { Task { _ = await store.tell("dryer/melody/\(v)") } } label: {
            Text("Tune " + v).font(.subheadline.weight(.semibold)).foregroundStyle(on ? HColor.dark : HColor.ink).frame(maxWidth: .infinity).frame(height: 38)
                .background(on ? HColor.amber : HColor.well, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }.buttonStyle(.plain)
    }
    private func fact(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) { Text(v).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6); Text(t).font(.caption).foregroundStyle(HColor.dim) }.frame(maxWidth: .infinity).padding(.vertical, 10).background(HColor.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).accessibilityElement(children: .combine)
    }
}

struct PiCard: View {
    let store: Store, p: HPi
    @State private var sure = false
    var body: some View {
        Card(symbol: "cpu.fill", title: p.name, sub: p.on ? "On for " + HText.up(p.up ?? 0) : "Not reachable", glow: p.on ? HColor.hex(0x8FD9B6) : HColor.hex(0xFFB3A5)) {
            if p.on {
                HStack(spacing: 10) { fact("\(p.temp ?? 0)°", "Heat"); fact("\(p.mem ?? 0)%", "Memory"); fact("\(p.disk ?? 0)%", "Card full") }
                if p.weak == true { Label("It got too little power at least once since its last start. Check the power supply.", systemImage: "bolt.trianglebadge.exclamationmark.fill").font(.footnote).foregroundStyle(HColor.amber) }
                if p.control == true {
                    if let h = p.hole {
                        HStack { Text("Ad blocker").font(.headline); Spacer(); Text(h ? "On" : "Off").foregroundStyle(h ? HColor.dim : HColor.amber) }
                        HStack(spacing: 10) { if h { Do("Off, 5 min", "shield.slash") { _ = await store.tell("pi/\(p.name)/hole-off") }; Do("Off, 1 hour", "shield.slash") { _ = await store.tell("pi/\(p.name)/hole-hour") } } else { Do("Ad blocker on", "shield.fill", strong: true) { _ = await store.tell("pi/\(p.name)/hole-on") } } }
                    }
                    Do("Restart", "arrow.clockwise") { sure = true }
                } else {
                    Text("To restart it from here, run this once on the Pi of this app:").font(.footnote).foregroundStyle(HColor.dim)
                    Text("bash ~/work/tvremote/pi-control.sh").font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                }
            }
        }
        .confirmationDialog(p.hole != nil ? "Restart \(p.name)? The internet at home pauses for about a minute, and so does the BTC Terminal." : "Restart \(p.name)? This app and My Health pause for about a minute.", isPresented: $sure, titleVisibility: .visible) { Button("Restart \(p.name)", role: .destructive) { Task { _ = await store.tell("pi/\(p.name)/restart") } } }
    }
    private func fact(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) { Text(v).font(.title3.bold()).monospacedDigit(); Text(t).font(.caption).foregroundStyle(HColor.dim) }.frame(maxWidth: .infinity).padding(.vertical, 10).background(HColor.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).accessibilityElement(children: .combine)
    }
}

// MARK: the widgets, as pictures

struct WidgetsPage: View {
    let got: HGot
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(["Hold a free place on the home screen", "Tap Edit, then Add Widget", "Search for My Home and choose one"].enumerated()), id: \.offset) { i, t in
                            HStack(spacing: 10) { Text("\(i + 1)").font(.footnote.bold()).foregroundStyle(HColor.dark).frame(width: 24, height: 24).background(HColor.amber, in: Circle()); Text(t).font(.subheadline) }
                        }
                        Text("Also in the Control Centre: tap +, Add a Control, and search for My Home. There are switches for the main light, the colour light and the TV.").font(.footnote).foregroundStyle(HColor.dim)
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(HColor.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    ForEach(HKind.allCases) { k in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) { Text(k.title).font(.title3.bold()); if k.big { Text("NEW").font(.caption.bold()).foregroundStyle(HColor.dark).padding(.horizontal, 8).padding(.vertical, 3).background(HColor.amber, in: Capsule()) } }; Text(k.say).font(.subheadline).foregroundStyle(HColor.dim)
                            ForEach(k.fams, id: \.self) { Self.one(k, $0, got).allowsHitTesting(false).frame(maxWidth: .infinity) }
                        }
                    }
                }.padding(16)
            }
            .background(HColor.ground).navigationTitle("Widgets").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.foregroundStyle(HColor.ink).preferredColorScheme(.dark)
    }
    static func one(_ k: HKind, _ f: HFam, _ g: HGot, flat: Bool = false, failed: String? = nil, armed: Set<String> = []) -> some View {
        HBoard(kind: k, fam: f, got: g, flat: flat, failed: failed, armed: armed).frame(width: f == .small ? 158 : 338, height: f == .page ? 552 : f == .large ? 354 : 158)
            .background { if flat { HColor.hex(0x33596B) } else { k.back(g.feed) } }.clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
    #if DEBUG
    /// Every widget in every size as a picture for the test.
    @MainActor static func draw(_ g: HGot) {
        func save(_ name: String, _ v: some View) { let r = ImageRenderer(content: v.padding(14).background(Color.gray).environment(\.colorScheme, .dark)); r.scale = 2; try? r.uiImage?.pngData()?.write(to: URL(fileURLWithPath: "/tmp/shots/board-house-\(name).png")) }
        func all(_ g: HGot, _ flat: Bool) -> some View {
            HStack(alignment: .top, spacing: 14) { ForEach(HKind.allCases.filter { !$0.big }) { k in VStack(spacing: 14) { ForEach(k.fams, id: \.self) { one(k, $0, g, flat: flat, armed: ["pi-one"]) } } } }
        }
        /// The new ones at the size of the iPhone it was made for, and at a smaller one
        func big(_ g: HGot, _ flat: Bool = false, _ w: CGFloat = 364, _ armed: Set<String> = []) -> some View {
            HStack(alignment: .top, spacing: 14) { ForEach(HKind.allCases.filter(\.big)) { k in
                HBoard(kind: k, fam: k.fams[0], got: g, flat: flat, armed: armed).frame(width: k == .water ? w * 0.467 : w, height: k == .water ? w * 0.467 : k == .squares ? w * 1.05 : w * 1.626)
                    .background { if flat { HColor.hex(0x33596B) } else { k.back(g.feed) } }.clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous)) } }
        }
        func dish(_ d: HDish) -> HGot { var x = g; x.feed?.dish = d; return x }
        save("a", all(g, false)); save("flat", all(g, true))
        var off = g; off.feed?.lights[0].on = false; off.feed?.lights[0].main = false; off.feed?.lights[0].ring?.on = false; off.feed?.tv = HTV(on: false, paired: true); off.feed?.dish = HDish(state: "setup"); off.feed?.pis = [HPi(name: "pi-one", on: true, up: 90, temp: 51, mem: 40, disk: 26), HPi(name: "pi-two", on: false)]
        save("off", all(off, false))
        let soon = Date().timeIntervalSince1970
        var busy = g; busy.feed?.lights[0].temp = 30; busy.feed?.lights[0].ring?.hue = 240; busy.feed?.dish = HDish(state: "run", remote: true, program: "Eco 50°", end: soon + 4320, progress: 45)
        busy.feed?.dryer?.tank = false; busy.feed?.dryer?.water = 60; busy.feed?.dryer?.end = soon + 2520
        save("big", big(busy)); save("big-small", big(busy, false, 338)); save("big-flat", big(busy, true))
        off.feed?.dryer = HDryer(state: "ok", power: "Off", on: false, run: "idle", running: false, mins: 220, dry: "Normal", remote: false, tank: false); save("big-off", big(off))
        busy.feed?.dryer?.tank = true; busy.feed?.dish = HDish(state: "ready", door: false, remote: true, programs: [HProgram(key: "Dishcare.Dishwasher.Program.Eco50", name: "Eco 50°")]); save("big-full", big(busy, false, 364, ["dryer"]))
        let t = Date().timeIntervalSince1970, eco = [HProgram(key: "Dishcare.Dishwasher.Program.Eco50", name: "Eco 50°")]
        save("more", HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 14) { one(.dish, .small, dish(HDish(state: "ready", door: false, remote: true, programs: eco))); one(.dish, .small, dish(HDish(state: "ready", door: true, remote: false, programs: eco))); one(.dish, .small, dish(HDish(state: "run", program: "Intensive 70°", end: t + 8000, progress: 30))) }
            VStack(spacing: 14) { one(.dish, .small, dish(HDish(state: "later", program: "Eco 50°", begin: t + 9000))); one(.dish, .small, dish(HDish(state: "done"))); one(.dish, .small, dish(HDish(state: "waiting"))) }
            VStack(spacing: 14) { one(.light, .medium, HGot(trouble: "x")); one(.light, .medium, g, failed: "The light does not answer. Is it switched on at the wall?"); one(.home, .medium, dish(HDish(state: "run", end: t + 5000))) }
        })
    }
    #endif
}
