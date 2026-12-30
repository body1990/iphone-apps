import SwiftUI
import WidgetKit

/// "Widgets" under More: all of them with the real prices, one look for all, and how they get onto the home screen.
struct WidgetsPage: View {
    @Environment(\.dismiss) private var dismiss
    @State private var got: [WKind: WGot] = [:]
    @State private var fam: [WKind: WFam] = [:]
    @State private var look = WLook()
    @State private var loaded = false
    @State private var failed = false
    @State private var saving: Task<Void, Never>?

    private static let grounds = [("black", "Black"), ("graphite", "Graphite"), ("navy", "Navy"), ("light", "White")]
    private static let colours = [("green", "Green, red"), ("blue", "Blue, orange"), ("grey", "Black, white")]
    private static let orders = [("mine", "My order"), ("moves", "Biggest move"), ("best", "Best first")]
    private let orange = Color(red: 0.969, green: 0.576, blue: 0.102), card = Color(white: 1, opacity: 0.06)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    how
                    choose("Background", Self.grounds, \.ground); choose("Colours", Self.colours, \.colors); choose("Order in the lists", Self.orders, \.order)
                    if failed { Label("The Pi did not keep this. Is there a connection?", systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(orange) }
                    ForEach(WKind.allCases) { preview($0) }
                    Text("iOS decides how often a widget gets new prices, usually every 15 minutes or more. The round arrow on a widget asks at once.").font(.footnote).foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .background(Color(red: 0.05, green: 0.063, blue: 0.09)).navigationTitle("Widgets").navigationBarTitleDisplayMode(.large)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(orange).preferredColorScheme(.dark)
        .task { await load() }
    }

    private var how: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(["Hold a free place on the home screen", "Tap Edit, then Add Widget", "Search for BTC Terminal and choose one"].enumerated()), id: \.offset) { i, t in
                HStack(spacing: 10) { Text("\(i + 1)").font(.footnote.bold()).foregroundStyle(.black).frame(width: 22, height: 22).background(orange, in: Circle()); Text(t).font(.subheadline) }
            }
            Text("To change one of them: hold the widget, then Edit Widget. There you choose the list, the coin and its own colours.").font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14).background(card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func choose(_ title: String, _ all: [(String, String)], _ path: WritableKeyPath<WLook, String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Picker(title, selection: Binding(get: { look[keyPath: path] }, set: { look[keyPath: path] = $0; keep() })) { ForEach(all, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.segmented).disabled(!loaded)
        }
    }

    private func preview(_ k: WKind) -> some View {
        let f = fam[k] ?? .medium, size = f == .small ? CGSize(width: 158, height: 158) : f == .medium ? CGSize(width: 338, height: 158) : CGSize(width: 338, height: 354), s = WStyle(look)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(k.title).font(.title3.bold()); Spacer()
                Picker("Size", selection: Binding(get: { f }, set: { fam[k] = $0 })) { ForEach(k.fams, id: \.self) { Text($0 == .small ? "S" : $0 == .medium ? "M" : "L").tag($0) } }.pickerStyle(.segmented).frame(width: CGFloat(k.fams.count) * 40)
            }
            Text(k.say).font(.subheadline).foregroundStyle(.secondary)
            Group { if let g = got[k] { WBoard(kind: k, fam: f, got: g, style: s) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) } }
                .frame(width: size.width, height: size.height).background(s.back).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 0.5)).allowsHitTesting(false).frame(maxWidth: .infinity)
                .accessibilityIdentifier("board-" + k.rawValue)
        }
    }

    private func load() async {
        async let list = WidgetPi.ask("what=list"), coin = WidgetPi.ask("what=coin&k=" + "binance:spot:BTCUSDT".webSafe), btc = WidgetPi.ask("what=btc"), buys = WidgetPi.ask("what=coins")
        let l = await list
        for k in [WKind.watch, .heat, .range, .race] { got[k] = l }
        if let x = l.feed?.look { look = x }
        loaded = l.feed != nil && l.trouble == nil
        got[.coin] = await coin; got[.btc] = await btc; got[.buys] = await buys
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "boards") { draw() }
        #endif
    }

    /// The Pi keeps the look, so it is there for the widgets and after a new installation.
    private func keep() {
        saving?.cancel()
        saving = Task {
            try? await Task.sleep(for: .milliseconds(500))
            if Task.isCancelled { return }
            failed = !(await WidgetPi.save(look))
            if !failed { WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    #if DEBUG
    /// Every widget in every size as a picture for the test, without scrolling through the page.
    private func draw() {
        let have = got                     // the pictures are drawn later, when the page's own memory cannot be read
        func save(_ name: String, _ v: some View) { let r = ImageRenderer(content: v.environment(\.colorScheme, .dark)); r.scale = 2; try? r.uiImage?.pngData()?.write(to: URL(fileURLWithPath: "/tmp/shots/board-\(name).png")) }
        func one(_ k: WKind, _ f: WFam, _ g: WGot, _ s: WStyle, _ page: Int = 0, _ now: Date = Date()) -> some View {
            WBoard(kind: k, fam: f, got: g, style: s, page: page, slot: "x", now: now).frame(width: f == .small ? 158 : 338, height: f == .large ? 354 : 158)
                .background { if s.flat { Color(red: 0.2, green: 0.35, blue: 0.42) } else { s.back } }.clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        func sheet(_ name: String, _ s: WStyle, _ page: Int = 0, _ later: Double = 0) {
            for (n, kinds) in [("1", [WKind.watch, .heat, .range]), ("2", [WKind.race, .coin, .btc, .buys])] {
                save(name + n, HStack(alignment: .top, spacing: 14) {
                    ForEach(kinds) { k in VStack(spacing: 14) { ForEach(k.fams, id: \.self) { one(k, $0, have[k] ?? WGot(), s, page, Date().addingTimeInterval(later)) } } }
                }.padding(14).background(Color.gray))
            }
        }
        sheet("a", WStyle()); sheet("b", WStyle(ground: "light", colors: "blue", order: "best")); sheet("c", WStyle(ground: "navy", colors: "grey", order: "moves"), 1, 4200)
        var flat = WStyle(); flat.flat = true; sheet("d", flat)
        func some(_ n: Int) -> WGot { var g = have[.heat] ?? WGot(); let r = Array((g.feed?.rows ?? []).prefix(n)); g.feed?.rows = r; return g }
        var calm = have[.buys] ?? WGot(); calm.feed?.buys = []; var crash = have[.btc] ?? WGot(); crash.feed?.crash = "near"; crash.feed?.light = true; crash.feed?.days = nil
        var three = have[.buys] ?? WGot(); if let b = three.feed?.buys?.first, let t = three.feed?.top { three.feed?.buys = [b] + t.prefix(3).map { var x = b; x.s = $0.s; x.k = $0.k; return x } }
        save("e1", HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 14) { ForEach([1, 2, 3, 5, 6], id: \.self) { one(.heat, .medium, some($0), WStyle()) } }
            VStack(spacing: 14) { ForEach([3, 10, 17], id: \.self) { one(.heat, .large, some($0), WStyle()) } }
            VStack(spacing: 14) { one(.buys, .medium, calm, WStyle()); one(.buys, .large, calm, WStyle()); one(.buys, .medium, three, WStyle()); one(.buys, .large, three, WStyle()) }
        }.padding(14).background(Color.gray))
        save("e2", HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 14) { one(.btc, .small, crash, WStyle()); one(.btc, .medium, crash, WStyle()); one(.btc, .large, crash, WStyle()) }
            VStack(spacing: 14) { one(.watch, .small, WGot(trouble: .update), WStyle()); one(.watch, .medium, WGot(trouble: .line), WStyle()); one(.watch, .small, WGot(trouble: .address), WStyle(ground: "light")); one(.watch, .medium, some(1), WStyle()); one(.watch, .small, some(0), WStyle()) }
            VStack(spacing: 14) {
                WBoard(kind: .watch, fam: .rect, got: have[.watch] ?? WGot()).frame(width: 160, height: 72); WBoard(kind: .coin, fam: .rect, got: have[.coin] ?? WGot()).frame(width: 160, height: 72)
                WBoard(kind: .coin, fam: .inline, got: have[.coin] ?? WGot()).frame(width: 220, height: 24)
            }.foregroundStyle(.white)
        }.padding(14).background(Color.gray))
    }
    #endif
}
