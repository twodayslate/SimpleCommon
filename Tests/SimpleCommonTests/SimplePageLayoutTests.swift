import XCTest
@testable import SimpleCommon

final class SimplePageLayoutTests: XCTestCase {
    private func defaults(policy: SimplePageNavigationPolicy = .preferred) -> SimplePageLayout<String> {
        SimplePageLayout(order: ["host", "connectivity", "ping", "source", "device", "pages", "settings"],
                         visible: ["host", "connectivity", "ping", "device", "pages"],
                         launcherPages: ["host", "connectivity", "ping", "source", "device"],
                         navigationPages: ["pages", "settings"], navigationPolicy: policy)
    }

    func testIndependentOrdersVisibilityAndLegacyRoundTrip() throws {
        var layout = defaults()
        layout.moveLauncherPage("source", to: "host")
        let rows = layout.presentation()
        XCTAssertTrue(layout.moveTabs(from: [2], to: 0, in: rows))
        layout.setVisible(false, for: "device")
        let raw = try layout.legacyRawValue { $0 }
        let restored = SimplePageLayout(legacyRawValue: raw, defaults: defaults(),
                                        pageForID: { defaults().order.contains($0) ? $0 : nil },
                                        isLauncherPage: { defaults().launcherPages.contains($0) })
        XCTAssertEqual(restored, layout)
        XCTAssertEqual(restored.launcherPages.first, "source")
        XCTAssertEqual(restored.visiblePages.first, "ping")
        XCTAssertFalse(restored.isVisible("device"))
    }

    func testCapacityChangesDoNotMutateSavedOrderAndKeepNavigationDirect() {
        var layout = defaults()
        layout.setVisible(true, for: "source")
        let saved = layout
        XCTAssertTrue(layout.presentation(tabLimit: 5).tabs.prefix(4).contains("pages"))
        XCTAssertEqual(layout.presentation(tabLimit: 5).overflow, ["device", "source"])
        XCTAssertEqual(layout.presentation(tabLimit: 8).tabs, layout.visiblePages)
        XCTAssertEqual(layout, saved)
        for invalid in [0, 1, -1] { XCTAssertEqual(layout.presentation(tabLimit: invalid).tabs, saved.visiblePages) }
    }

    func testSidebarEditsCannotRemoveAllEntryPoints() {
        var layout = defaults()
        layout.setTabs(["ping", "source", "ping", "unknown"])
        XCTAssertEqual(layout.visiblePages, ["ping", "source", "pages"])
        layout.setTabs([])
        XCTAssertEqual(layout.visiblePages, ["pages"])
        XCTAssertFalse(layout.setVisible(false, for: "pages"))
        layout.setVisible(true, for: "settings")
        XCTAssertTrue(layout.setVisible(false, for: "pages"))
        XCTAssertFalse(layout.setVisible(false, for: "settings"))
    }

    func testDynamicPinsAndUnavailableSubsetEditsPreserveSlots() {
        var layout = defaults()
        layout.setVisible(true, for: "item:offline")
        layout.setVisible(true, for: "item:loaded")
        layout.setOnLauncher(true, for: "item:offline")
        layout.setOnLauncher(true, for: "item:loaded")
        let unavailableIndex = layout.order.firstIndex(of: "item:offline")
        let unavailableTileIndex = layout.launcherPages.firstIndex(of: "item:offline")
        let available = Set(layout.order.filter { $0 != "item:offline" })
        let initial = layout.launcherPages(availablePages: available)
        XCTAssertTrue(layout.setLauncherOrder(Array(initial.reversed()), from: initial, availablePages: available))
        XCTAssertEqual(layout.launcherPages.firstIndex(of: "item:offline"), unavailableTileIndex)
        let rows = layout.presentation(including: available.contains)
        XCTAssertTrue(layout.moveTabs(from: [0], to: rows.pages.count, in: rows))
        XCTAssertEqual(layout.order.firstIndex(of: "item:offline"), unavailableIndex)
        XCTAssertTrue(layout.isVisible("item:offline"))
        layout.setTabs(["pages"], availablePages: available)
        XCTAssertTrue(layout.isVisible("item:offline"))
    }

    func testStaleReordersAndInvalidOffsetsAreRejected() {
        var layout = defaults()
        let rows = layout.presentation()
        let initialTiles = layout.launcherPages
        layout.setVisible(true, for: "source")
        let latest = layout
        XCTAssertFalse(layout.moveTabs(from: [0], to: 3, in: rows))
        for offsets: IndexSet in [[], [100]] {
            XCTAssertFalse(layout.moveTabs(from: offsets, to: 0, in: layout.presentation()))
        }
        XCTAssertFalse(layout.moveTabs(from: [0], to: 100, in: layout.presentation()))
        XCTAssertFalse(layout.setLauncherOrder(["host", "host"], from: initialTiles))
        XCTAssertFalse(layout.setLauncherOrder(Array(initialTiles.reversed()), from: ["stale"]))
        XCTAssertEqual(layout, latest)
    }

    func testSnapshotPreservesRemovedTilesUnavailableIDsAndAddsNewDefaults() throws {
        var layout = defaults()
        layout.setVisible(true, for: "item:offline")
        layout.setOnLauncher(true, for: "item:offline")
        layout.setOnLauncher(false, for: "ping")
        let data = try JSONEncoder().encode(layout.snapshot)
        let snapshot = try JSONDecoder().decode(SimplePageLayout<String>.Snapshot.self, from: data)
        var newDefaults = defaults()
        newDefaults.setVisible(true, for: "new")
        newDefaults.setOnLauncher(true, for: "new")
        let restored = SimplePageLayout(restoring: snapshot, defaults: newDefaults)
        XCTAssertTrue(restored.isVisible("item:offline"))
        XCTAssertTrue(restored.isVisible("new"))
        XCTAssertTrue(restored.launcherPages.contains("item:offline"))
        XCTAssertTrue(restored.launcherPages.contains("new"))
        XCTAssertFalse(restored.launcherPages.contains("ping"))
        XCTAssertEqual(restored.order.first, "item:offline")
    }

    func testLegacyPartialDuplicatesUnknownAndConfiguredFallback() {
        var cocDefaults = defaults(policy: .anyVisible)
        cocDefaults = SimplePageLayout(order: cocDefaults.order, visible: Set(cocDefaults.visiblePages),
                                      launcherPages: cocDefaults.launcherPages, navigationPages: ["pages", "settings"],
                                      navigationPolicy: .anyVisible, fallbackNavigationPage: "settings")
        let restored = SimplePageLayout(legacyRawValue: "ping,ping,-pages,-settings,unknown|source,source,unknown", defaults: cocDefaults,
                                        pageForID: { cocDefaults.order.contains($0) ? $0 : nil },
                                        isLauncherPage: { cocDefaults.launcherPages.contains($0) }, missingTilesFollowTabOrder: true)
        XCTAssertEqual(restored.order.first, "ping")
        XCTAssertEqual(Set(restored.order), Set(cocDefaults.order))
        XCTAssertEqual(restored.launcherPages.first, "source")
        XCTAssertFalse(restored.isVisible("pages"))
        XCTAssertTrue(restored.isVisible("settings"))
    }

    func testAnyVisiblePolicyRetainsExistingDirectSettingsTab() {
        var layout = SimplePageLayout(order: ["a", "b", "settings", "c", "d", "pages"],
                                      visible: ["a", "b", "settings", "c", "d", "pages"], launcherPages: [],
                                      navigationPages: ["pages", "settings"], navigationPolicy: .anyVisible)
        XCTAssertEqual(layout.presentation(tabLimit: 5).tabs, layout.visiblePages)
        layout.setVisible(false, for: "settings")
        XCTAssertEqual(layout.presentation(tabLimit: 4).tabs[2], "pages")
    }

    func testAnyVisiblePolicyCanMoveEitherNavigationEntryIntoMore() {
        for (direct, replacement) in [("settings", "pages"), ("pages", "settings")] {
            var layout = SimplePageLayout(order: ["a", "b", "c", direct, "d", replacement],
                                          visible: ["a", "b", "c", "d", "pages", "settings"], launcherPages: [],
                                          navigationPages: ["pages", "settings"], navigationPolicy: .anyVisible)
            let presentation = layout.presentation(tabLimit: 5)
            XCTAssertTrue(layout.moveTabs(from: [3], to: 6, in: presentation))
            XCTAssertEqual(layout.presentation(tabLimit: 5).tabs, ["a", "b", "c", replacement, "d", direct])
            XCTAssertEqual(layout.presentation(tabLimit: 5).overflow, ["d", direct])
        }
    }

    func testLegacyEncoderRejectsAmbiguousIDsAndSnapshotSupportsThem() throws {
        let layout = SimplePageLayout(order: ["a,b", "-hidden", "x|y"], visible: ["a,b"], launcherPages: ["x|y"])
        XCTAssertThrowsError(try layout.legacyRawValue { $0 })
        let data = try JSONEncoder().encode(layout.snapshot)
        let restored = try JSONDecoder().decode(SimplePageLayout<String>.Snapshot.self, from: data)
        XCTAssertEqual(restored, layout.snapshot)
    }
}
