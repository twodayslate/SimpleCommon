import XCTest
import SwiftUI
@testable import SimpleCommon

@MainActor final class SimplePagePlacementTests: XCTestCase {
    private func defaults() -> SimplePageLayout<String> {
        SimplePageLayout(tabOrder: ["a", "b", "offline", "pages", "settings"],
                         visibleTabs: ["a", "pages"], gridPages: ["a", "b", "offline"],
                         navigationPages: ["pages", "settings"])
    }

    func testAllFourPlacementCombinationsPreserveOtherPlacementAndOrders() {
        for inGrid in [false, true] {
            for inTabs in [false, true] {
                var layout = defaults()
                let tabOrder = layout.tabOrder
                layout[tabVisibility: "a"] = inTabs
                let tabs = layout.visibleTabs
                layout[gridVisibility: "a"] = inGrid
                XCTAssertEqual(layout.isTabVisible("a"), inTabs)
                XCTAssertEqual(layout.isGridVisible("a"), inGrid)
                XCTAssertEqual(layout.tabOrder, tabOrder)
                XCTAssertEqual(layout.visibleTabs, tabs)

                let grid = layout.gridPages
                layout[tabVisibility: "a"] = !inTabs
                XCTAssertEqual(layout.gridPages, grid)
            }
        }
    }

    func testGridCanHideLastNavigationEntryWithoutChangingTabProtection() {
        var layout = defaults()
        layout[gridVisibility: "pages"] = true
        layout[gridVisibility: "pages"] = false
        XCTAssertFalse(layout.isGridVisible("pages"))
        XCTAssertTrue(layout.isTabVisible("pages"))
        layout[tabVisibility: "pages"] = false
        XCTAssertTrue(layout.isTabVisible("pages"))
        layout[tabVisibility: "settings"] = true
        layout[tabVisibility: "pages"] = false
        XCTAssertFalse(layout.isTabVisible("pages"))
        XCTAssertFalse(layout.isGridVisible("settings"))
    }

    func testProjectedBindingsUseLatestLayoutAndForwardTransactions() {
        var layout = defaults()
        var animatedWrites = 0
        let source = Binding(get: { layout }, set: { value, transaction in
            layout = value
            if transaction.animation != nil { animatedWrites += 1 }
        }).transaction(Transaction(animation: .linear(duration: 0.1)))
        let tab = source.tabVisibility(for: "b")
        let grid = source.gridVisibility(for: "a")
        // Edits made after creating the projections must survive their setters.
        layout.setTabVisible(true, for: "offline")
        layout.moveGridPage("offline", to: "a")
        tab.wrappedValue = true
        grid.wrappedValue = false
        XCTAssertTrue(layout.isTabVisible("offline"))
        XCTAssertTrue(layout.isTabVisible("b"))
        XCTAssertEqual(layout.gridPages, ["offline", "b"])
        XCTAssertEqual(animatedWrites, 2)
        source[tabVisibility: "pages"].wrappedValue = false
        XCTAssertTrue(layout.isTabVisible("pages"))
    }

    func testSelectionResolutionUsesAvailableTabsAndIgnoresGridPlacement() {
        var layout = defaults()
        XCTAssertEqual(layout.resolvedSelection("a"), "a")
        layout.setGridVisible(false, for: "a")
        XCTAssertEqual(layout.resolvedSelection("a"), "a")
        XCTAssertEqual(layout.resolvedSelection("b"), "pages") // Grid-only page.
        layout.setTabVisible(true, for: "offline")
        XCTAssertEqual(layout.resolvedSelection("offline", including: { $0 != "offline" }), "pages")
        XCTAssertEqual(layout.resolvedSelection(nil, including: { $0 == "a" }), "a")
        XCTAssertNil(layout.resolvedSelection("a", including: { _ in false }))
        layout.setTabs([])
        XCTAssertEqual(layout.resolvedSelection("a"), "pages")
        let empty = SimplePageLayout<String>(tabOrder: [], visibleTabs: [], gridPages: ["a"])
        XCTAssertNil(empty.resolvedSelection("a"))
    }

    func testExistingSnapshotKeysAndIndependentPlacementRoundTrip() throws {
        let json = Data(#"{"order":["a","b","offline","pages","settings"],"hidden":["b","offline","settings"],"launcherPages":["a","b","offline"]}"#.utf8)
        let oldSnapshot = try JSONDecoder().decode(SimplePageLayout<String>.Snapshot.self, from: json)
        var layout = SimplePageLayout(restoring: oldSnapshot, defaults: defaults())
        XCTAssertEqual(layout, defaults())
        layout.setGridVisible(false, for: "a")
        layout.setTabVisible(true, for: "b")
        let data = try JSONEncoder().encode(layout.snapshot)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["order", "hidden", "launcherPages"])
        let restored = SimplePageLayout(restoring: try JSONDecoder().decode(SimplePageLayout<String>.Snapshot.self, from: data),
                                        defaults: defaults())
        XCTAssertEqual(layout, restored)
        XCTAssertTrue(restored.isTabVisible("a"))
        XCTAssertFalse(restored.isGridVisible("a"))
    }

    #if canImport(UIKit) && !os(tvOS) && !os(watchOS)
    func testSettingsBindingRetainsGridEditsAndRejectsStaleTabEdits() {
        var layout = defaults()
        let binding = Binding(get: { layout }, set: { layout = $0 })
        let section = SimplePageSettingsSection(layout: binding) { Text($0) }
        let rows = layout.presentation()
        layout.setGridVisible(false, for: "a")
        XCTAssertTrue(section.commitMove(from: [0], to: 2, in: rows, editing: true))
        XCTAssertFalse(layout.isGridVisible("a"))
        let before = layout.presentation()
        layout.setTabVisible(true, for: "b")
        let latest = layout
        XCTAssertFalse(section.commitMove(from: [0], to: 2, in: before, editing: true))
        XCTAssertEqual(layout, latest)
    }

    func testStoreOwnedSettingsDispatchesFilteredMovesAndSupportsDisabling() {
        var layout = defaults()
        var edits = 0
        let section = SimplePageSettingsSection(layout: layout, including: { $0 != "offline" }) { Text($0) }
            .pageSettingsFilter { id, editing in editing || id != "b" }
            .pageSettingsEditButtonHidden()
            .onMove { offsets, destination, presentation in
                edits += 1
                return layout.moveTabs(from: offsets, to: destination, in: presentation)
            }
        let rows = layout.presentation(including: { $0 != "offline" })
        XCTAssertTrue(section.commitMove(from: [0], to: 2, in: rows, editing: true))
        XCTAssertEqual(edits, 1)
        XCTAssertEqual(layout.tabOrder, ["b", "a", "offline", "pages", "settings"])
        // The edit-mode filter and base availability filter must both be respected.
        XCTAssertFalse(section.commitMove(from: [0], to: 2, in: rows, editing: false))
        XCTAssertEqual(edits, 1)
        XCTAssertFalse(section.onMove(perform: nil).commitMove(from: [0], to: 2, in: rows, editing: true))
        XCTAssertEqual(edits, 1)
        // A callback still sees its captured presentation; the store validates against its latest state.
        XCTAssertFalse(section.commitMove(from: [0], to: 2, in: rows, editing: true))
        XCTAssertEqual(edits, 2)
    }
    #endif
}
