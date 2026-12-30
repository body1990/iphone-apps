import XCTest

@MainActor final class HouseTests: XCTestCase {
    lazy var app = XCUIApplication()
    func shot(_ name: String) {
        try? FileManager.default.createDirectory(atPath: "/tmp/shots", withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/shots/house-\(name).png"))
    }
    /// What the pretend home knows now.
    func home() -> [String: Any] {
        var out: [String: Any] = [:]; let done = expectation(description: "answer")
        URLSession.shared.dataTask(with: URL(string: "http://100.66.0.1:8202/api/home")!) { d, _, _ in out = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]; done.fulfill() }.resume()
        wait(for: [done], timeout: 10); return out
    }
    func lamp() -> [String: Any] { (home()["lights"] as? [[String: Any]])?.first ?? [:] }
    func ring() -> [String: Any] { lamp()["ring"] as? [String: Any] ?? [:] }
    func see(_ e: XCUIElement) -> XCUIElement { var n = 0; while !(e.exists && e.isHittable && e.frame.maxY < app.frame.maxY - 60) && n < 14 { app.swipeUp(velocity: 500); n += 1 }; return e }
    func top() { for _ in 0..<5 { app.swipeDown(velocity: 2500) }; sleep(1) }
    func start() { app.launchArguments = ["-home", "http://100.66.0.1:8202", "-boards", "1"]; app.launch(); XCTAssertTrue(app.staticTexts["Main lighting"].waitForExistence(timeout: 30)) }

    func test_1_light() {
        start(); sleep(5); shot("1-start")
        let main = app.switches["Main lighting"].firstMatch; main.switches.firstMatch.exists ? main.switches.firstMatch.tap() : main.tap(); sleep(2)
        XCTAssertEqual(lamp()["main"] as? Bool, false); XCTAssertEqual(ring()["on"] as? Bool, true)
        app.sliders["Brightness"].firstMatch.adjust(toNormalizedSliderPosition: 0.9); sleep(2)
        XCTAssertEqual(lamp()["main"] as? Bool, true); XCTAssertGreaterThan(lamp()["bright"] as? Int ?? 0, 70)
        see(app.buttons["Blue"]).tap(); sleep(2); XCTAssertEqual(ring()["hue"] as? Int, 240); shot("2-blue")
        see(app.sliders["Brightness of the colour"]).adjust(toNormalizedSliderPosition: 0.3); sleep(2); XCTAssertLessThan(ring()["bright"] as? Int ?? 100, 55)
        see(app.buttons["Movie"]).tap(); sleep(2); XCTAssertEqual(lamp()["main"] as? Bool, false); XCTAssertEqual(ring()["bright"] as? Int, 30); shot("3-moods")
        XCTAssertFalse(app.staticTexts["note"].exists)
    }
    func test_2_tv_and_pis() {
        start(); see(app.sliders["Volume"]).adjust(toNormalizedSliderPosition: 0.2); sleep(3)
        XCTAssertNotEqual((home()["tv"] as? [String: Any])?["volume"] as? Int, 11)
        shot("4-tv"); app.buttons["Off"].firstMatch.tap(); sleep(3); XCTAssertEqual((home()["tv"] as? [String: Any])?["on"] as? Bool, false)
        see(app.buttons["Off, 5 min"]).tap(); sleep(3); shot("5-pis"); XCTAssertEqual((home()["pis"] as? [[String: Any]])?.last?["hole"] as? Bool, false)
        app.buttons.matching(identifier: "Restart").allElementsBoundByIndex.last { $0.isHittable }?.tap(); sleep(2); shot("6-sure"); XCTAssertTrue(app.buttons["Restart pi-two"].waitForExistence(timeout: 5)); app.buttons["Restart pi-two"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["note"].waitForExistence(timeout: 5)); XCTAssertTrue(app.staticTexts["note"].label.contains("pi-two restarts"))
    }
    func test_3_dishwasher() {
        start(); see(app.buttons["Connect the dishwasher"]).tap()
        let id = app.textFields["Client ID"]; XCTAssertTrue(id.waitForExistence(timeout: 5)); shot("7-setup"); id.tap(); id.typeText("ABCDEF0123456789ABCDEF"); app.buttons["Connect"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Open Home Connect"].waitForExistence(timeout: 10)); shot("8-allow")
        XCTAssertTrue(app.buttons["Switch on"].waitForExistence(timeout: 25)); see(app.buttons["Switch on"]).tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10)); sleep(1); shot("9-ready"); see(app.buttons["Start"].firstMatch).tap(); XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10)); sleep(1); shot("10-running")
    }
    func test_4_no_connection_and_links() {
        start(); app.terminate(); app.launchArguments = ["-home", "http://100.66.0.1:8299"]; app.launch()
        XCTAssertTrue(app.staticTexts["No connection. Is Tailscale on?"].waitForExistence(timeout: 20)); XCTAssertTrue(app.staticTexts["Main lighting"].exists); shot("11-no-connection")
        app.terminate(); start(); app.open(URL(string: "myhome://pi")!); sleep(3); shot("12-link-pi")
        see(app.buttons["Widgets for the home screen"]).tap(); sleep(3); shot("13-widgets")
    }
    /// Real widgets on the home screen, and what their buttons do. The home screen looks different in every iOS, so this tells what it saw.
    func test_5_home_screen() {
        start(); _ = home(); let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func say(_ t: String) { print("RESULT home screen:", t) }
        func press(_ n: String) -> Bool { for q in [board.buttons, board.menuItems, board.staticTexts] { let e = q[n].firstMatch; if e.waitForExistence(timeout: 2), e.isHittable { e.tap(); sleep(1); return true } }; say("not found: \(n)"); return false }
        func key(_ t: String) -> XCUIElement? { board.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", t)).allElementsBoundByIndex.last { $0.isHittable } }
        func check(_ tag: String) {
            let was = lamp()["main"] as? Bool; if let e = key("Main light") { e.tap(); sleep(5); say("\(tag): main light \(String(describing: was)) -> \(String(describing: lamp()["main"] as? Bool))"); shot("\(tag)-h3-main") } else { say("\(tag): no main light button") }
            if let e = key("Red") { e.tap(); sleep(5); say("\(tag): red: hue \(String(describing: ring()["hue"] as? Int))"); shot("\(tag)-h4-red") } else { say("\(tag): no red button") }
            let tv = (home()["tv"] as? [String: Any])?["on"] as? Bool; if let e = key("TV, ") { e.tap(); sleep(5); say("\(tag): TV \(String(describing: tv)) -> \(String(describing: (home()["tv"] as? [String: Any])?["on"] as? Bool))"); shot("\(tag)-h5-tv") } else { say("\(tag): no TV button") }
        }
        for (i, kind) in ["Light", "My Home", "Dryer water", "Four squares, full page"].enumerated() {
            XCUIDevice.shared.press(.home); sleep(1); XCUIDevice.shared.press(.home); sleep(2); board.swipeLeft(); sleep(1)
            board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2.2); sleep(1)
            guard press("Edit"), press("Add Widget") else { shot("h-missing"); return }
            let box = board.searchFields.firstMatch; guard box.waitForExistence(timeout: 6) else { say("no search field"); return }
            box.tap(); box.typeText("My Home"); sleep(2)
            guard let hit = board.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'My Home' AND elementType != 1")).allElementsBoundByIndex.last(where: { $0.isHittable && $0.frame.minY > 150 }) else { say("not in the gallery"); shot("h-gallery"); return }
            hit.tap(); sleep(3); var n = 0
            // the medium one of its kind
            while !(board.staticTexts[kind].firstMatch.isHittable) && n < 24 { board.swipeLeft(); usleep(600_000); n += 1 }
            if kind == "Light" { board.swipeLeft(); sleep(1) }
            shot("h1-gallery-\(i)")
            guard let add = board.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).allElementsBoundByIndex.first(where: { $0.isHittable }) else { say("no Add button"); return }
            add.tap(); sleep(2); XCUIDevice.shared.press(.home); sleep(6); shot("h2-added-\(i)"); say("added \(kind)")
            if kind == "My Home" { check("medium") }
            if kind.hasSuffix("page") {
                // how long until the widget itself shows what a tap did
                func shows(_ t: String, _ limit: Double = 14) -> String { let a = Date(); while Date().timeIntervalSince(a) < limit { if key(t) != nil { return String(format: "after %.1f s", Date().timeIntervalSince(a)) }; usleep(200_000) }; return "not within \(Int(limit)) s" }
                for _ in 0..<3 { let on = lamp()["main"] as? Bool == true; if let e = key("Main light, ") { e.tap(); say("widget shows the main light \(on ? "off" : "on") \(shows("Main light, " + (on ? "off" : "on")))"); sleep(4) } }
                check("page")
                func dryer() -> [String: Any] { home()["dryer"] as? [String: Any] ?? [:] }
                if let e = key("Open YouTube") { e.tap(); sleep(5); say("YouTube \(String(describing: (home()["tv"] as? [String: Any])?["opened"]))") } else { say("no YouTube button") }
                if let e = key("Warm to cold, 100%") { e.tap(); sleep(5); say("cold: temp \(String(describing: lamp()["temp"]))") } else { say("no warm to cold") }
                if let e = key("Stop the dryer") { e.tap(); say("Sure? shows \(shows("Really stop the dryer"))"); say("one tap on stop: \(String(describing: dryer()["run"])), waits: \(String(describing: home()["armed"]))"); shot("h8-sure"); if let s = key("Really stop the dryer") { s.tap(); sleep(5); say("second tap: \(String(describing: dryer()["run"]))") } else { say("no second tap") } } else { say("no stop button") }
                shot("h9-page")
            }
        }
    }
}
