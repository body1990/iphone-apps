import XCTest

/// Uses the app like a person: PIN, Apple's question, every page. The pictures land in /tmp/shots.
@MainActor final class HealthTests: XCTestCase {
    lazy var app = XCUIApplication()

    func shot(_ name: String) {
        try? FileManager.default.createDirectory(atPath: "/tmp/shots", withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/shots/\(name).png"))
    }

    /// Apple's page "Health Access"
    func allow() {
        for n in 0..<3 {
            let all = app.descendants(matching: .any)["UIA.Health.AuthSheet.AllCategoryButton"], turn = app.staticTexts["Turn On All"]
            if n == 0 {                                                                    // a fresh pretend iPhone sometimes forgets to ask: start again
                var i = 0; while !all.waitForExistence(timeout: 60) && !turn.exists && i < 2 { app.terminate(); app.launch(); i += 1 }
                if i > 0 { print("RESULT health question: came after \(i) new starts") }
            }
            guard all.waitForExistence(timeout: 6) || turn.exists else { if n == 0 { shot("no-question"); print(app.debugDescription) }; return }
            (all.exists ? all : turn).tap(); shot("health-question-\(n)")
            // since iOS 27 the buttons stand below the long list
            let ok = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN {'UIA.Health.AuthSheet.DoneButton', 'UIA.Health.Allow.Button'} OR (elementType == 9 AND label == 'Allow')")).firstMatch
            var i = 0; while !(ok.exists && ok.isHittable) && i < 14 { app.swipeUp(velocity: .fast); i += 1 }
            if !ok.exists { print("RESULT health question:", app.buttons.allElementsBoundByIndex.map { "\($0.label)|\($0.identifier)" }.joined(separator: "; ")); shot("health-question-end-\(n)") }
            ok.tap(); sleep(2)
            // iOS 27 asks a second time: only 30 days, or everything?
            let whole = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'All Recorded Data'")).firstMatch
            if whole.waitForExistence(timeout: 5) { whole.tap(); sleep(1); shot("health-question-how-much-\(n)"); app.buttons.matching(NSPredicate(format: "label == 'Allow'")).firstMatch.tap(); sleep(3) }
        }
    }

    func go(_ name: String) { let l = app.webViews.links["Go to \(name)"].firstMatch; XCTAssertTrue(l.waitForExistence(timeout: 10), name); l.tap() }

    func test_1_everything() {
        app.launchArguments = ["-home", "http://100.66.0.1:8200", "-seed", "YES"]
        app.launch()
        let pin = app.webViews.secureTextFields.firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 40)); sleep(2); shot("1-pin")
        // a slow machine knows the field before the page is drawn: then the first tap does nothing
        for _ in 0..<5 { pin.tap(); if app.keyboards.firstMatch.waitForExistence(timeout: 4) { break } }
        pin.typeText("4711"); app.webViews.buttons["Open"].tap()
        allow()
        XCTAssertTrue(app.webViews.staticTexts["health score"].waitForExistence(timeout: 60)); sleep(3); shot("2-overview")
        for (i, t) in ["Heart", "Sleep", "Activity", "More"].enumerated() { go(t); sleep(3); shot("\(i + 3)-\(t.lowercased())") }
        let link = app.webViews.links.containing(NSPredicate(format: "label CONTAINS 'iPhone sync'")).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5)); link.tap(); sleep(4); shot("7-sync")
        XCTAssertTrue(app.webViews.staticTexts["This app"].exists)
        let ready = app.webViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Sync now' AND enabled == YES")).firstMatch
        XCTAssertTrue(ready.waitForExistence(timeout: 90)); sleep(1); shot("7-sync-done")
        XCTAssertFalse(app.webViews.staticTexts["The last sync did not finish."].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)                          // the pages have a bar of their own
        go("More"); sleep(1)
        app.webViews.links.containing(NSPredicate(format: "label CONTAINS 'Doctor report'")).firstMatch.tap(); sleep(2); shot("8-report")
        app.webViews.buttons["Print or save as PDF"].tap(); sleep(5); shot("9-print")
    }

    /// The second start, without a Pi: the numbers of the last time are there.
    func test_2_offline() {
        app.launchArguments = ["-home", "http://100.66.0.1:8299"]
        app.launch()
        let begin = Date()
        XCTAssertTrue(app.webViews.staticTexts["health score"].waitForExistence(timeout: 20)); print("SECONDS TO THE FIRST PAGE", Date().timeIntervalSince(begin))
        XCTAssertTrue(app.webViews.staticTexts.containing(NSPredicate(format: "label CONTAINS 'No connection to the Pi'")).firstMatch.waitForExistence(timeout: 15)); shot("10-offline")
    }

    /// Reminders for medicines: allowed, set, ringing, and the button "Taken" in the message reaches the Pi.
    func test_3_reminders() {
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launchArguments = ["-home", "http://100.66.0.1:8200"]
        app.launch()
        XCTAssertTrue(app.webViews.staticTexts["health score"].waitForExistence(timeout: 30)); go("Medicines"); sleep(1)
        let turn = app.webViews.buttons["Turn on reminders"]
        if turn.waitForExistence(timeout: 5) { turn.tap(); let ok = home.buttons["Allow"]; if ok.waitForExistence(timeout: 15) { shot("11-allow"); ok.tap() } }
        XCTAssertTrue(app.webViews.staticTexts["Reminders set: 2"].waitForExistence(timeout: 30)); shot("12-reminders")
        XCUIDevice.shared.press(.home)
        let m = home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Testamol'")).firstMatch
        XCTAssertTrue(m.waitForExistence(timeout: 200)); shot("13-message")
        m.press(forDuration: 1.5); sleep(2); shot("14-buttons")
        let taken = home.buttons["Taken"].firstMatch
        XCTAssertTrue(taken.waitForExistence(timeout: 10)); taken.tap(); sleep(8); shot("15-taken")
    }

    /// Every widget with an invented person, in dark and light.
    func test_4_widgets() {
        for light in ["NO", "YES"] {
            for (i, names) in ["everything", "lab", "hologram,clock", "factory,pills", "heart,oxygen,night,climb", "dna,battery"].enumerated() {
                app.terminate(); app.launchArguments = ["-home", "http://100.66.0.1:8200", "-board", names, "-light", light]; app.launch(); sleep(3)
                shot("2\(i)-widgets-\(light == "YES" ? "light" : "dark")")
            }
        }
    }

    private func ask(_ path: String) -> [String: Any] {
        var out: [String: Any] = [:]; let done = expectation(description: "answer")
        URLSession.shared.dataTask(with: URL(string: "http://100.66.0.1:8200" + path)!) { d, _, _ in out = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]; done.fulfill() }.resume()
        wait(for: [done], timeout: 10); return out
    }

    /// A real widget on the home screen: it asks for permission, gets its numbers, and ticks a medicine. Every iOS looks different there, so this tells what it saw.
    func test_5_home_screen() {
        XCUIDevice.shared.appearance = .dark
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func say(_ t: String) { print("RESULT home screen:", t) }
        func key(_ t: String) -> XCUIElement? { board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", t)).allElementsBoundByIndex.last { $0.isHittable } }
        func press(_ n: String) -> Bool { for q in [board.buttons, board.menuItems, board.staticTexts] { let e = q[n].firstMatch; if e.waitForExistence(timeout: 3), e.isHittable { e.tap(); sleep(1); return true } }; say("not found: \(n)"); return false }
        func tick(_ name: String, _ picture: String) {
            guard let e = key(name) else { say("no \(name) to tick"); return }
            let was = ask("/test/ticked")["n"] as? Int ?? 0, a = Date(); e.tap(); usleep(700_000); shot(picture + "-at-once")
            var n = 0; while (ask("/test/ticked")["n"] as? Int ?? 0) == was && n < 20 { usleep(500_000); n += 1 }
            say("ticked \(name): \(was) -> \(ask("/test/ticked")["n"] ?? 0) after \(Date().timeIntervalSince(a)) s"); sleep(6); shot(picture + "-later")
            app.activate(); sleep(2); XCUIDevice.shared.press(.home); sleep(4); shot(picture + "-back")
        }
        app.launchArguments = ["-home", "http://100.66.0.1:8200"]; app.launch(); sleep(4)
        for (i, kind) in ["Everything", "Pill box"].enumerated() {
            XCUIDevice.shared.press(.home); sleep(1); XCUIDevice.shared.press(.home); sleep(2); board.swipeLeft(); sleep(1)
            board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2.2); sleep(1)
            guard press("Edit"), press("Add Widget") else { shot("30-missing"); return }
            let box = board.searchFields.firstMatch; guard box.waitForExistence(timeout: 6) else { say("no search field"); shot("30-no-search"); return }
            box.tap(); box.typeText("My Health"); sleep(3)
            guard let hit = board.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'My Health' AND elementType != 1")).allElementsBoundByIndex.last(where: { $0.isHittable && $0.frame.minY > 150 }) else { say("not in the gallery"); shot("30-gallery"); return }
            hit.tap(); sleep(4); var n = 0
            while !(board.staticTexts[kind].firstMatch.isHittable) && n < 16 { board.swipeLeft(); usleep(700_000); n += 1 }
            shot("31-gallery-\(i)")
            guard let add = board.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).allElementsBoundByIndex.first(where: { $0.isHittable }) else { say("no Add button"); return }
            add.tap(); sleep(2); XCUIDevice.shared.press(.home); sleep(7); shot("32-added-\(i)"); say("added \(kind)")
            if i == 0 {
                say("asks for permission: \(key("4821") != nil)")
                _ = ask("/test/allow"); app.activate(); sleep(3); XCUIDevice.shared.press(.home); sleep(9); shot("33-allowed"); say("has its numbers: \(key("Lights out") != nil)")
                tick("Testamol", "34-ticked")
            } else {
                tick("Testavit", "36-ticked")
                // the count beside it only changes with a new picture
                let a = Date(); while key("2 of 3 taken") == nil && Date().timeIntervalSince(a) < 60 { sleep(1) }
                say("new count \(key("2 of 3 taken") == nil ? "NOT " : "")there after \(Int(Date().timeIntervalSince(a))) s"); shot("37-count")
            }
        }
        if let e = key("Lights out") ?? key("Medicines") { e.tap(); say("a tap opens the app: \(app.wait(for: .runningForeground, timeout: 15))"); sleep(3); shot("35-opened") }
    }
}
