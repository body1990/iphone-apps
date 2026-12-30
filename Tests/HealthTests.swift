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
            guard all.waitForExistence(timeout: n == 0 ? 40 : 6) || turn.exists else { if n == 0 { shot("no-question"); print(app.debugDescription) }; return }
            (all.exists ? all : turn).tap(); shot("health-question-\(n)")
            let ok = app.descendants(matching: .any)["UIA.Health.AuthSheet.DoneButton"]
            (ok.exists ? ok : app.buttons["Allow"]).tap(); sleep(2)
        }
    }

    func test_1_everything() {
        app.launchArguments = ["-home", "http://100.66.0.1:8200", "-seed", "YES"]
        app.launch()
        let pin = app.webViews.secureTextFields.firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 40)); shot("1-pin")
        pin.tap(); pin.typeText("4711"); app.webViews.buttons["Open"].tap()
        allow()
        XCTAssertTrue(app.webViews.staticTexts["health score"].waitForExistence(timeout: 60)); sleep(3); shot("2-overview")
        for (i, t) in ["Heart", "Sleep", "Activity", "More"].enumerated() { app.tabBars.buttons[t].tap(); sleep(3); shot("\(i + 3)-\(t.lowercased())") }
        let link = app.webViews.links.containing(NSPredicate(format: "label CONTAINS 'iPhone sync'")).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5)); link.tap(); sleep(4); shot("7-sync")
        XCTAssertTrue(app.webViews.staticTexts["This app"].exists)
        let ready = app.webViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Sync now' AND enabled == YES")).firstMatch
        XCTAssertTrue(ready.waitForExistence(timeout: 90)); sleep(1); shot("7-sync-done")
        XCTAssertFalse(app.webViews.staticTexts["The last sync did not finish."].exists)
        app.tabBars.buttons["More"].tap(); sleep(1)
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
}
