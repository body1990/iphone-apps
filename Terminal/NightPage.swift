import SwiftUI

/// "Set it up on this iPhone": four steps until the iPhone really rings at night.
struct NightPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var state = Ringer.state
    @State private var said = ""
    @State private var no: String?
    @State private var night: NightState?
    @State private var testing = false
    @State private var left = 0

    private var auto: Bool { (night?.auto ?? 0) > 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Four steps, about three minutes. Then your iPhone rings when the market crashes, on silent too.").foregroundStyle(Hue.soft)
                    step(1, "Allow alarms", state == .yes) {
                        switch state {
                        case .old: Text("This needs iOS 26.1 or newer.").foregroundStyle(Hue.down)
                        case .no: Text("Alarms are off for this app. Settings, Apps, BTC Terminal, Alarms.").foregroundStyle(Hue.soft); key("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }
                        case .ask: key("Allow alarms", true) { Task { no = await Ringer.allow(); state = Ringer.state } }; if let no { Text(no).font(.system(size: 14)).foregroundStyle(Hue.c(0xFFC27A)).accessibilityIdentifier("no-alarm") }
                        case .yes: Text("Allowed.").foregroundStyle(Hue.mute)
                        }
                    }
                    step(2, "Hear it once", UserDefaults.standard.bool(forKey: "tried")) {
                        Text("Put the iPhone on silent, tap the button and lock it. It rings after five seconds.").foregroundStyle(Hue.soft)
                        key(left > 0 ? "Rings in \(left)…" : "Ring in 5 seconds", state == .yes) { Task { await hear() } }.disabled(state != .yes || left > 0)
                    }
                    step(3, "Make the helper in Shortcuts", auto) {
                        Text("It hears the message of the Pi while you sleep. You make it once.").foregroundStyle(Hue.soft)
                        ForEach(Array(["Open Shortcuts and tap +", "Search for **Listen to the terminal** and tap it", "Tap **Automation**, choose **Notification**, then the app **ntfy**. No words to filter", "Turn **Confirm Before Run** off", "Tap the **i** button, **Privacy**, and turn **Allow Running When Locked** on"].enumerated()), id: \.offset) { i, t in
                            HStack(alignment: .top, spacing: 9) { Text("\(i + 1).").foregroundStyle(Hue.orange).monospacedDigit(); Text(.init(t)) }.font(.system(size: 15))
                        }
                        key("Open Shortcuts") { if let u = URL(string: "shortcuts://create-shortcut") { openURL(u) } }
                        Text("In some versions of iOS the words are a little different.").font(.system(size: 13)).foregroundStyle(Hue.mute)
                    }
                    step(4, "The real test", heard != nil) {
                        Text("The Pi sends its message, the helper hears it, the iPhone rings. Lock the iPhone right after the tap.").foregroundStyle(Hue.soft)
                        key(testing ? "Waiting for the helper…" : "Test the whole way", auto || state == .yes) { Task { await test() } }.disabled(testing)
                        if let h = heard { Text("Your iPhone answered after \(h) seconds. It works.").foregroundStyle(Hue.up) }
                        if !said.isEmpty { Text(said).foregroundStyle(Hue.c(0xFFC27A)) }
                    }
                    if let no = UserDefaults.standard.string(forKey: "rang.no") { Text("The last ring did not work: \(no)").font(.system(size: 14)).foregroundStyle(Hue.down) }
                    Text("Without the helper you still get the loud message of ntfy. The iPhone needs a connection to your Pi at night: leave Tailscale on.").font(.system(size: 14)).foregroundStyle(Hue.mute)
                }
                .font(.system(size: 16)).padding(16)
            }
            .background(Hue.ground).navigationTitle("Night Watch").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(Hue.orange).foregroundStyle(Hue.ink).preferredColorScheme(.dark).onChange(of: phase) { _, p in if p == .active { state = Ringer.state; Task { night = await WidgetPi.get("/api/night", NightState.self) ?? night } } }.task { night = await WidgetPi.get("/api/night", NightState.self) }
    }

    private var heard: Int? { if let t = night?.test, let h = t.heard, h > 0 { return max(1, Int(h - t.t)) }; return nil }
    private func hear() async {
        said = ""
        do { try await Ringer.ring("This is your crash alarm", "", "#night", in: 5) } catch { said = "That did not work: \(error.localizedDescription)"; return }
        UserDefaults.standard.set(true, forKey: "tried")
        for i in stride(from: 5, to: 0, by: -1) { left = i; try? await Task.sleep(for: .seconds(1)) }
        left = 0
    }
    private func test() async {
        testing = true; said = ""; defer { testing = false }
        guard let n = await WidgetPi.night(["test": true]) else { said = "No connection to the Pi."; return }
        night = n
        for _ in 0..<25 { try? await Task.sleep(for: .seconds(3)); if let n = await WidgetPi.get("/api/night", NightState.self) { night = n; if heard != nil { return } } }
        said = "The helper did not answer. Look at step 3 again: the app ntfy, Confirm Before Run off, Allow Running When Locked on."
    }

    private func step(_ n: Int, _ title: String, _ done: Bool, @ViewBuilder _ v: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Group { if done { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Hue.c(0x04160E)) } else { Text("\(n)").font(.system(size: 15, weight: .bold)).foregroundStyle(Hue.c(0x1C0F00)) } }.frame(width: 28, height: 28).background(done ? Hue.green : Hue.orange, in: Circle())
            VStack(alignment: .leading, spacing: 10) { Text(title).font(.system(size: 18, weight: .semibold)); v() }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(Card())
    }
    private func key(_ t: String, _ hot: Bool = false, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(t).font(.system(size: 16, weight: .bold)).foregroundStyle(hot ? Hue.c(0x1C0F00) : Hue.ink).frame(maxWidth: .infinity, minHeight: 48).background(hot ? Hue.orange : Hue.card2, in: Capsule()) }.buttonStyle(.plain)
    }
}
