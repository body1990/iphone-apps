import XCTest

@MainActor final class TerminalTests: XCTestCase {
    lazy var app = XCUIApplication()

    func shot(_ name: String) {
        try? FileManager.default.createDirectory(atPath: "/tmp/shots", withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/shots/btc-\(name).png"))
    }
    func text(_ t: String) -> XCUIElement { app.webViews.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", t)).firstMatch }
    func sign(_ word: String) {
        let box = app.alerts.secureTextFields.firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 40))
        box.tap(); box.typeText(word); app.alerts.buttons["Open"].tap()
        // the iPhone's own question "Save Password?"
        for a in [XCUIApplication(bundleIdentifier: "com.apple.springboard"), app] where a.buttons["Not Now"].waitForExistence(timeout: 4) { a.buttons["Not Now"].tap(); return }
    }

    func test_1_everything() {
        app.launchArguments = ["-nostart", "1", "-home", "http://100.66.0.1:8201", "-user", "test"]
        app.launch()
        sign("wrong-pass"); shot("1-sign-in"); sleep(2); sign("test-pass-123")
        for t in ["Inline script", "Password", "Sending", "Portfolio lock", "Error answers", "Stopping", "Thirty at once", "Memory", "Bitget live", "Binance live"] {
            XCTAssertTrue(text(t).waitForExistence(timeout: 30), t); print("RESULT", text(t).label)
        }
        XCTAssertFalse(text("FAILS").exists); shot("2-results")
        for t in ["Markets", "Trade", "Portfolio"] { app.tabBars.buttons[t].tap(); sleep(1); XCTAssertTrue(app.tabBars.buttons[t].isSelected, t) }
        XCTAssertTrue(app.webViews.staticTexts["pf"].exists); shot("3-portfolio")
        app.tabBars.buttons["More"].tap(); sleep(1); XCTAssertTrue(text("more is open").exists); XCTAssertTrue(app.tabBars.buttons["Portfolio"].isSelected)
        app.webViews.buttons["Whole screen"].tap(); sleep(1); shot("4-whole-screen"); XCTAssertFalse(app.tabBars.buttons["Markets"].isHittable)
        app.webViews.buttons["Whole screen"].tap(); sleep(1); XCTAssertTrue(app.tabBars.buttons["Markets"].isHittable)
        app.webViews.links["A link to outside"].tap(); sleep(4); shot("5-link")
        app.terminate(); app.launch(); XCTAssertTrue(text("Binance live").waitForExistence(timeout: 40))
        app.webViews.buttons["Save the picture"].tap(); sleep(3); shot("6-picture")
    }

    /// The second start: no question any more, the new pages are there, and also without a connection.
    func test_2_again() {
        app.launchArguments = ["-nostart", "1", "-home", "http://100.66.0.1:8201", "-user", "test"]
        app.launch()
        let begin = Date()
        XCTAssertTrue(text("home, new pages").waitForExistence(timeout: 20)); print("SECONDS TO THE FIRST PAGE", Date().timeIntervalSince(begin))
        XCTAssertTrue(text("Portfolio lock works").waitForExistence(timeout: 20)); XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertTrue(text("Memory").waitForExistence(timeout: 20)); print("RESULT", text("Memory").label)
        app.terminate(); app.launchArguments = ["-nostart", "1", "-home", "http://100.66.0.1:8299"]; app.launch()
        XCTAssertTrue(text("home, new pages").waitForExistence(timeout: 20)); XCTAssertTrue(text("No connection to the Pi").waitForExistence(timeout: 60)); shot("7-no-connection")
    }

    /// The way of the finished app: a key of its own, no question for a password. A site without the update is said in plain words.
    func test_3_key() {
        app.launchArguments = ["-nostart", "1", "-home", "http://100.66.0.1:8201", "-key", "test-key"]
        app.launch()
        XCTAssertTrue(text("Portfolio lock works").waitForExistence(timeout: 30)); XCTAssertTrue(text("Binance live works").waitForExistence(timeout: 30))
        XCTAssertFalse(app.alerts.firstMatch.exists); XCTAssertFalse(text("FAILS").exists); shot("8-key")
        app.terminate(); app.launchArguments = ["-nostart", "1", "-home", "http://100.66.0.1:8201", "-key", "old-key"]; app.launch()
        XCTAssertTrue(app.alerts["The website needs its update"].waitForExistence(timeout: 30)); XCTAssertEqual(app.alerts.secureTextFields.count, 0); shot("9-needs-update")
        app.alerts.buttons["Try again"].tap(); sleep(2); XCTAssertTrue(app.alerts["The website needs its update"].waitForExistence(timeout: 10))
    }

    /// The page "Widgets": all seven with prices. The app itself draws every size and look into /tmp/shots (board-…).
    func test_4_widgets_page() {
        app.launchArguments = ["-nostart", "1", "-home", "http://100.66.0.1:8201", "-key", "test-key", "-boards", "1"]
        app.launch()
        for t in ["Bitget live", "Binance live"] { XCTAssertTrue(text(t).waitForExistence(timeout: 40)) }          // the list above the button has stopped growing
        sleep(1); app.webViews.buttons["Widgets"].tap()
        XCTAssertTrue(app.staticTexts["Tap Edit, then Add Widget"].waitForExistence(timeout: 15)); sleep(8); shot("w0-page")
        app.segmentedControls.buttons["White"].firstMatch.tap(); app.segmentedControls.buttons["Blue, orange"].firstMatch.tap(); app.segmentedControls.buttons["Best first"].firstMatch.tap(); sleep(3); shot("w1-white")
        XCTAssertFalse(app.staticTexts["The Pi did not keep this. Is there a connection?"].exists)
        app.segmentedControls.buttons["Navy"].firstMatch.tap(); app.segmentedControls.buttons["Green, red"].firstMatch.tap(); app.segmentedControls.buttons["My order"].firstMatch.tap(); sleep(2)
        app.buttons["Done"].tap(); XCTAssertTrue(app.tabBars.buttons["Markets"].waitForExistence(timeout: 5))
    }

    /// A tap on a coin: the app opens there, when it runs and when it does not. Nothing else comes through that door.
    func test_5_links() {
        app.launchArguments = ["-nostart", "1", "-home", "http://100.66.0.1:8201", "-key", "test-key"]
        app.launch(); XCTAssertTrue(text("Portfolio lock").waitForExistence(timeout: 30))
        app.open(URL(string: "btcterminal://mkt?k=binance%3Aspot%3ASOLUSDT")!)
        XCTAssertTrue(text("coin binance:spot:SOLUSDT").waitForExistence(timeout: 15)); XCTAssertTrue(app.tabBars.buttons["Markets"].isSelected); shot("l1-running")
        app.terminate(); app.open(URL(string: "btcterminal://mkt?k=yahoo%3A%3A%5EVIX")!)
        XCTAssertTrue(text("coin yahoo::^VIX").waitForExistence(timeout: 30)); shot("l2-cold")
        app.open(URL(string: "btcterminal://mkt?k=binance%3Aspot%3A%3Cb%3E")!); sleep(3); XCTAssertFalse(text("coin binance").exists)
    }

    /// A real widget on the home screen. The home screen belongs to iOS and looks different in every version, so this only tells what it saw.
    func test_6_home_screen() {
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func say(_ t: String) { print("RESULT home screen:", t) }
        func press(_ names: [String]) -> Bool {
            for n in names { for q in [home.buttons, home.menuItems, home.staticTexts, home.icons] { let e = q[n].firstMatch; if e.waitForExistence(timeout: 2), e.isHittable { e.tap(); sleep(1); return true } } }
            say("not found: \(names)"); shot("h-missing"); print(home.debugDescription.prefix(6000)); return false
        }
        for (i, kind) in ["Watchlist", "Heat Map", "Coins to Buy"].enumerated() {
            XCUIDevice.shared.press(.home); sleep(1); XCUIDevice.shared.press(.home); sleep(2)
            home.swipeLeft(); sleep(1); if i == 0 { shot("h0-home") }
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2.2); sleep(1)
            guard press(["Edit"]), press(["Add Widget"]) else { return }
            let box = home.searchFields.firstMatch
            guard box.waitForExistence(timeout: 6) else { say("no search field"); shot("h-gallery"); return }
            box.tap(); box.typeText("BTC"); sleep(2); if i == 0 { shot("h1-search") }
            let hit = home.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'BTC Terminal' AND elementType != 1")).allElementsBoundByIndex.last { $0.isHittable && $0.frame.minY > 150 }
            guard let hit else { say("BTC Terminal is not in the gallery"); print(home.debugDescription.prefix(6000)); return }
            hit.tap(); sleep(3)
            var n = 0; while !home.staticTexts[kind].firstMatch.isHittable && n < 20 { home.swipeLeft(); usleep(600_000); n += 1 }
            shot("h2-gallery-\(i)")
            guard let add = home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).allElementsBoundByIndex.first(where: { $0.isHittable }) else { say("no Add button"); return }
            add.tap(); sleep(2); XCUIDevice.shared.press(.home); sleep(6); shot("h3-added-\(i)"); say("added \(kind)")
        }
        // what a tap does: the arrow turns the page, a coin opens the app at this coin, also from the small one
        func coin(_ name: String) -> XCUIElement? { home.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name + ", ")).allElementsBoundByIndex.last { $0.isHittable } }
        if let e = coin("Ethereum") {
            e.tap(); let ok = app.wait(for: .runningForeground, timeout: 10); sleep(4); shot("h4-tap-small"); say("a tap on ETH in the small one opens the app: \(ok)"); XCUIDevice.shared.press(.home); sleep(2)
        } else { say("no ETH to tap") }
        if let e = coin("BMT") ?? home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'BMT'")).allElementsBoundByIndex.last(where: { $0.isHittable }) {
            e.tap(); let ok = app.wait(for: .runningForeground, timeout: 10); sleep(4); shot("h5-tap-medium"); say("a tap on BMT opens the app: \(ok)"); XCUIDevice.shared.press(.home); sleep(2)
        } else { say("no BMT to tap") }
        if let e = home.buttons.matching(NSPredicate(format: "label == 'Next page'")).allElementsBoundByIndex.last(where: { $0.isHittable }) { e.tap(); sleep(4); shot("h6-page"); say("page turned: SOL \(coin("Solana") != nil)") } else { say("no arrow") }
        // Edit Widget: the lists come from the site
        if let e = coin("Solana") ?? coin("Ethereum") {
            e.press(forDuration: 1.6); sleep(1); shot("h7-menu")
            if press(["Edit Widget"]) { sleep(3); shot("h8-edit"); if press(["List", "Choose"]) { sleep(3); shot("h9-lists") } }
        }
        print(home.debugDescription.prefix(9000))
    }

    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private func allow(_ words: [String], _ wait: Double = 6) { for w in words { let b = board.alerts.buttons[w].firstMatch; if b.waitForExistence(timeout: wait) { b.tap(); return } } }

    /// The start screen of 2.0: one sentence, the chart under the finger, what is new, the rooms. The pages lie behind it.
    func test_7_start() {
        app.launchArguments = ["-home", "http://100.66.0.1:8201", "-key", "test-key", "-seen.two", "()", "-shut.two", "0"]
        app.launch()
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: 20)); XCTAssertEqual(app.staticTexts["answer"].label, "Nothing to do today."); sleep(2); shot("s1-start")
        let c = app.descendants(matching: .any)["candles"].firstMatch; XCTAssertTrue(c.exists)
        c.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.4, thenDragTo: c.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 1); shot("s2-finger")
        app.swipeUp(); sleep(1); shot("s3-below"); XCTAssertTrue(app.descendants(matching: .any)["tonight"].firstMatch.isHittable, "the page scrolls from the chart"); app.swipeDown(); sleep(1)
        for i in 1...9 { XCTAssertTrue(app.buttons["new-\(i)"].exists, "new \(i)") }
        app.buttons["new-1"].tap(); sleep(2); XCTAssertFalse(app.staticTexts["answer"].isHittable); XCTAssertTrue(text("Portfolio lock").waitForExistence(timeout: 20)); shot("s4-pages")
        for t in ["Bitget live", "Binance live"] { XCTAssertTrue(text(t).waitForExistence(timeout: 40)) }; sleep(1)
        app.webViews.buttons["Start screen"].tap(); sleep(1); XCTAssertTrue(app.staticTexts["answer"].isHittable)
        app.buttons["room-Buy"].tap(); sleep(1); XCTAssertFalse(app.staticTexts["answer"].isHittable)
        app.open(URL(string: "btcterminal://start")!); sleep(3); allow(["Open"], 2); XCTAssertTrue(app.staticTexts["answer"].isHittable)
        app.terminate(); app.launchArguments = ["-home", "http://100.66.0.1:8299"]; app.launch(); XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: 20)); sleep(8); shot("s5-no-connection")
    }

    /// Alarms, the live trade and the voice. What the pretend iPhone can not do is only told, not counted as a mistake.
    func test_8_night() {
        app.launchArguments = ["-nostart", "1", "-home", "http://100.66.0.1:8201", "-key", "test-key"]
        app.launch()
        for t in ["Bitget live", "Binance live"] { XCTAssertTrue(text(t).waitForExistence(timeout: 40)) }; sleep(1)
        app.webViews.buttons["Speak"].tap(); XCTAssertTrue(text("Speak works").waitForExistence(timeout: 10))
        app.webViews.buttons["Night setup"].tap(); XCTAssertTrue(app.staticTexts["Hear it once"].waitForExistence(timeout: 10)); shot("n1-setup")
        let a = app.buttons["Allow alarms"]; if a.exists { a.tap(); sleep(3); shot("n0-ask"); print("RESULT alarm question:", board.alerts.buttons.allElementsBoundByIndex.map(\.label), app.alerts.buttons.allElementsBoundByIndex.map(\.label)); allow(["Allow", "Allow Alarms", "OK"]) }; sleep(2)
        let no = app.staticTexts["no-alarm"]; if no.exists { print("RESULT alarm:", no.label) }
        // the pretend iPhone with iOS 27 refuses without asking (a mistake of Apple); in the Settings it can be turned on
        if app.buttons["Open Settings"].exists {
            app.buttons["Open Settings"].tap(); sleep(6); shot("n0-settings"); let set = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
            let s = set.switches.matching(NSPredicate(format: "label CONTAINS[c] 'alarm'")).firstMatch; print("RESULT Settings has the switch:", s.waitForExistence(timeout: 8), set.switches.allElementsBoundByIndex.map(\.label))
            if s.exists { s.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap(); sleep(2); shot("n0-switched") }
            app.activate(); sleep(4)
            if !app.staticTexts["Hear it once"].exists { app.terminate(); app.launch(); for t in ["Bitget live", "Binance live"] { XCTAssertTrue(text(t).waitForExistence(timeout: 40)) }; sleep(1); app.webViews.buttons["Night setup"].tap(); sleep(3) }
        }
        let ok = app.staticTexts["Allowed."].waitForExistence(timeout: 8); app.swipeUp(); sleep(1); shot("n2-steps"); app.swipeDown(); sleep(1)
        print("RESULT alarms allowed:", ok); guard ok else { return }
        app.buttons["Ring in 5 seconds"].tap(); XCUIDevice.shared.press(.home); sleep(9); shot("n3-ring")
        let plan = board.buttons.matching(NSPredicate(format: "label CONTAINS 'plan'")).firstMatch; print("RESULT the alarm shows:", plan.exists)
        if plan.exists { plan.tap(); sleep(4); shot("n4-after"); print("RESULT See the plan opens the app:", app.state == .runningForeground) }
    }

    /// The live trade: Dynamic Island and Lock Screen.
    func test_8_trade() {
        app.launchArguments = ["-nostart", "1", "-home", "http://100.66.0.1:8201", "-key", "test-key"]
        app.launch(); for t in ["Bitget live", "Binance live"] { XCTAssertTrue(text(t).waitForExistence(timeout: 40)) }; sleep(1)
        app.webViews.buttons["Live trade"].tap(); XCTAssertTrue(text("Live trade works").waitForExistence(timeout: 15)); allow(["Allow"], 2)
        XCUIDevice.shared.press(.home); sleep(3); shot("l3-island")
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).press(forDuration: 1.2); sleep(2); shot("l4-island-open"); XCUIDevice.shared.press(.home); sleep(1)
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")); sleep(2); XCUIDevice.shared.press(.home); sleep(3); shot("l5-lock"); let yes = board.buttons["Allow"].firstMatch; if yes.exists { yes.tap(); sleep(3) }; shot("l6-lock"); XCUIDevice.shared.press(.home); board.swipeUp()
    }

    /// The Cockpit on the home screen, and its switch.
    func test_9_cockpit() {
        app.launchArguments = ["-nostart", "1", "-home", "http://100.66.0.1:8201", "-key", "test-key"]; app.launch(); sleep(4)
        func say(_ t: String) { print("RESULT cockpit:", t) }
        func press(_ n: String) -> Bool { for q in [board.buttons, board.menuItems, board.staticTexts] { let e = q[n].firstMatch; if e.waitForExistence(timeout: 2), e.isHittable { e.tap(); sleep(1); return true } }; say("not found: \(n)"); return false }
        XCUIDevice.shared.press(.home); sleep(1); XCUIDevice.shared.press(.home); sleep(2); board.swipeLeft(); sleep(1)
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2.2); sleep(1)
        guard press("Edit"), press("Add Widget") else { shot("c-missing"); return }
        let box = board.searchFields.firstMatch; guard box.waitForExistence(timeout: 6) else { return say("no search field") }
        box.tap(); box.typeText("BTC"); sleep(2)
        guard let hit = board.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'BTC Terminal' AND elementType != 1")).allElementsBoundByIndex.last(where: { $0.isHittable && $0.frame.minY > 150 }) else { return say("not in the gallery") }
        hit.tap(); sleep(3); var n = 0; while !board.staticTexts["Cockpit"].firstMatch.isHittable && n < 26 { board.swipeLeft(); usleep(600_000); n += 1 }
        shot("c1-gallery")
        guard let add = board.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).allElementsBoundByIndex.first(where: { $0.isHittable }) else { return say("no Add button") }
        add.tap(); sleep(2); XCUIDevice.shared.press(.home); sleep(6); shot("c2-added"); say("added")
        func at(_ x: Double, _ y: Double) { board.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap() }
        at(0.826, 0.591); sleep(6); shot("c3-off"); say("stays on the home screen: \(app.state != .runningForeground)")
        at(0.2, 0.693); say("Buy list opens the app: \(app.wait(for: .runningForeground, timeout: 10))"); sleep(3); shot("c4-buy")
    }
}
