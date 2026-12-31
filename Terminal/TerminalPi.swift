import Foundation
import Network
import SwiftUI
import WidgetKit

/// The connection to the BTC Terminal at home. Its address is an https one: the certificate proves that it is the right Pi, with Tailscale and without.
@MainActor final class TerminalPi: Backend {
    enum Trouble: LocalizedError {
        case none, noAddress
        var errorDescription: String? { self == .none ? "No connection to the Pi" : "The address of the Pi is missing" }
    }

    weak var shell: Shell?
    private let net: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil; c.httpShouldSetCookies = false; c.urlCache = nil; c.urlCredentialStorage = nil; c.timeoutIntervalForRequest = 90; c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()
    private var login: String? = Keychain.get("login") { didSet { Keychain.set("login", login) } }
    private var pin: String? = Keychain.get("pin") { didSet { Keychain.set("pin", pin) } }           // the portfolio is open on this iPhone
    private var asking: Task<Void, Never>?, looking = false
    private var offline = false { didSet { if offline != oldValue { shell?.push() } } }

    private func raw(_ path: String, _ method: String = "GET", _ body: Data? = nil, _ type: String? = nil) async throws -> (Data, HTTPURLResponse) {
        guard let home = Home.url, let url = URL(string: path, relativeTo: home) else { throw Trouble.noAddress }
        var r = URLRequest(url: url)
        r.httpMethod = method
        if method != "GET" { r.httpBody = body; r.setValue("1", forHTTPHeaderField: "X-BTC"); r.setValue(type?.isEmpty == false ? type : "application/json", forHTTPHeaderField: "Content-Type") }
        var safe = home.scheme == "https"
        #if DEBUG
        safe = true
        #endif
        if safe, let key = Home.key { r.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") } else if safe, let login { r.setValue("Basic " + login, forHTTPHeaderField: "Authorization") }
        if safe, let pin { r.setValue("btcpf=\(pin)", forHTTPHeaderField: "Cookie") }
        r.setValue("BTC Terminal app", forHTTPHeaderField: "User-Agent")
        do {
            let (d, a) = try await net.data(for: r)
            guard let a = a as? HTTPURLResponse else { throw Trouble.none }
            offline = false
            if let c = a.value(forHTTPHeaderField: "Set-Cookie"), let m = c.firstMatch(of: #/btcpf=([^;,\s]*)/#) { pin = m.1.isEmpty ? nil : String(m.1) }
            return (d, a)
        } catch let e as URLError {
            if e.code != .cancelled && e.code != .timedOut { offline = true }
            throw Trouble.none
        }
    }

    /// Asks once, however many answers are waiting for it.
    private func signIn(after used: String?) async {
        if let a = asking { return await a.value }
        if Home.key == nil, login != used { return }            // somebody else has just signed in
        let t = Task {
            guard let shell else { return }
            if Home.key != nil { return await shell.tell("The website needs its update", "It does not know the key of this app yet. Update the BTC website at home, then tap Try again. No password is needed.", "Try again") }
            let (u, p) = await shell.askLogin(Home.user, used == nil ? "The name and password of your BTC Terminal website. This iPhone keeps them, you type them only once." : "The website did not accept this password. It is the one of the BTC website, not of the Pi. Tap the eye to see what you type.")
            self.login = Data("\(u.trimmingCharacters(in: .whitespaces)):\(p)".utf8).base64EncodedString()
        }
        asking = t; await t.value; asking = nil
    }

    func web(_ path: String, _ method: String, _ body: Data?, _ type: String?) async throws -> Answer {
        while true {
            if let a = asking { await a.value }                         // nothing is sent with a password that was just refused
            let used = login
            let (d, a) = try await raw(path, method, body, type)
            if a.statusCode == 401, a.value(forHTTPHeaderField: "WWW-Authenticate") != nil { await signIn(after: used); continue }
            return Answer(status: a.statusCode, type: a.mimeType ?? "application/json", data: d)
        }
    }

    /// Signed in, so the first look at the app is over.
    var known: Bool { login != nil || Home.key != nil }

    /// The first question opens the line, so the pages do not wait for it.
    func warm() { Task { _ = try? await raw("/healthz") } }

    /// The Pi names its version. If the app has other pages, all of them are fetched and shown the next time.
    func newPages() async {
        guard !looking, let pages = shell?.pages else { return }
        looking = true; defer { looking = false }
        guard let build = await version(), build != pages.tag, let page = try? await web("/", "GET", nil, nil), page.status == 200 else { return }
        var html = String(decoding: page.data, as: UTF8.self), files: [String: Data] = [:]
        let names = Set(html.matches(of: #/(?:src|href)="([\w\-]+\.(?:js|css|svg|webmanifest))(?:\?v=[^"]*)?"/#).map { String($0.1) })
        for n in names { guard let a = try? await web("/" + n, "GET", nil, nil), a.status == 200 else { return }; files[n] = a.data }
        html = html.replacing(#/\?v=[\w.\-]+"/#, with: "\"")          // the app itself takes care of new versions
        files["index.html"] = Data(html.utf8)
        guard files.count > 10, await version() == build, pages.take(build, files) else { return }
        shell?.newPages()
    }
    private func version() async -> String? {
        guard let a = try? await web("/api/status", "GET", nil, nil), a.status == 200, let j = try? JSONSerialization.jsonObject(with: a.data) as? [String: Any] else { return nil }
        return j["build"] as? String
    }

    func refresh() async {}

    var state: [String: Any] {
        var s: [String: Any] = ["app": "btc", "offline": offline, "face": Shell.face, "widgets": true, "two": true]
        if let u = Signature.until { s["until"] = u.timeIntervalSince1970 }
        return s
    }
    func message(_ what: String, _ m: [String: Any]) async -> Any {
        switch what {
        case "say": Voice.say(m["text"] as? String ?? "", m["lang"] as? String ?? "en", tapped: m["tap"] as? Bool ?? false); return true
        case "buzz": Buzz.go(m["kind"] as? String ?? ""); return true
        case "owner": return await shell?.owner(m["why"] as? String ?? "Buy") ?? false
        case "live": if let n = await WidgetPi.get("/api/night/now?v=\(Listener.version)&how=page", NightNow.self) { await LiveTrades.sync(n.live ?? []) }; return true
        case "start": AppDelegate.me?.start.show(); return true
        case "night": return sheet(NightPage())
        case "widgets": break
        default: return false
        }
        if m["reload"] as? Bool == true { WidgetCenter.shared.reloadAllTimelines(); return true }      // the lists have changed
        return sheet(WidgetsPage())
    }
    @discardableResult func sheet(_ v: some View) -> Bool {
        guard let shell, shell.presentedViewController == nil else { return false }
        shell.present(UIHostingController(rootView: v), animated: true)
        return true
    }
}
