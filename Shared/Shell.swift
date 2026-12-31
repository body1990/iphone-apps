import LocalAuthentication
import SafariServices
import SwiftUI
import UIKit
import WebKit

struct Tab {
    let title, symbol, hash: String
    var pages: [String] = []
    /// Runs in the page instead of going to `hash`.
    var js: String?
}

struct Look {
    var tabs: [Tab]
    var light: UIColor, dark: UIColor, accent: UIColor
    var policy: String
    /// Runs before the pages do.
    var script = ""
    /// For pages that only exist in one colour.
    var style = UIUserInterfaceStyle.unspecified
    /// Pages that scroll as a whole can be pulled down to refresh.
    var pulls = true
    /// Does the iPhone's bar show before the pages have said anything? Pages with a bar of their own would let it flash at every start.
    var bar = true
}

struct ShellView: UIViewControllerRepresentable {
    let shell: Shell
    func makeUIViewController(context: Context) -> Shell { shell }
    func updateUIViewController(_ c: Shell, context: Context) {}
}

/// The frame of the app: the pages, the iPhone's own bar at the bottom, and everything a page cannot do by itself.
final class Shell: UIViewController, UITabBarDelegate, WKScriptMessageHandlerWithReply, WKNavigationDelegate, WKUIDelegate {
    let look: Look, pages = Pages(), backend: Backend
    private(set) var web: WKWebView!
    private let bar = UITabBar(), pull = UIRefreshControl(), cover = UIView()
    private let server: PageServer, holder = UIViewController()
    private lazy var barHeight = bar.heightAnchor.constraint(equalToConstant: 83)
    private var place = "", stale = false, ready = false, unlocking = false, away: Date?

    init(look: Look, backend: Backend) {
        self.look = look; self.backend = backend
        server = PageServer(pages: pages, policy: look.policy); server.backend = backend
        barOn = look.bar
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let l = look, ground = UIColor { $0.userInterfaceStyle == .dark ? l.dark : l.light }
        view.backgroundColor = ground
        if look.style == .unspecified { overrideUserInterfaceStyle = Self.named(UserDefaults.standard.string(forKey: "theme.last") ?? "") }      // the colour of last time, so nothing flashes at the start
        let c = WKWebViewConfiguration()
        c.setURLSchemeHandler(server, forURLScheme: "mh")
        c.allowsInlineMediaPlayback = true
        c.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "mh")
        c.userContentController.addUserScript(WKUserScript(source: "window.MHState = \(stateText);\n" + Self.bridge + look.script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web = WKWebView(frame: view.bounds, configuration: c)
        web.navigationDelegate = self; web.uiDelegate = self
        web.isOpaque = false; web.backgroundColor = ground; web.scrollView.backgroundColor = ground
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsBackForwardNavigationGestures = true
        web.allowsLinkPreview = false
        #if DEBUG
        web.isInspectable = true
        #endif
        pull.addAction(UIAction { [weak self] _ in Task { await self?.backend.refresh(); self?.pull.endRefreshing() } }, for: .valueChanged)
        if look.pulls { web.scrollView.refreshControl = pull } else { web.scrollView.bounces = false }
        bar.items = look.tabs.enumerated().map { UITabBarItem(title: $1.title, image: UIImage(systemName: $1.symbol), tag: $0) }
        bar.tintColor = look.accent; bar.delegate = self; bar.selectedItem = bar.items?.first; bar.isHidden = !barOn
        // the pages live in a frame of their own: it alone is told that the bar covers a part of it, the bar must not hear of it
        addChild(holder); holder.view.frame = view.bounds; holder.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]; view.addSubview(holder.view); holder.didMove(toParent: self)
        web.frame = holder.view.bounds; web.autoresizingMask = [.flexibleWidth, .flexibleHeight]; holder.view.addSubview(web)
        bar.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(bar)
        NSLayoutConstraint.activate([barHeight,
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor), bar.trailingAnchor.constraint(equalTo: view.trailingAnchor), bar.bottomAnchor.constraint(equalTo: view.bottomAnchor)])
        makeCover()
        let n = NotificationCenter.default
        n.addObserver(self, selector: #selector(leaving), name: UIApplication.willResignActiveNotification, object: nil)
        n.addObserver(self, selector: #selector(gone), name: UIApplication.didEnterBackgroundNotification, object: nil)
        n.addObserver(self, selector: #selector(back), name: UIApplication.didBecomeActiveNotification, object: nil)
        n.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.typing = true } }
        n.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.typing = false } }
        reload()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let high = 49 + view.safeAreaInsets.bottom
        if barHeight.constant != high { barHeight.constant = high }
        let covered: CGFloat = barOn ? 49 : 0
        if holder.additionalSafeAreaInsets.bottom != covered { holder.additionalSafeAreaInsets.bottom = covered }
        pull.bounds.origin.y = -view.safeAreaInsets.top
    }

    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); if Home.url == nil { askAddress() } }

    func reload() {
        stale = false; ready = false
        web.load(URLRequest(url: URL(string: "mh://app/" + place)!))
    }

    /// Goes to a place on the pages, also when the app is only just starting.
    func open(_ hash: String) {
        place = hash
        guard web != nil else { return }
        if let p = presentedViewController, !(p is UIAlertController) { p.dismiss(animated: false) }
        if ready { run("if (location.hash === \(hash.quoted)) dispatchEvent(new Event('hashchange')); else location.hash = \(hash.quoted)") } else { reload() }
    }

    /// A screen of the app itself lies over the pages, under the lock.
    func lay(_ v: UIViewController) {
        addChild(v); v.view.frame = view.bounds; v.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]; view.insertSubview(v.view, belowSubview: cover); v.didMove(toParent: self)
    }
    /// Asks for the face before something that only the owner may do.
    func owner(_ why: String) async -> Bool {
        guard !unlocking else { return false }
        unlocking = true; defer { unlocking = false }
        return await Self.isOwner(why)
    }

    /// New pages have arrived. They come in when nobody is looking.
    func newPages() { stale = true }

    // MARK: talking with the pages

    private var stateText: String {
        guard let d = try? JSONSerialization.data(withJSONObject: backend.state), let s = String(data: d, encoding: .utf8) else { return "{}" }
        return s
    }
    func push() { guard web != nil else { return }; run("window.MHApp && MHApp.push(\(stateText))") }
    func event(_ name: String) { run("dispatchEvent(new Event(\(name.quoted)))") }
    func run(_ js: String) { web?.evaluateJavaScript(js, completionHandler: nil) }

    static let bridge = """
    (() => {
      const H = webkit.messageHandlers.mh, real = window.fetch.bind(window), post = m => H.postMessage(m);
      const b64 = b => new Promise((ok, no) => { const r = new FileReader(); r.onload = () => ok(r.result.slice(r.result.indexOf(',') + 1)); r.onerror = no; r.readAsDataURL(b); });
      window.fetch = async (u, o = {}) => {
        const url = new URL(typeof u === 'string' ? u : u.url || String(u), location.href);
        if (url.protocol !== 'mh:' || !url.pathname.startsWith('/api/')) return real(u, o);
        if (o.signal?.aborted) throw new DOMException('Aborted', 'AbortError');
        const m = { do: 'api', path: url.pathname + url.search, method: o.method || 'GET', type: new Headers(o.headers || {}).get('Content-Type') || '' }, b = o.body;
        if (typeof b === 'string') m.text = b; else if (b instanceof Blob) m.b64 = await b64(b); else if (b) m.b64 = await b64(new Blob([b]));
        const wait = post(m), stop = o.signal && new Promise((_, no) => o.signal.addEventListener('abort', () => no(new DOMException('Aborted', 'AbortError')), { once: true }));
        let r; try { r = await (stop ? Promise.race([wait, stop]) : wait); } catch (e) { if (e?.name === 'AbortError') throw e; throw new TypeError(String(e?.message || e)); }
        return new Response([204, 205, 304].includes(r.status) ? null : r.body, { status: r.status, headers: { 'Content-Type': r.type } });
      };
      const click = HTMLAnchorElement.prototype.click;           // a picture or a file that the page has made itself
      HTMLAnchorElement.prototype.click = function () { if (!this.download || !this.href.startsWith('blob:')) return click.call(this); const name = this.download; real(this.href).then(r => r.blob()).then(b64).then(b => post({ do: 'file', name, b64: b })).catch(() => {}); };
      window.print = () => { post({ do: 'print' }); };
      window.MHApp = { state: window.MHState || {}, call: m => post(m).catch(() => false), push(s) { this.state = s; dispatchEvent(new Event('mh-app')); } };
      document.documentElement.classList.add('in-app');
      const page = () => post({ do: 'page', hash: location.hash });
      addEventListener('hashchange', page); addEventListener('DOMContentLoaded', () => { post({ do: 'ready' }); page(); });
      const look = () => { let t = ''; try { t = window.MHTheme || localStorage.getItem('mh-theme') || ''; } catch {} post({ do: 'theme', theme: t }); };
      addEventListener('mh-theme', look); addEventListener('DOMContentLoaded', look);
    })();

    """

    func userContentController(_ u: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, message.frameInfo.securityOrigin.protocol == "mh", let m = message.body as? [String: Any], let what = m["do"] as? String else { return replyHandler(nil, "no") }
        switch what {
        case "api":
            let body = (m["text"] as? String).map { Data($0.utf8) } ?? (m["b64"] as? String).flatMap { Data(base64Encoded: $0) }
            Task {
                do {
                    let a = try await backend.web(m["path"] as? String ?? "", m["method"] as? String ?? "GET", body, m["type"] as? String)
                    replyHandler(["status": a.status, "type": a.type, "body": String(decoding: a.data, as: UTF8.self)], nil)
                } catch { replyHandler(nil, error.localizedDescription) }
            }
        case "page":
            arrived(m["hash"] as? String ?? "")
            if let i = m["tab"] as? Int, look.tabs.indices.contains(i) { choose(i) }
            if let on = m["bar"] as? Bool { barOn = on }
            if let dot = m["dot"] as? Bool { bar.items?.last?.badgeValue = dot ? "" : nil }
            replyHandler(true, nil)
        case "ready": ready = true; push(); replyHandler(true, nil)              // what happened before there was a page
        case "file":
            if let n = m["name"] as? String, let d = (m["b64"] as? String).flatMap({ Data(base64Encoded: $0) }) { hand(d, (n as NSString).lastPathComponent) }
            replyHandler(true, nil)
        case "theme":
            // a colour chosen in the app also counts for the clock and the bar
            let t = m["theme"] as? String ?? ""
            style = look.style != .unspecified ? look.style : Self.named(t)
            if look.style == .unspecified { UserDefaults.standard.set(t, forKey: "theme.last"); overrideUserInterfaceStyle = style }
            view.window?.overrideUserInterfaceStyle = style; replyHandler(true, nil)
        case "print": printPage(); replyHandler(true, nil)
        case "face": Task { replyHandler(await setFace(m["on"] as? Bool ?? false), nil) }
        default: Task { replyHandler(await backend.message(what, m), nil) }
        }
    }

    private var style = UIUserInterfaceStyle.unspecified
    private static func named(_ t: String) -> UIUserInterfaceStyle { t == "dark" ? .dark : t == "light" ? .light : .unspecified }
    /// Some pages use the whole screen, and the keyboard needs the place too.
    private var barOn = true { didSet { if barOn != oldValue { bar.isHidden = !barOn || typing; view.setNeedsLayout() } } }
    private var typing = false { didSet { bar.isHidden = !barOn || typing } }
    private var chosen = 0
    private func choose(_ i: Int) { chosen = i; bar.selectedItem = bar.items?[i] }

    // MARK: the bar

    private func arrived(_ h: String) {
        place = h
        let p = h.replacingOccurrences(of: "#/", with: "").replacingOccurrences(of: "#", with: "").split(separator: "/").first.map(String.init) ?? ""
        if let i = look.tabs.firstIndex(where: { $0.pages.contains(p) }) { choose(i) }
    }

    func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
        let t = look.tabs[item.tag].hash
        UISelectionFeedbackGenerator().selectionChanged()
        if let js = look.tabs[item.tag].js {                                        // the page says where it really is
            run(js)
            // iOS marks the button once more after this function, so the true place is set a moment later ("More" is no place)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in guard let self else { return }; choose(chosen) }
            return
        }
        if place == t || place.isEmpty && item.tag == 0 { run("scrollTo({ top: 0, behavior: 'smooth' })") } else { run("location.hash = \(t.quoted)") }
    }

    // MARK: links, files, questions

    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        guard let url = a.request.url else { return decisionHandler(.cancel) }
        if url.scheme == "mh" {
            if a.shouldPerformDownload || url.path().hasPrefix("/api/") && a.targetFrame?.isMainFrame != false { decisionHandler(.cancel); share(url); return }
            return decisionHandler(.allow)
        }
        if url.scheme == "about" || url.scheme == "blob" { return decisionHandler(.allow) }
        if a.targetFrame?.isMainFrame == false { return decisionHandler(.allow) }
        decisionHandler(.cancel); outside(url)
    }

    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url { outside(u) }
        return nil
    }

    private func outside(_ url: URL) {
        if url.scheme == "https" || url.scheme == "http" { let s = SFSafariViewController(url: url); s.preferredControlTintColor = look.accent; present(s, animated: true) } else { UIApplication.shared.open(url) }
    }

    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { reload() }

    private func share(_ url: URL) {
        Task {
            let q = url.query(percentEncoded: true).map { "?" + $0 } ?? ""
            var got = pages.file(url.lastPathComponent)
            if url.path().hasPrefix("/api/") { got = try? await backend.web(url.path(percentEncoded: true) + q, "GET", nil, nil) }
            guard let a = got, a.status == 200 else { return say("That did not work", "There is no connection to the Pi.") }
            let day = Date.now.formatted(.iso8601.year().month().day())
            hand(a.data, url.path().hasPrefix("/api/") ? "\(Self.name) \(day).\(url.pathExtension)" : url.lastPathComponent)
        }
    }

    static var name: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "App" }

    private func hand(_ data: Data, _ name: String) {
        let f = FileManager.default.temporaryDirectory.appending(path: name)
        try? data.write(to: f, options: [.atomic, .completeFileProtection])
        let v = UIActivityViewController(activityItems: [f], applicationActivities: nil)
        v.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: f) }
        present(v, animated: true)
    }

    private func printPage() {
        let p = UIPrintInteractionController.shared, i = UIPrintInfo(dictionary: nil)
        i.outputType = .general; i.jobName = web.title ?? "Report"; p.printInfo = i; p.printFormatter = web.viewPrintFormatter()
        p.present(animated: true)
    }

    func say(_ title: String, _ text: String?) {
        let a = UIAlertController(title: title, message: text, preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .default)); present(a, animated: true)
    }

    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage t: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable () -> Void) {
        let a = UIAlertController(title: nil, message: t, preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() }); present(a, animated: true)
    }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage t: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: t, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) }); a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) }); present(a, animated: true)
    }
    func webView(_ w: WKWebView, runJavaScriptTextInputPanelWithPrompt t: String, defaultText d: String?, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable (String?) -> Void) {
        let a = UIAlertController(title: nil, message: t, preferredStyle: .alert); a.addTextField { $0.text = d }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) }); a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(a.textFields?.first?.text) }); present(a, animated: true)
    }

    /// Says something and waits until it was answered.
    func tell(_ title: String, _ text: String, _ button: String) async {
        while presentedViewController != nil || view.window == nil { try? await Task.sleep(for: .milliseconds(300)) }
        await withCheckedContinuation { (go: CheckedContinuation<Void, Never>) in
            let a = UIAlertController(title: title, message: text, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: button, style: .default) { _ in go.resume() })
            present(a, animated: true)
        }
    }

    /// The name and password of a website that asks for them.
    func askLogin(_ user: String, _ text: String) async -> (String, String) {
        while presentedViewController != nil || view.window == nil { try? await Task.sleep(for: .milliseconds(300)) }
        return await withCheckedContinuation { go in
            let a = UIAlertController(title: "Sign in", message: text, preferredStyle: .alert)
            a.addTextField { $0.text = user; $0.placeholder = "Name"; $0.autocapitalizationType = .none; $0.autocorrectionType = .no; $0.textContentType = .oneTimeCode }
            // not a password field for iOS: it would offer to save a wrong one and then fill it in again and again. The app keeps the right one itself.
            a.addTextField { f in
                f.placeholder = "Password"; f.isSecureTextEntry = true; f.textContentType = .oneTimeCode; f.autocapitalizationType = .none; f.autocorrectionType = .no
                let eye = UIButton(type: .system); eye.setImage(UIImage(systemName: "eye"), for: .normal); eye.accessibilityLabel = "Show password"; eye.frame = CGRect(x: 0, y: 0, width: 36, height: 30)
                eye.addAction(UIAction { [weak f, weak eye] _ in f?.isSecureTextEntry.toggle(); eye?.setImage(UIImage(systemName: f?.isSecureTextEntry == true ? "eye" : "eye.slash"), for: .normal) }, for: .touchUpInside)
                f.rightView = eye; f.rightViewMode = .always
            }
            a.addAction(UIAlertAction(title: "Open", style: .default) { _ in go.resume(returning: (a.textFields?.first?.text ?? "", (a.textFields?.last?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines))) })
            present(a, animated: true) { if !user.isEmpty { a.textFields?.last?.becomeFirstResponder() } }
        }
    }

    /// Only when the app file came without an address.
    private func askAddress() {
        let a = UIAlertController(title: "Where is your Pi?", message: "Type the address of the website, as in Safari.", preferredStyle: .alert)
        a.addTextField { $0.placeholder = "http://100.…"; $0.keyboardType = .URL; $0.autocapitalizationType = .none; $0.autocorrectionType = .no }
        a.addAction(UIAlertAction(title: "Connect", style: .default) { [weak self] _ in
            var s = (a.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespaces); if !s.contains("://") { s = "http://" + s }
            if let u = URL(string: s), u.host() != nil { UserDefaults.standard.set(s, forKey: "address"); self?.reload() } else { self?.askAddress() }
        })
        present(a, animated: true)
    }

    // MARK: Face ID

    static var face: Bool { UserDefaults.standard.bool(forKey: "face") }

    private func makeCover() {
        cover.backgroundColor = view.backgroundColor; cover.frame = view.bounds; cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]; cover.isHidden = !Self.face
        let b = UIButton(configuration: .borderedProminent(), primaryAction: UIAction(title: "Unlock") { [weak self] _ in self?.unlock() })
        b.tintColor = look.accent; b.translatesAutoresizingMaskIntoConstraints = false; cover.addSubview(b); view.addSubview(cover)
        NSLayoutConstraint.activate([b.centerXAnchor.constraint(equalTo: cover.centerXAnchor), b.centerYAnchor.constraint(equalTo: cover.centerYAnchor)])
    }
    @objc private func leaving() { if Self.face && !unlocking { cover.isHidden = false } }
    @objc private func gone() { away = Date() }
    @objc private func back() {
        if stale, let a = away, Date().timeIntervalSince(a) > 20 { reload() }
        if Self.face && !cover.isHidden { if let a = away, Date().timeIntervalSince(a) < 60 { cover.isHidden = true } else { unlock() } }
        away = nil
    }
    private func unlock() {
        guard !unlocking else { return }
        unlocking = true
        Task { if await Self.isOwner("Open your data") { cover.isHidden = true }; try? await Task.sleep(for: .milliseconds(600)); unlocking = false }
    }
    private static func isOwner(_ why: String) async -> Bool {
        let c = LAContext()
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }        // no code on this iPhone: never lock the owner out
        return (try? await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: why)) ?? false
    }
    private func setFace(_ on: Bool) async -> Bool {
        unlocking = true; defer { unlocking = false }
        guard LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil), await Self.isOwner(on ? "Turn the lock on" : "Turn the lock off") else { return false }
        UserDefaults.standard.set(on, forKey: "face"); push()
        return true
    }
}
