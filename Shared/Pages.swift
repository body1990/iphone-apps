import Foundation
import WebKit

/// The pages of the website, kept inside the app. They open without a connection, and a newer set from the Pi replaces all of them at once.
@MainActor final class Pages {
    private let root = URL.applicationSupportDirectory.appending(path: "pages")
    private let inside = Bundle.main.bundleURL.appending(path: "www")
    private(set) var dir: URL
    private(set) var tag: String

    init() {
        dir = inside; tag = (try? String(contentsOf: inside.appending(path: "tag"), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let box = UserDefaults.standard
        if let t = box.string(forKey: "pages"), let at = box.object(forKey: "pages.at") as? Date {
            let mine = root.appending(path: t), built = (try? FileManager.default.attributesOfItem(atPath: inside.path))?[.creationDate] as? Date
            // a freshly installed app brings newer pages than the ones that were fetched before
            if built.map({ $0 < at }) ?? true, FileManager.default.fileExists(atPath: mine.appending(path: "index.html").path) { dir = mine; tag = t }
        }
    }

    /// -> true when there are new pages. They show after the next reload.
    func take(_ data: Data) -> Bool {
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let t = j["tag"] as? String, let files = j["files"] as? [String: String] else { return false }
        return take(t, files.compactMapValues { Data(base64Encoded: $0) })
    }

    func take(_ t: String, _ files: [String: Data]) -> Bool {
        guard t != tag, !t.isEmpty, !t.hasPrefix("."), t.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "." }), files["index.html"] != nil else { return false }
        let new = root.appending(path: t), fm = FileManager.default
        try? fm.removeItem(at: new)
        do {
            try fm.createDirectory(at: new, withIntermediateDirectories: true)
            for (name, d) in files {
                guard !name.contains("/"), !name.hasPrefix(".") else { throw CocoaError(.fileReadCorruptFile) }
                try d.write(to: new.appending(path: name))
            }
        } catch { try? fm.removeItem(at: new); return false }
        for old in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] where old.lastPathComponent != t && old != dir { try? fm.removeItem(at: old) }
        dir = new; tag = t
        UserDefaults.standard.set(t, forKey: "pages"); UserDefaults.standard.set(Date(), forKey: "pages.at")
        return true
    }

    func file(_ name: String) -> Answer? {
        guard !name.contains(".."), let d = (try? Data(contentsOf: dir.appending(path: name))) ?? (try? Data(contentsOf: inside.appending(path: name))) else { return nil }
        let kinds = ["html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8", "css": "text/css; charset=utf-8", "svg": "image/svg+xml", "png": "image/png", "woff2": "font/woff2",
                     "json": "application/json", "webmanifest": "application/manifest+json", "txt": "text/plain; charset=utf-8", "wasm": "application/wasm"]
        return Answer(type: kinds[(name as NSString).pathExtension.lowercased()] ?? "application/octet-stream", data: d)
    }
}

/// Answers mh://app/… : files from the iPhone, /api/… through the backend.
@MainActor final class PageServer: NSObject, WKURLSchemeHandler {
    let pages: Pages, policy: String
    weak var backend: Backend?
    private var waiting = Set<ObjectIdentifier>()

    init(pages: Pages, policy: String) { self.pages = pages; self.policy = policy }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return task.didFailWithError(URLError(.badURL)) }
        let path = url.path(percentEncoded: false)
        if !path.hasPrefix("/api/") {
            let name = path == "/" || path.isEmpty ? "index.html" : String(path.dropFirst())
            return give(task, url, pages.file(name) ?? Answer(status: 404, type: "text/plain", data: Data("Not found".utf8)))
        }
        let id = ObjectIdentifier(task); waiting.insert(id)
        Task { [weak self] in
            let q = url.query(percentEncoded: true).map { "?" + $0 } ?? ""
            let a = try? await self?.backend?.web(url.path(percentEncoded: true) + q, "GET", nil, nil)
            guard let self, self.waiting.remove(id) != nil else { return }        // the page has moved on
            if let a { self.give(task, url, a) } else { task.didFailWithError(URLError(.notConnectedToInternet)) }
        }
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) { waiting.remove(ObjectIdentifier(task)) }

    private func give(_ task: WKURLSchemeTask, _ url: URL, _ a: Answer) {
        let head = ["Content-Type": a.type, "Content-Length": "\(a.data.count)", "Cache-Control": "no-store", "Content-Security-Policy": policy, "X-Content-Type-Options": "nosniff"]
        guard let r = HTTPURLResponse(url: url, statusCode: a.status, httpVersion: "HTTP/1.1", headerFields: head) else { return task.didFailWithError(URLError(.cannotParseResponse)) }
        task.didReceive(r); task.didReceive(a.data); task.didFinish()
    }
}
