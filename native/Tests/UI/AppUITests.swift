import XCTest

/// Launches the real app in the simulator (clean state: -vj-uitest) and drives it like a user: every panel, the drum
/// machine's three pages and its pads, rotation, background / foreground, and a sustained burst of rapid interaction.
/// Each test fails if the app stops running. Screenshots are attached to the result for every device the run covers.
final class AppUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .landscapeLeft
        app = XCUIApplication()
        app.launchArguments = ["-vj-uitest"]
        app.launch()
        XCTAssertTrue(app.buttons["Drums"].waitForExistence(timeout: 30), "the main screen didn't appear")
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    private func alive(_ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(app.state, .runningForeground, "the app stopped while \(what)", file: file, line: line)
    }
    private func tapIfThere(_ e: XCUIElement) { if e.waitForExistence(timeout: 3) && e.isHittable { e.tap() } }

    func testLaunchShowsTheMainScreen() {
        // a cold launch timed from launch() to the interface answering (printed for the run summary)
        app.terminate()
        let t0 = Date(); app.launch()
        XCTAssertTrue(app.buttons["Drums"].waitForExistence(timeout: 30))
        let secs = Date().timeIntervalSince(t0)
        // two numbers: the wall time through the test harness (includes XCUITest's install/attach and accessibility
        // snapshot overhead, which on a busy CI simulator host dominates) and the app's own process-start → first
        // appearance time, which is what a user feels and what is held to a budget
        let marker = app.descendants(matching: .any)["vj-launch-seconds"]
        XCTAssertTrue(marker.waitForExistence(timeout: 5), "the app didn't report its launch time")
        let inApp = Double(marker.label) ?? .infinity
        print(String(format: "VJ-LAUNCH-SECONDS harness %.2f app %.3f", secs, inApp), "phases:", (marker.value as? String) ?? "")
        // The budget is for the app's own work: from its first line of code (the store) to the first screen. The time
        // before that (loading the binaries) is reported but not judged here: in a Debug build on a shared CI
        // simulator it is several seconds that a Release build on an iPad doesn't have (checked on device instead).
        let phases = (marker.value as? String) ?? ""
        let storeBegin = phases.split(separator: ",").compactMap { p -> Double? in
            let f = p.split(separator: " "); return f.first == "store-begin" ? Double(f.last ?? "") : nil }.first
            ?? phases.split(separator: ",").first.flatMap { Double($0.split(separator: " ").last ?? "") } ?? 0
        let own = inApp - storeBegin
        print(String(format: "VJ-LAUNCH-OWN %.3f s (binary loading %.3f s)", own, storeBegin))
        XCTAssertLessThan(own, 3, "the app's own launch work took \(own) s")
        XCTAssertLessThan(secs, 30, "launch through the harness took \(secs) s")
        shot("main-landscape")
        for b in ["Drums", "Synth"] { XCTAssertTrue(app.buttons[b].exists, "\(b) button missing") }
        XCUIDevice.shared.orientation = .portrait
        sleep(2); alive("rotating to portrait"); shot("main-portrait")
        XCTAssertTrue(app.buttons["Drums"].exists, "the rail is missing in portrait")
    }

    func testDrumMachinePagesAndPads() {
        app.buttons["Drums"].tap()
        XCTAssertTrue(app.buttons["SEQUENCER"].waitForExistence(timeout: 10), "the drum window didn't open")
        shot("drums-sequencer")
        for page in ["MPC", "FX", "SEQUENCER"] {
            tapIfThere(app.buttons[page]); sleep(1); alive("opening \(page)"); shot("drums-\(page.lowercased())")
        }
        tapIfThere(app.buttons["MPC"])
        for i in [1, 5, 9, 13, 16] {
            let pad = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Pad \(i),")).firstMatch
            if pad.waitForExistence(timeout: 3) { pad.tap() }
        }
        alive("playing pads")
        tapIfThere(app.buttons["Close the drum machine"])
        XCTAssertFalse(app.buttons["SEQUENCER"].waitForExistence(timeout: 2), "the drum window didn't close")
    }

    func testSynthOpensAndCloses() {
        app.buttons["Synth"].tap(); sleep(2); alive("opening the synth"); shot("synth")
        XCTAssertTrue(app.descendants(matching: .any)["Resize the synth window"].waitForExistence(timeout: 5), "the synth window has no resize handle")
        let handle = app.descendants(matching: .any)["Resize the synth window"]
        handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.7)))
        sleep(1); alive("resizing the synth window"); shot("synth-resized")
        tapIfThere(app.buttons["Close"]); sleep(1); alive("closing the synth")
    }

    func testRotationAndBackgroundForeground() {
        for o: UIDeviceOrientation in [.portrait, .landscapeRight, .portraitUpsideDown, .landscapeLeft] {
            XCUIDevice.shared.orientation = o; sleep(1); alive("rotating")
        }
        XCUIDevice.shared.press(.home); sleep(3)
        app.activate(); XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10)); alive("coming back from the background")
        XCTAssertTrue(app.buttons["Drums"].waitForExistence(timeout: 10))
    }

    /// Two minutes of rapid, mixed use: panels, pages, pads, rotation. The app must stay up and responsive.
    func testRapidInteractionStress() {
        let end = Date().addingTimeInterval(120)
        var round = 0
        while Date() < end {
            round += 1
            app.buttons["Drums"].tap()
            if app.buttons["MPC"].waitForExistence(timeout: 5) {
                app.buttons["MPC"].tap()
                let pad = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Pad \(round % 16 + 1),")).firstMatch
                if pad.exists { pad.tap() }
                tapIfThere(app.buttons[round % 2 == 0 ? "FX" : "SEQUENCER"])
                tapIfThere(app.buttons["Close the drum machine"])
            }
            if round % 5 == 0 { XCUIDevice.shared.orientation = round % 10 == 0 ? .landscapeLeft : .portrait }
            alive("in round \(round) of the stress test")
            if app.state != .runningForeground { break }
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        shot("after-stress")
    }

    func testLaunchTime() {
        app.terminate()
        let o = XCTMeasureOptions(); o.iterationCount = 3
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)], options: o) {
            let a = XCUIApplication(); a.launchArguments = ["-vj-uitest"]; a.launch()
        }
    }
}
