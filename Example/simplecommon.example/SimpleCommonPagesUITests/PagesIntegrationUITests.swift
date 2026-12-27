import XCTest

@MainActor final class PagesIntegrationUITests: XCTestCase {
    private let initial = ["calendar", "notes", "items", "stopwatch", "documents", "calculator"]
    private var app: XCUIApplication!
    private var voiceOverWasEnabled: Bool?

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            let service = XCUIDevice.shared.voiceOverService
            voiceOverWasEnabled = service.isEnabled
            if service.isEnabled { try service.disable() }
        }
        #endif
        app = XCUIApplication()
        app.launchArguments = ["--pages-integration", "--reset-pages-demo", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.staticTexts["page-grid-order"].waitForExistence(timeout: 10))
    }

    override func tearDownWithError() throws {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *), let enabled = voiceOverWasEnabled {
            let service = XCUIDevice.shared.voiceOverService
            if enabled != service.isEnabled {
                if enabled { try service.enable() } else { try service.disable() }
            }
            XCTAssertEqual(service.isEnabled, enabled)
        }
        #endif
    }

    private func card(_ id: String) -> XCUIElement {
        let button = app.buttons["launch-page-\(id)"]
        return button.exists ? button : cell(id)
    }

    private func cell(_ id: String) -> XCUIElement { app.cells["launch-page-\(id)"] }

    private func assertOrder(_ ids: [String], identifier: String = "page-grid-order", file: StaticString = #filePath, line: UInt = #line) {
        let status = app.staticTexts[identifier]
        let expected = ids.joined(separator: ",")
        // Let XCTest wait for the expected accessibility snapshot directly
        // after workspace changes.
        let matchingStatus = app.staticTexts.matching(identifier: identifier)
            .matching(NSPredicate(format: "value == %@", expected)).firstMatch
        XCTAssertTrue(matchingStatus.waitForExistence(timeout: 10),
                      "Expected \(expected), received \(String(describing: status.value))", file: file, line: line)
    }

    private func chooseStyle(_ title: String) {
        app.buttons["page-card-style"].tap()
        app.buttons[title].tap()
        XCTAssertTrue(card("calendar").waitForExistence(timeout: 5))
    }

    private func drag(_ source: String, before destination: String, editing: Bool = true) {
        let done = app.buttons["pages-edit-done"]
        if editing {
            cell(source).press(forDuration: 1)
            let edit = app.buttons["Edit Pages"]
            XCTAssertTrue(edit.waitForExistence(timeout: 5))
            edit.tap()
            XCTAssertTrue(done.waitForExistence(timeout: 5))
        }
        let sourceCard = cell(source)
        let destinationCard = cell(destination)
        XCTAssertTrue(sourceCard.isHittable)
        XCTAssertTrue(destinationCard.isHittable)
        // Edit Pages enables whole-card movement after a 0.2-second press.
        let start = sourceCard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = destinationCard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.3, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        if editing {
            done.tap()
            XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        }
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openTabNavigationDemo() throws {
        if #unavailable(iOS 18.0) { throw XCTSkip("Native tab scroll-to-top requires iOS 18") }
        app.terminate()
        app.launchArguments = ["--pages-tab-navigation", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["tab-page-0"].waitForExistence(timeout: 10))
    }

    func testSelectedPagesTabScrollsGridToTopWithoutResettingOnTabSwitch() throws {
        try openTabNavigationDemo()
        let first = app.buttons["tab-page-0"]
        let bar = app.navigationBars["Pages"]
        let initialGap = first.frame.minY - bar.frame.maxY
        app.collectionViews.firstMatch.swipeUp()
        app.collectionViews.firstMatch.swipeUp()
        XCTAssertFalse(first.isHittable, "The grid must be scrolled away from its first card.")

        app.tabBars.buttons["Other"].tap()
        app.tabBars.buttons["Pages"].tap()
        XCTAssertFalse(first.isHittable, "Switching tabs must retain the grid's scroll position.")

        app.tabBars.buttons["Pages"].tap()
        let atTop = NSPredicate { _, _ in
            // Native reselection may collapse the large title. The first card
            // must return to the content edge beneath the current bar.
            first.exists && first.isHittable && abs(first.frame.minY - bar.frame.maxY - initialGap) < 2
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: atTop, object: nil)], timeout: 5), .completed,
                       "Expected gap \(initialGap), first card \(first.frame), navigation bar \(bar.frame)")
        attach("Selected Pages tab returned grid to top")
    }

    func testSelectedPagesTabPopsItsNavigationStackToRoot() throws {
        try openTabNavigationDemo()
        app.buttons["tab-page-0"].tap()
        let detail = app.staticTexts["tab-page-detail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        app.tabBars.buttons["Other"].tap()
        app.tabBars.buttons["Pages"].tap()
        XCTAssertTrue(detail.exists, "Switching tabs must preserve the pushed destination.")
        app.tabBars.buttons["Pages"].tap()
        XCTAssertTrue(app.buttons["tab-page-0"].waitForExistence(timeout: 5))
        XCTAssertFalse(detail.exists)
    }

    func testRealCardDragPersistsAndCardsRemainSelectable() {
        drag("calculator", before: "calendar")
        let moved = ["calculator"] + initial.dropLast()
        assertOrder(moved)
        card("calculator").tap()
        XCTAssertTrue(app.alerts["Opened Calculator"].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()
        attach("Phone Pages after real card drag")
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-pages-demo" }
        app.launch()
        assertOrder(moved)
    }

    func testCustomAndWholeCardSelection() {
        for style in ["Custom controls", "Plain controls", "Whole card", "Buttons"] {
            chooseStyle(style)
            card("documents").tap()
            XCTAssertTrue(app.alerts["Opened Documents"].waitForExistence(timeout: 5))
            app.alerts.buttons["OK"].tap()
            assertOrder(initial)
        }
    }

    func testLiveCardContentUpdatesWithoutChangingOrder() {
        XCTAssertTrue(card("items").label.contains("3 active items"))
        app.buttons["page-update-content"].tap()
        let predicate = NSPredicate(format: "label CONTAINS %@", "4 active items")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: card("items"))], timeout: 5), .completed)
        assertOrder(initial)
    }

    func testScreenOwnedSettingsEditReordersOnlyTabs() {
        app.buttons["page-settings"].tap()
        let edit = app.buttons["page-settings-edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "page-settings-edit").count, 1)
        edit.tap()
        XCTAssertTrue(edit.wait(for: \.label, toEqual: "Done", timeout: 5))
        let source = app.cells.containing(.any, identifier: "settings-page-notes").firstMatch
        let destination = app.cells.containing(.any, identifier: "settings-page-calendar").firstMatch
        let start = source.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -22, dy: 0))
        let end = destination.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -22, dy: 0))
        start.press(forDuration: 0.5, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        attach("Screen-owned Settings editing")
        edit.tap()
        app.buttons["page-settings-close"].tap()
        assertOrder(initial)
        assertOrder(["notes", "calendar", "items", "pages", "settings"], identifier: "page-tab-order")
    }

    func testGridVisibilityDoesNotHideTab() {
        app.buttons["page-settings"].tap()
        let row = app.buttons["settings-page-calendar"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let toggle = app.switches["page-grid-visibility"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -25, dy: 0)).tap()
        app.navigationBars["Calendar"].buttons["Settings"].tap()
        app.buttons["page-settings-close"].tap()
        assertOrder(Array(initial.dropFirst()))
        assertOrder(["calendar", "notes", "items", "pages", "settings"], identifier: "page-tab-order")
        XCTAssertFalse(card("calendar").exists)
    }

    func testWorkspaceLayoutsRemainIndependentAndReorderCanBeDisabled() {
        drag("calculator", before: "calendar")
        let moved = ["calculator"] + initial.dropLast()
        assertOrder(moved)
        app.segmentedControls["page-workspace"].buttons["Work"].tap()
        assertOrder(Array(initial.reversed()))
        app.segmentedControls["page-workspace"].buttons["Personal"].tap()
        assertOrder(moved)
        let toggle = app.switches["page-reordering"]
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -25, dy: 0)).tap()
        drag("documents", before: "calculator", editing: false)
        assertOrder(moved)
    }

    func testStandardButtonVoiceOverActionsAfterRealDrag() throws {
        try checkVoiceOverActionAfterDrag(style: "Buttons")
    }

    func testCustomControlVoiceOverActionsAfterRealDrag() throws {
        try checkVoiceOverActionAfterDrag(style: "Custom controls")
    }

    func testPlainControlVoiceOverActionsAfterRealDrag() throws {
        try checkVoiceOverActionAfterDrag(style: "Plain controls")
    }

    func testWholeCardVoiceOverActionsAfterRealDrag() throws {
        try checkVoiceOverActionAfterDrag(style: "Whole card")
    }

    private func checkVoiceOverActionAfterDrag(style: String) throws {
        #if compiler(>=6.4)
        guard #available(iOS 27.0, *) else { throw XCTSkip("Programmatic VoiceOver requires iOS 27") }
        let service = XCUIDevice.shared.voiceOverService
        chooseStyle(style)
        drag("calculator", before: "calendar")
        assertOrder(["calculator"] + initial.dropLast())
        try service.enable()
        var speech = try service.currentSpeech().utterance
        for _ in 0..<30 where !speech.contains("Calculator") {
            speech = try service.moveForward().utterance
        }
        XCTAssertTrue(speech.contains("Calculator"), "VoiceOver did not reach the moved card: \(speech)")
        // Inspect the real VoiceOver action rotor after moving the last card first.
        // Handler invocation and atomic commits are covered by renderer tests.
        for _ in 0..<4 where !speech.contains("Move Later") {
            app.swipeUp()
            speech = try service.currentSpeech().utterance
        }
        XCTAssertTrue(speech.contains("Move Later"), "The moved first card must offer Move Later: \(speech)")
        app.swipeUp()
        let nextAction = try service.currentSpeech().utterance
        XCTAssertFalse(nextAction.contains("Move Earlier"), "A first card must not offer Move Earlier: \(nextAction)")
        XCTAssertFalse(nextAction.contains("Move Later"), "A control must not expose duplicate Move Later actions: \(nextAction)")
        let speechAttachment = XCTAttachment(string: "\(style): Calculator after last-to-first drag\nFirst action: \(speech)\nNext action: \(nextAction)")
        speechAttachment.name = "VoiceOver boundary actions"
        speechAttachment.lifetime = .keepAlways
        add(speechAttachment)
        try service.disable()
        assertOrder(["calculator"] + initial.dropLast())
        #else
        throw XCTSkip("Programmatic VoiceOver requires Xcode 27")
        #endif
    }

    func testDuoBookOpenClosedKeepsOrderAndNavigation() throws {
        #if compiler(>=6.4)
        guard let hinge = XCUIDevice.shared.hinge else { throw XCTSkip("Requires iPhone Duo") }
        let angle = hinge.angle
        defer { hinge.angle = angle }
        chooseStyle("Whole card")
        hinge.angle = .pi * 2 / 3
        XCTAssertTrue(card("calendar").waitForExistence(timeout: 10))
        assertOrder(initial)
        let left = card("calendar").frame
        let right = card("notes").frame
        XCTAssertLessThan(left.maxX, right.minX)
        XCTAssertEqual(left.minY, right.minY, accuracy: 2)
        attach("Duo Book Pages")
        hinge.angle = .pi
        XCTAssertTrue(card("calculator").waitForExistence(timeout: 10))
        drag("calculator", before: "calendar")
        let moved = ["calculator"] + initial.dropLast()
        assertOrder(moved)
        attach("Duo Open reordered Pages")
        hinge.angle = 0
        XCTAssertTrue(card("calculator").waitForExistence(timeout: 10))
        assertOrder(moved)
        attach("Duo Closed retained order")
        // The simulator can retain a pending animation-idle signal after changing
        // displays. Continuity is checked above; also verify a fresh closed launch.
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-pages-demo" }
        app.launch()
        assertOrder(moved)
        card("calculator").tap()
        XCTAssertTrue(app.alerts["Opened Calculator"].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()
        attach("Duo Closed navigation after relaunch")
        #else
        throw XCTSkip("Duo hinge automation requires Xcode 27")
        #endif
    }
}
