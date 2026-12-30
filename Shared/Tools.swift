import CryptoKit
import Foundation
import Security
import UIKit

/// What a page of the app gets back when it asks for something.
struct Answer {
    var status = 200
    var type = "application/json"
    var data = Data()

    static func json(_ value: Any, status: Int = 200) -> Answer {
        Answer(status: status, data: (try? JSONSerialization.data(withJSONObject: value)) ?? Data("{}".utf8))
    }
}

/// The part that is different in every app: where the answers come from.
@MainActor protocol Backend: AnyObject {
    /// A page asks for /api/…
    func web(_ path: String, _ method: String, _ body: Data?, _ type: String?) async throws -> Answer
    /// A page asks the app itself for something.
    func message(_ what: String, _ m: [String: Any]) async -> Any
    /// What the pages may know about the app.
    var state: [String: Any] { get }
    /// Pulled down at the top of a page.
    func refresh() async
}

enum Hash {
    static func hex<D: Sequence>(_ d: D) -> String where D.Element == UInt8 { d.map { String(format: "%02x", $0) }.joined() }
    static func sha(_ s: String) -> String { hex(SHA256.hash(data: Data(s.utf8))) }
    static func hmac(_ text: String, key: String) -> String { hex(HMAC<SHA256>.authenticationCode(for: Data(text.utf8), using: SymmetricKey(data: Data(key.utf8)))) }
}

/// Small secrets. They never leave this iPhone, not even in a backup.
enum Keychain {
    private static func query(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app", kSecAttrAccount as String: name]
    }
    static func get(_ name: String) -> String? {
        var q = query(name); q[kSecReturnData as String] = true
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func set(_ name: String, _ value: String?) {
        SecItemDelete(query(name) as CFDictionary)
        guard let value else { return }
        var q = query(name)
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Answers kept on the iPhone, locked together with it, so the app opens at once and also without a connection.
enum Shelf {
    static let dir: URL = {
        var u = URL.applicationSupportDirectory.appending(path: "shelf")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true; try? u.setResourceValues(v)
        return u
    }()
    private static func file(_ name: String) -> URL { dir.appending(path: Hash.sha(name)) }
    static func put(_ name: String, _ data: Data) { try? data.write(to: file(name), options: [.atomic, .completeFileProtection]) }
    static func get(_ name: String) -> Data? { try? Data(contentsOf: file(name)) }
    static func date(_ name: String) -> Date? { (try? FileManager.default.attributesOfItem(atPath: file(name).path))?[.modificationDate] as? Date }
    static func clear() { for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: f) } }
}

enum Signature {
    /// Free apps run for 7 days. The date stands in the profile inside the app.
    static let until: Date? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let data = try? Data(contentsOf: url),
              let from = data.range(of: Data("<plist".utf8)), let to = data.range(of: Data("</plist>".utf8)), from.lowerBound < to.upperBound,
              let plist = try? PropertyListSerialization.propertyList(from: data[from.lowerBound..<to.upperBound], format: nil) as? [String: Any] else { return nil }
        return plist["ExpirationDate"] as? Date
    }()
}

/// The address of the Pi. It is put into the app file on the Pi itself, so it stands in no project.
enum Home {
    static var url: URL? {
        #if DEBUG
        if let s = UserDefaults.standard.string(forKey: "home"), let u = URL(string: s) { return u }
        #endif
        if let s = UserDefaults.standard.string(forKey: "address"), let u = URL(string: s) { return u }
        return file["url"].flatMap(URL.init(string:))
    }
    /// The name that stands in the sign-in question.
    static var user: String { UserDefaults.standard.string(forKey: "user") ?? file["user"] ?? "" }
    /// The key that the app brings instead of a password. Only in the finished file, never in the project.
    static var key: String? {
        #if DEBUG
        if let s = UserDefaults.standard.string(forKey: "key") { return s }
        #endif
        return file["key"].flatMap { $0.isEmpty ? nil : $0 }
    }
    private static let file: [String: String] = {
        guard let f = Bundle.main.url(forResource: "home", withExtension: "json"), let d = try? Data(contentsOf: f) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: d) as? [String: String]) ?? [:]
    }()
}

extension String {
    /// Written so that JavaScript and JSON read exactly this text.
    var quoted: String {
        guard let d = try? JSONSerialization.data(withJSONObject: self, options: .fragmentsAllowed), let s = String(data: d, encoding: .utf8) else { return "\"\"" }
        return s
    }
}
