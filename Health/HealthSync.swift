import Foundation
import HealthKit
import UIKit

/// Asks the Pi what is missing, reads it out of Apple Health and brings it there. It reads the next part while the last one is on its way.
@MainActor final class HealthSync {
    private struct Job: Decodable { let k: String, from: Int, to: Int, past: Bool }
    private struct Plan: Decodable { let run: String, jobs: [Job] }
    private struct End: Decodable { let msg: String?, left: Int? }

    let store = HKHealthStore()
    private unowned let pi: HealthPi
    private(set) var running = false, done = 0, total = 0, count = 0, big = false, doing: String?, error: String?
    private var stop = false, shown = Date.distantPast, hold = UIBackgroundTaskIdentifier.invalid, fresh = false
    var last: Date? { UserDefaults.standard.object(forKey: "last") as? Date }
    var left: Int { UserDefaults.standard.integer(forKey: "left") }

    init(pi: HealthPi) { self.pi = pi }

    private func tell(_ now: Bool = false) {
        guard now || Date().timeIntervalSince(shown) > 0.25 else { return }
        shown = Date(); pi.shell?.push()
    }

    private func letGo() { if hold != .invalid { UIApplication.shared.endBackgroundTask(hold); hold = .invalid } }

    /// ask: somebody looks at the screen, so the iPhone may put its question. light: only what is new, for the few seconds in the background.
    func run(ask: Bool = false, light: Bool = false, again: Bool = false) async {
        guard !running, pi.signedIn, HKHealthStore.isHealthDataAvailable() else { return }
        running = true; stop = false; done = 0; total = 0; count = 0; error = nil; doing = nil; big = last == nil || again; tell(true)
        hold = UIApplication.shared.beginBackgroundTask { [weak self] in self?.stop = true; self?.letGo() }
        if big { UIApplication.shared.isIdleTimerDisabled = true }
        defer {
            running = false; doing = nil; UIApplication.shared.isIdleTimerDisabled = false; tell(true)
            letGo()
        }
        do {
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "seed") { try await Seed.fill(store) }
            #endif
            if try await store.statusForAuthorizationRequest(toShare: [], read: Reader.types) == .shouldRequest {
                guard ask else { return }
                try await store.requestAuthorization(toShare: [], read: Reader.types); fresh = true
            }
            try await work(light: light, again: again)
        } catch let e as HKError where e.code == .errorDatabaseInaccessible {
            if ask { error = "The iPhone was locked." }
        } catch let e as HealthPi.Trouble { error = e.localizedDescription } catch { self.error = error.localizedDescription }
    }

    private func work(light: Bool, again: Bool) async throws {
        let start: [String: Any] = ["off": TimeZone.current.secondsFromGMT() / 60, "ios": UIDevice.current.systemVersion, "model": UIDevice.current.model, "light": light, "again": again, "can": ["workout"]]
        let plan: Plan = try await post("start", JSONSerialization.data(withJSONObject: start))
        total = plan.jobs.count
        let reader = Reader(store: store)
        var parts: [String] = [], rows = 0, inPack = 0, sending: Task<Void, Error>?, why = "done", wasNew = true, closed = Set<String>()
        func send() async throws {
            guard !parts.isEmpty else { return }
            try await sending?.value
            let body = Data("{\"run\":\(plan.run.quoted),\"parts\":[\(parts.joined(separator: ","))]}".utf8), n = inPack
            parts = []; rows = 0; inPack = 0
            sending = Task { let _: End = try await self.post("data", body); self.done += n; self.tell() }
        }
        do {
            for j in plan.jobs {
                if stop { why = "cut"; break }
                if j.past && wasNew { wasNew = false; try await send(); try await sending?.value; pi.changed() }          // the newest days are home: show them while the history loads
                doing = Reader.name(j.k); tell()
                guard !closed.contains(j.k), let r = try await read(reader, j) else { closed.insert(j.k); done += 1; continue }
                parts.append("{\"k\":\(j.k.quoted),\"from\":\(j.from),\"to\":\(j.to),\"past\":\(j.past),\"rows\":\(r.text)}")
                rows += r.count; count += r.count; inPack += 1
                if rows > 12000 || parts.count >= 40 { try await send() }
            }
            try await send(); try await sending?.value
        } catch {
            sending?.cancel()
            let locked = (error as? HKError)?.code == .errorDatabaseInaccessible
            let _: End? = try? await post("end", JSONSerialization.data(withJSONObject: ["run": plan.run, "why": locked ? "locked" : "cut"]))
            throw error
        }
        let e: End = try await post("end", JSONSerialization.data(withJSONObject: ["run": plan.run, "why": why]))
        let first = last == nil
        UserDefaults.standard.set(Date(), forKey: "last"); UserDefaults.standard.set(e.left ?? 0, forKey: "left")
        if count > 0 { pi.changed() }
        if first, UIApplication.shared.applicationState == .active { _ = await Notes.allow() }
        if let m = e.msg, !m.isEmpty, UIApplication.shared.applicationState != .active { await Notes.show(m) }
        await Renewal.plan("My Health")
    }

    /// nil: Health does not hand out this kind (yet). The Pi asks for it again next time. Right after the question of Apple it takes a moment until Health knows the answer.
    private func read(_ reader: Reader, _ j: Job) async throws -> Reader.Rows? {
        for n in 0..<4 {
            do { return try await Task.detached(priority: .userInitiated) { try await reader.read(j.k, from: j.from, to: j.to) }.value } catch let e as HKError {
                if e.code == .errorNoData { return Reader.Rows() }
                guard e.code == .errorAuthorizationNotDetermined else { throw e }
                if n < 3 && fresh { try await Task.sleep(for: .milliseconds(700)) }
            }
        }
        fresh = false
        return nil
    }

    private func post<T: Decodable>(_ what: String, _ body: Data) async throws -> T {
        let (d, a) = try await pi.ask("/api/app/" + what, "POST", body, limit: 120)
        guard a.statusCode == 200 else { throw HealthPi.Trouble.refused(a.statusCode == 401 ? "Please enter your PIN again." : "The Pi did not take it.") }
        return try JSONDecoder().decode(T.self, from: d)
    }
}
