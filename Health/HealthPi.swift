import Foundation
import Network
import UIKit

/// The connection to the Pi, and the numbers of the last visit for when there is none.
@MainActor final class HealthPi: Backend {
    enum Trouble: LocalizedError {
        case none, noAddress, refused(String)
        var errorDescription: String? {
            switch self {
            case .none: "No connection to the Pi. Is Tailscale on?"
            case .noAddress: "The address of the Pi is missing."
            case .refused(let t): t
            }
        }
    }

    weak var shell: Shell?
    lazy var sync = HealthSync(pi: self)
    private let net: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil; c.httpShouldSetCookies = false; c.urlCache = nil; c.timeoutIntervalForRequest = 60; c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()
    private let watch = NWPathMonitor()
    private var token: String? = Keychain.get("session") { didSet { Keychain.set("session", token) } }
    private var proven: Date?, proving: Task<Void, Error>?
    private var dirty = false, checking = false, tag = UserDefaults.standard.string(forKey: "all.tag")
    private var offline: Date? { didSet { if (offline == nil) != (oldValue == nil) { shell?.push() } } }

    init() {
        watch.pathUpdateHandler = { [weak self] _ in Task { @MainActor in self?.proven = nil } }
        watch.start(queue: .main)
    }

    var signedIn: Bool { token != nil }

    // MARK: asking the Pi

    /// Without Tailscale this address may belong to a stranger. So the Pi first has to show that it knows our session, and only then gets anything.
    private func prove() async throws {
        guard let token else { return }
        if let p = proven, Date().timeIntervalSince(p) < 300 { return }
        if let p = proving { return try await p.value }
        let t = Task {
            let h = Hash.sha(token), n = Hash.hex((0..<16).map { _ in UInt8.random(in: 0...255) })
            let a = try await raw("/api/app/hello?d=\(Hash.sha(h))&n=\(n)", "GET", nil, nil, 6, cookie: false)
            guard let j = try? JSONSerialization.jsonObject(with: a.0) as? [String: Any], j["app"] as? String == "my-health" else { throw Trouble.none }
            guard let said = j["a"] as? String else { self.token = nil; return }              // it is the Pi, but it has signed this iPhone out
            guard said == Hash.hmac(n, key: h) else { throw Trouble.none }
            self.proven = Date()
        }
        proving = t; defer { proving = nil }
        try await t.value
    }

    private func raw(_ path: String, _ method: String, _ body: Data?, _ type: String?, _ limit: TimeInterval, cookie: Bool, tag: String? = nil) async throws -> (Data, HTTPURLResponse) {
        guard let home = Home.url, let url = URL(string: path, relativeTo: home) else { throw Trouble.noAddress }
        var r = URLRequest(url: url, timeoutInterval: limit)
        r.httpMethod = method
        if method == "POST" { r.httpBody = body ?? Data("{}".utf8); r.setValue("1", forHTTPHeaderField: "X-MH"); r.setValue(type?.isEmpty == false ? type : "application/json", forHTTPHeaderField: "Content-Type") }
        if cookie, let token { r.setValue("mh=\(token)", forHTTPHeaderField: "Cookie") }
        if let tag { r.setValue(tag, forHTTPHeaderField: "If-None-Match") }
        r.setValue("My Health app", forHTTPHeaderField: "User-Agent")
        do {
            let (d, a) = try await net.data(for: r)
            guard let a = a as? HTTPURLResponse else { throw Trouble.none }
            return (d, a)
        } catch is URLError { throw Trouble.none }
    }

    func ask(_ path: String, _ method: String = "GET", _ body: Data? = nil, _ type: String? = nil, limit: TimeInterval = 30, tag: String? = nil) async throws -> (Data, HTTPURLResponse) {
        do {
            try await prove()
            let (d, a) = try await raw(path, method, body, type, limit, cookie: true, tag: tag)
            offline = nil
            if let c = a.value(forHTTPHeaderField: "Set-Cookie"), let m = c.firstMatch(of: #/mh=([\w-]*)/#) {
                token = m.1.isEmpty ? nil : String(m.1); proven = nil
                if token == nil { forget() }
            }
            if a.statusCode == 401, !path.hasPrefix("/api/login"), token != nil { token = nil }
            return (d, a)
        } catch {
            if case Trouble.noAddress = error {} else { offline = Shelf.date("all") ?? .distantPast }
            throw error
        }
    }

    private func forget() { Shelf.clear(); Pills.clear(); tag = nil; UserDefaults.standard.removeObject(forKey: "all.tag") }

    // MARK: what the pages ask for

    func web(_ path: String, _ method: String, _ body: Data?, _ type: String?) async throws -> Answer {
        if method == "GET" {
            if path == "/api/me", token != nil, Shelf.date("all") != nil { return .json(["setup": false, "in": true, "wait": 0]) }       // the page opens with what is here, the Pi is asked right after
            if path == "/api/all?mode=real" { return try await all() }
            if path.hasPrefix("/api/day?") || path.hasPrefix("/api/med") || path == "/api/sync" || path.hasPrefix("/api/all") {
                do {
                    let a = try await plain(path)
                    if a.status == 200 { Shelf.put(path, a.data) }
                    return a
                } catch { if path != "/api/sync", let d = Shelf.get(path) { return Answer(data: d) }; throw error }
            }
            return try await plain(path)
        }
        let (d, a) = try await ask(path, method, body, type, limit: 90)
        if a.statusCode == 200 {
            if !path.hasPrefix("/api/med") { dirty = true }                              // medicines are no part of the numbers
            if path.hasPrefix("/api/med") || path.hasPrefix("/api/widgets") { Boards.renew() }
            if path == "/api/login" || path == "/api/setup" { Task { await entered() } }
        }
        return Answer(status: a.statusCode, type: a.mimeType ?? "application/json", data: d)
    }

    private func plain(_ path: String) async throws -> Answer {
        let (d, a) = try await ask(path)
        return Answer(status: a.statusCode, type: a.mimeType ?? "application/json", data: d)
    }

    /// All numbers. What is on the iPhone comes at once. If the Pi has something newer, the page is told.
    private func all() async throws -> Answer {
        if !dirty, let d = Shelf.get("all") { check(); return Answer(data: d) }
        do { return try await fetchAll() ?? Answer(data: Shelf.get("all") ?? Data("{}".utf8)) } catch {
            if let d = Shelf.get("all") { return Answer(data: d) }
            throw error
        }
    }

    /// nil: nothing new
    private func fetchAll() async throws -> Answer? {
        let (d, a) = try await ask("/api/all?mode=real", tag: Shelf.date("all") == nil ? nil : tag)
        if a.statusCode == 304 { dirty = false; Shelf.put("all", Shelf.get("all") ?? Data()); return nil }
        if a.statusCode == 200 { dirty = false; Shelf.put("all", d); tag = a.value(forHTTPHeaderField: "ETag"); UserDefaults.standard.set(tag, forKey: "all.tag") }
        return Answer(status: a.statusCode, data: d)
    }

    func check() {
        guard !checking else { return }
        checking = true
        Task {
            defer { checking = false }
            guard let a = try? await fetchAll() else { return }
            if a.status == 200 { shell?.event("mh-new") } else if a.status == 401 { shell?.reload() }
        }
    }

    /// Signed in: get everything, and read Apple Health for the first time.
    private func entered() async {
        shell?.push(); await newPages()
        await sync.run(ask: true)
    }

    func newPages() async {
        guard signedIn, let p = shell?.pages, let a = try? await ask("/api/app/pages?have=\(p.tag)", limit: 60), a.1.statusCode == 200 else { return }
        if p.take(a.0) { shell?.newPages() }
    }

    /// The app has come to the front.
    func front() async {
        guard signedIn else { return }
        check(); await Notes.look(); await Pills.renew(); await newPages()
        if sync.last.map({ Date().timeIntervalSince($0) > 300 }) ?? true || sync.left > 0 { await sync.run(ask: true) }
    }

    func refresh() async { guard signedIn else { return }; if sync.running { return check() }; await sync.run(ask: true) }

    // MARK: what the pages know and want

    var state: [String: Any] {
        var s: [String: Any] = ["running": sync.running, "done": sync.done, "total": sync.total, "n": sync.count, "big": sync.big, "bg": Background.word, "notes": Notes.on, "pills": Pills.count, "face": Shell.face]
        if let d = sync.doing { s["doing"] = d }
        if let e = sync.error { s["error"] = e }
        if let u = Signature.until { s["until"] = u.timeIntervalSince1970 }
        if let o = offline, o != .distantPast { s["offline"] = Int(o.timeIntervalSince1970) }
        return s
    }

    func message(_ what: String, _ m: [String: Any]) async -> Any {
        switch what {
        case "sync": Task { await sync.run(ask: true, again: m["again"] as? Bool ?? false) }; return true
        case "notes": let ok = await Notes.allow(); shell?.push(); return ok
        case "pills":                                                                       // something was changed on the page, or the reminders are wanted
            let ok = m["on"] as? Bool == true ? await Notes.allow() : Notes.on
            await Pills.renew(); shell?.push(); return ok
        default: return false
        }
    }
    func changed() { dirty = true; Boards.renew(); shell?.event("mh-new") }
}
