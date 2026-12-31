import SwiftUI
import UserNotifications
import WidgetKit

@main struct TerminalApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup { ShellView(shell: delegate.shell).ignoresSafeArea().onOpenURL { if let p = WLink.place($0) { delegate.go(p) } } }
            .onChange(of: phase, initial: true) { _, p in
                if p == .active { Task { await delegate.front() } }
                if p == .background { WidgetCenter.shared.reloadAllTimelines() }       // the home screen shows the prices of now
            }
    }
}

@MainActor final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static weak var me: AppDelegate?
    let pi = TerminalPi(), start = Start()
    lazy var shell: Shell = {
        let tap = { (t: String) in "document.querySelector('#bbar [data-go=\"\(t)\"]')?.click()" }
        let s = Shell(look: Look(
            tabs: [Tab(title: "Cockpit", symbol: "house.fill", hash: "#home", js: tap("home")), Tab(title: "Markets", symbol: "chart.bar.fill", hash: "#mkt", js: tap("mkt")), Tab(title: "Trade", symbol: "scope", hash: "#desk", js: tap("desk")),
                   Tab(title: "Portfolio", symbol: "briefcase.fill", hash: "#pf", js: tap("pf")), Tab(title: "More", symbol: "ellipsis", hash: "#more", js: tap("more"))],
            light: UIColor(red: 0.027, green: 0.035, blue: 0.051, alpha: 1), dark: UIColor(red: 0.027, green: 0.035, blue: 0.051, alpha: 1), accent: UIColor(red: 0.969, green: 0.576, blue: 0.102, alpha: 1),
            policy: "default-src 'none'; script-src mh: 'unsafe-inline'; style-src mh: 'unsafe-inline'; img-src mh: data: blob:; font-src mh:; connect-src mh: blob: wss:; manifest-src mh:; base-uri 'none'; form-action 'none'",
            script: Self.script, style: .dark, pulls: false, bar: false), backend: pi)
        pi.shell = s
        s.loadViewIfNeeded(); s.lay(start.screen)
        return s
    }()

    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Self.me = self
        UNUserNotificationCenter.current().delegate = self
        pi.warm()
        return true
    }

    /// To a place on the pages, or to the start screen.
    func go(_ place: String) { if place == "#start" { start.show() } else { start.hide(); shell.open(place) } }

    /// The app has come to the front.
    func front() async {
        start.load(); Task { await Listener.listen("app") }
        await pi.newPages()
        #if DEBUG
        return
        #else
        // only for the reminder that the app has to be renewed
        if Signature.until != nil, pi.known { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
        await Renewal.plan("BTC Terminal")
        #endif
    }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner] }

    /// Fits the website into the app: its own bar makes room for the iPhone's, which follows it.
    private static let script = """
    (() => {
      const s = document.createElement('style');
      s.textContent = `@media (max-width:860px){html.in-app #bbar{opacity:0!important;pointer-events:none!important}html.in-app body:has(#sheet) #bbar{display:none!important}
        html.in-app main{padding-bottom:calc(20px + env(safe-area-inset-bottom))!important}html.in-app #toasts{bottom:calc(14px + env(safe-area-inset-bottom))!important}html.in-app #phRows{padding-bottom:calc(76px + env(safe-area-inset-bottom))!important}
        html.in-app #tab-mkt #phChip{bottom:calc(10px + env(safe-area-inset-bottom))!important}html.in-app #tab-mkt.phwl.phpan .tvPanel{padding-bottom:calc(10px + env(safe-area-inset-bottom))!important}}
        #mhoff{position:fixed;left:50%;transform:translateX(-50%);bottom:calc(12px + env(safe-area-inset-bottom));z-index:220;padding:9px 16px;border-radius:99px;background:#3a2a12;color:#ffd9a0;font:600 13px/1.2 system-ui;white-space:nowrap;pointer-events:none}`;
      document.documentElement.append(s);
      const off = () => { let e = document.getElementById('mhoff'); const o = MHApp.state.offline; if (o && !e && document.body) { e = document.createElement('div'); e.id = 'mhoff'; e.setAttribute('role', 'status'); e.textContent = 'No connection to the Pi'; document.body.append(e); } else if (!o && e) e.remove(); };
      addEventListener('mh-app', off);
      addEventListener('DOMContentLoaded', () => {
        off(); const b = document.getElementById('bbar'); if (!b) return; let last = '';
        const say = () => { const m = { do: 'page', hash: location.hash, tab: ['home', 'mkt', 'desk', 'pf', 'more'].indexOf(b.querySelector('.on')?.dataset.go), bar: b.offsetHeight > 0, dot: !!b.querySelector('.hasnew') }, k = JSON.stringify(m); if (k !== last) { last = k; MHApp.call(m); } };
        new ResizeObserver(say).observe(b); new MutationObserver(say).observe(b, { subtree: true, attributes: true, attributeFilter: ['class'] }); new MutationObserver(() => setTimeout(say, 50)).observe(document.body, { attributes: true, attributeFilter: ['data-tab', 'class'] }); say();
      });
    })();
    """
}
