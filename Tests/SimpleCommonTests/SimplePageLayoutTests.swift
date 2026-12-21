import XCTest
@testable import SimpleCommon

final class SimplePageLayoutTests: XCTestCase {
    private func defaults(policy: SimplePageNavigationPolicy = .preferred) -> SimplePageLayout<String> {
        SimplePageLayout(tabOrder: ["host", "connectivity", "ping", "source", "device", "pages", "settings"],
                         visibleTabs: ["host", "connectivity", "ping", "device", "pages"],
                         gridPages: ["host", "connectivity", "ping", "source", "device"],
                         navigationPages: ["pages", "settings"], navigationPolicy: policy)
    }

    func testIndependentOrdersVisibilityAndLegacyRoundTrip() throws {
        var layout = defaults()
        layout.moveGridPage("source", to: "host")
        let rows = layout.presentation()
        XCTAssertTrue(layout.moveTabs(from: [2], to: 0, in: rows))
        layout.setTabVisible(false, for: "device")
        let raw = try layout.legacyRawValue { $0 }
        let restored = SimplePageLayout(legacyRawValue: raw, defaults: defaults(),
                                        pageForID: { defaults().tabOrder.contains($0) ? $0 : nil },
                                        isLauncherPage: { defaults().gridPages.contains($0) })
        XCTAssertEqual(restored, layout)
        XCTAssertEqual(restored.gridPages.first, "source")
        XCTAssertEqual(restored.visibleTabs.first, "ping")
        XCTAssertFalse(restored.isTabVisible("device"))
    }

    func testCapacityChangesDoNotMutateSavedOrderAndKeepNavigationDirect() {
        var layout = defaults()
        layout.setTabVisible(true, for: "source")
        let saved = layout
        XCTAssertTrue(layout.presentation(tabLimit: 5).tabs.prefix(4).contains("pages"))
        XCTAssertEqual(layout.presentation(tabLimit: 5).overflow, ["device", "source"])
        XCTAssertEqual(layout.presentation(tabLimit: 8).tabs, layout.visibleTabs)
        XCTAssertEqual(layout, saved)
        for invalid in [0, 1, -1] { XCTAssertEqual(layout.presentation(tabLimit: invalid).tabs, saved.visibleTabs) }
    }

    func testSidebarEditsCannotRemoveAllEntryPoints() {
        var layout = defaults()
        layout.setTabs(["ping", "source", "ping", "unknown"])
        XCTAssertEqual(layout.visibleTabs, ["ping", "source", "pages"])
        layout.setTabs([])
        XCTAssertEqual(layout.visibleTabs, ["pages"])
        XCTAssertFalse(layout.setTabVisible(false, for: "pages"))
        layout.setTabVisible(true, for: "settings")
        XCTAssertTrue(layout.setTabVisible(false, for: "pages"))
        XCTAssertFalse(layout.setTabVisible(false, for: "settings"))
    }

    func testDynamicPinsAndUnavailableSubsetEditsPreserveSlots() {
        var layout = defaults()
        layout.setTabVisible(true, for: "item:offline")
        layout.setTabVisible(true, for: "item:loaded")
        layout.setGridVisible(true, for: "item:offline")
        layout.setGridVisible(true, for: "item:loaded")
        let unavailableIndex = layout.tabOrder.firstIndex(of: "item:offline")
        let unavailableTileIndex = layout.gridPages.firstIndex(of: "item:offline")
        let available = Set(layout.tabOrder.filter { $0 != "item:offline" })
        let initial = layout.gridPages(availablePages: available)
        XCTAssertTrue(layout.setGridOrder(Array(initial.reversed()), from: initial, availablePages: available))
        XCTAssertEqual(layout.gridPages.firstIndex(of: "item:offline"), unavailableTileIndex)
        let rows = layout.presentation(including: available.contains)
        XCTAssertTrue(layout.moveTabs(from: [0], to: rows.pages.count, in: rows))
        XCTAssertEqual(layout.tabOrder.firstIndex(of: "item:offline"), unavailableIndex)
        XCTAssertTrue(layout.isTabVisible("item:offline"))
        layout.setTabs(["pages"], availablePages: available)
        XCTAssertTrue(layout.isTabVisible("item:offline"))
    }

    func testStaleReordersAndInvalidOffsetsAreRejected() {
        var layout = defaults()
        let rows = layout.presentation()
        let initialTiles = layout.gridPages
        layout.setTabVisible(true, for: "source")
        let latest = layout
        XCTAssertFalse(layout.moveTabs(from: [0], to: 3, in: rows))
        for offsets: IndexSet in [[], [100]] {
            XCTAssertFalse(layout.moveTabs(from: offsets, to: 0, in: layout.presentation()))
        }
        XCTAssertFalse(layout.moveTabs(from: [0], to: 100, in: layout.presentation()))
        XCTAssertFalse(layout.setGridOrder(["host", "host"], from: initialTiles))
        XCTAssertFalse(layout.setGridOrder(Array(initialTiles.reversed()), from: ["stale"]))
        XCTAssertEqual(layout, latest)
    }

    func testSnapshotPreservesRemovedTilesUnavailableIDsAndAddsNewDefaults() throws {
        var layout = defaults()
        layout.setTabVisible(true, for: "item:offline")
        layout.setGridVisible(true, for: "item:offline")
        layout.setGridVisible(false, for: "ping")
        let data = try JSONEncoder().encode(layout.snapshot)
        let snapshot = try JSONDecoder().decode(SimplePageLayout<String>.Snapshot.self, from: data)
        var newDefaults = defaults()
        newDefaults.setTabVisible(true, for: "new")
        newDefaults.setGridVisible(true, for: "new")
        let restored = SimplePageLayout(restoring: snapshot, defaults: newDefaults)
        XCTAssertTrue(restored.isTabVisible("item:offline"))
        XCTAssertTrue(restored.isTabVisible("new"))
        XCTAssertTrue(restored.gridPages.contains("item:offline"))
        XCTAssertTrue(restored.gridPages.contains("new"))
        XCTAssertFalse(restored.gridPages.contains("ping"))
        XCTAssertEqual(restored.tabOrder.first, "item:offline")
    }

    func testLegacyPartialDuplicatesUnknownAndConfiguredFallback() {
        var cocDefaults = defaults(policy: .anyVisible)
        cocDefaults = SimplePageLayout(tabOrder: cocDefaults.tabOrder, visibleTabs: Set(cocDefaults.visibleTabs),
                                      gridPages: cocDefaults.gridPages, navigationPages: ["pages", "settings"],
                                      navigationPolicy: .anyVisible, fallbackNavigationPage: "settings")
        let restored = SimplePageLayout(legacyRawValue: "ping,ping,-pages,-settings,unknown|source,source,unknown", defaults: cocDefaults,
                                        pageForID: { cocDefaults.tabOrder.contains($0) ? $0 : nil },
                                        isLauncherPage: { cocDefaults.gridPages.contains($0) }, missingTilesFollowTabOrder: true)
        XCTAssertEqual(restored.tabOrder.first, "ping")
        XCTAssertEqual(Set(restored.tabOrder), Set(cocDefaults.tabOrder))
        XCTAssertEqual(restored.gridPages.first, "source")
        XCTAssertFalse(restored.isTabVisible("pages"))
        XCTAssertTrue(restored.isTabVisible("settings"))
    }

    func testAnyVisiblePolicyRetainsExistingDirectSettingsTab() {
        var layout = SimplePageLayout(tabOrder: ["a", "b", "settings", "c", "d", "pages"],
                                      visibleTabs: ["a", "b", "settings", "c", "d", "pages"], gridPages: [],
                                      navigationPages: ["pages", "settings"], navigationPolicy: .anyVisible)
        XCTAssertEqual(layout.presentation(tabLimit: 5).tabs, layout.visibleTabs)
        layout.setTabVisible(false, for: "settings")
        XCTAssertEqual(layout.presentation(tabLimit: 4).tabs[2], "pages")
    }

    func testAnyVisiblePolicyCanMoveEitherNavigationEntryIntoMore() {
        for (direct, replacement) in [("settings", "pages"), ("pages", "settings")] {
            var layout = SimplePageLayout(tabOrder: ["a", "b", "c", direct, "d", replacement],
                                          visibleTabs: ["a", "b", "c", "d", "pages", "settings"], gridPages: [],
                                          navigationPages: ["pages", "settings"], navigationPolicy: .anyVisible)
            let presentation = layout.presentation(tabLimit: 5)
            XCTAssertTrue(layout.moveTabs(from: [3], to: 6, in: presentation))
            XCTAssertEqual(layout.presentation(tabLimit: 5).tabs, ["a", "b", "c", replacement, "d", direct])
            XCTAssertEqual(layout.presentation(tabLimit: 5).overflow, ["d", direct])
        }
    }

    func testLegacyGridRemovalsSurviveAndNewDefaultsAreAdded() throws {
        for followsTabOrder in [false, true] {
            let original = defaults()
            var edited = original
            edited.setGridVisible(false, for: "host")
            let raw = try edited.legacyRawValue { $0 }
            let restored = SimplePageLayout(legacyRawValue: raw, defaults: original,
                                            pageForID: { $0 }, isLauncherPage: { _ in true },
                                            missingTilesFollowTabOrder: followsTabOrder)
            XCTAssertEqual(restored, edited)

            var expanded = original
            expanded.setTabVisible(true, for: "new")
            expanded.setGridVisible(true, for: "new")
            let migrated = SimplePageLayout(legacyRawValue: raw, defaults: expanded,
                                            pageForID: { $0 }, isLauncherPage: { _ in true },
                                            missingTilesFollowTabOrder: followsTabOrder)
            XCTAssertFalse(migrated.isGridVisible("host"))
            XCTAssertTrue(migrated.isGridVisible("new"))

            for page in edited.gridPages { edited.setGridVisible(false, for: page) }
            let empty = SimplePageLayout(legacyRawValue: try edited.legacyRawValue { $0 }, defaults: original,
                                         pageForID: { $0 }, isLauncherPage: { _ in true },
                                         missingTilesFollowTabOrder: followsTabOrder)
            XCTAssertTrue(empty.gridPages.isEmpty)
        }
    }

    func testSnapshotAndLegacyRememberRemovedGridOnlyPagesWithoutChangingTabs() throws {
        let original = SimplePageLayout(tabOrder: ["pages"], visibleTabs: ["pages"],
                                        gridPages: ["grid-only"], navigationPages: ["pages"])
        var edited = original
        edited.setGridVisible(false, for: "grid-only")
        XCTAssertEqual(edited.tabOrder, original.tabOrder)
        XCTAssertEqual(edited.hiddenTabs, original.hiddenTabs)
        let data = try JSONEncoder().encode(edited.snapshot)
        let snapshot = try JSONDecoder().decode(SimplePageLayout<String>.Snapshot.self, from: data)
        let restored = SimplePageLayout(restoring: snapshot, defaults: original)
        XCTAssertEqual(restored, edited)
        XCTAssertTrue(restored.gridPages.isEmpty)
        XCTAssertEqual(snapshot.removedGridPages, ["grid-only"])
        let raw = try edited.legacyRawValue { $0 }
        XCTAssertEqual(raw, "pages|-grid-only")

        var expanded = original
        expanded.setGridVisible(true, for: "new-grid-only")
        var migrations = [SimplePageLayout(restoring: snapshot, defaults: expanded)]
        for followsTabOrder in [false, true] {
            let legacy = SimplePageLayout(legacyRawValue: raw, defaults: original,
                                          pageForID: { $0 }, isLauncherPage: { _ in true },
                                          missingTilesFollowTabOrder: followsTabOrder)
            XCTAssertEqual(legacy, edited)
            migrations.append(SimplePageLayout(legacyRawValue: raw, defaults: expanded,
                                               pageForID: { $0 }, isLauncherPage: { _ in true },
                                               missingTilesFollowTabOrder: followsTabOrder))
        }
        for migrated in migrations {
            XCTAssertEqual(migrated.gridPages, ["new-grid-only"])
            XCTAssertEqual(migrated.tabOrder, original.tabOrder)
        }
    }

    func testGridOnlyRemovalMetadataClearsWhenShownPinnedOrDeleted() throws {
        let original = SimplePageLayout(tabOrder: ["pages"], visibleTabs: ["pages"],
                                        gridPages: ["grid-only"], navigationPages: ["pages"])
        var layout = original
        layout.setGridVisible(false, for: "grid-only")
        layout.setGridVisible(false, for: "grid-only")
        XCTAssertEqual(layout.snapshot.removedGridPages, ["grid-only"])
        layout.setGridVisible(true, for: "grid-only")
        XCTAssertEqual(layout, original)
        layout.setGridVisible(false, for: "grid-only")
        layout.setTabVisible(true, for: "grid-only")
        XCTAssertTrue(layout.snapshot.removedGridPages.isEmpty)
        XCTAssertFalse(layout.isGridVisible("grid-only"))
        let restored = SimplePageLayout(restoring: layout.snapshot, defaults: original)
        XCTAssertEqual(restored, layout)
        XCTAssertEqual(SimplePageLayout(legacyRawValue: try layout.legacyRawValue { $0 }, defaults: original,
                                         pageForID: { $0 }, isLauncherPage: { _ in true }), layout)
        layout.setGridVisible(false, for: "another")
        layout.remove("another")
        XCTAssertTrue(layout.snapshot.removedGridPages.isEmpty)
    }

    func testSnapshotCanonicalizesGridOnlyRemovalMetadata() throws {
        let snapshot = SimplePageLayout<String>.Snapshot(tabOrder: ["tab"], hiddenTabs: [], gridPages: ["tile"],
                                                        removedGridPages: ["tab", "tile", "removed", "removed"])
        XCTAssertEqual(snapshot.removedGridPages, ["removed"])
        let data = try JSONEncoder().encode(snapshot)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["removedGridPages"] as? [String], ["removed"])
        XCTAssertEqual(try JSONDecoder().decode(SimplePageLayout<String>.Snapshot.self, from: data), snapshot)
    }

    func testOldLegacySharedOrderAndNewPageMigrationKeepTheirDefaults() {
        for followsTabOrder in [false, true] {
            let original = defaults()
            let restored = SimplePageLayout(legacyRawValue: "ping,host,-pages,-settings", defaults: original,
                                            pageForID: { $0 }, isLauncherPage: { _ in true },
                                            missingTilesFollowTabOrder: followsTabOrder)
            let expected = followsTabOrder ? ["ping", "host", "connectivity", "source", "device"] : original.gridPages
            XCTAssertEqual(restored.gridPages, expected)
            let partial = SimplePageLayout(legacyRawValue: "pages|ping", defaults: original,
                                           pageForID: { $0 }, isLauncherPage: { _ in true },
                                           missingTilesFollowTabOrder: followsTabOrder)
            XCTAssertEqual(Set(partial.gridPages), Set(original.gridPages))
        }
    }

    func testFilteredPreferredNavigationEntryStaysDirectAndProtectsReorders() throws {
        for policy in [SimplePageNavigationPolicy.preferred, .anyVisible] {
            var layout = SimplePageLayout(tabOrder: ["a", "b", "c", "d", "e", "pages", "settings", "offline"],
                                          visibleTabs: ["a", "b", "c", "d", "e", "pages", "settings"],
                                          gridPages: [], navigationPages: ["pages", "settings"], navigationPolicy: policy)
            let initial = layout
            let rows = layout.presentation(tabLimit: 5, including: { $0 != "pages" && $0 != "offline" })
            XCTAssertTrue(rows.tabs.prefix(4).contains("settings"))
            XCTAssertFalse(rows.overflow.contains("settings"))
            XCTAssertEqual(layout, initial)
            if policy == .preferred {
                let settingsIndex = try XCTUnwrap(rows.pages.firstIndex(of: "settings"))
                XCTAssertFalse(layout.moveTabs(from: IndexSet(integer: settingsIndex), to: rows.pages.count, in: rows))
                XCTAssertEqual(layout, initial)
            }
            let source = try XCTUnwrap(rows.pages.firstIndex(of: "e"))
            XCTAssertTrue(layout.moveTabs(from: IndexSet(integer: source), to: 0, in: rows))
            let updated = layout.presentation(tabLimit: 5, including: { $0 != "pages" && $0 != "offline" })
            XCTAssertTrue(updated.tabs.prefix(4).contains("settings"))
            XCTAssertEqual(layout.tabOrder.firstIndex(of: "pages"), initial.tabOrder.firstIndex(of: "pages"))
            XCTAssertEqual(layout.tabOrder.firstIndex(of: "offline"), initial.tabOrder.firstIndex(of: "offline"))
        }
    }

    func testLegacyEncoderRejectsAmbiguousIDsAndSnapshotSupportsThem() throws {
        let layout = SimplePageLayout(tabOrder: ["a,b", "-hiddenTabs", "x|y"], visibleTabs: ["a,b"], gridPages: ["x|y"])
        XCTAssertThrowsError(try layout.legacyRawValue { $0 })
        let data = try JSONEncoder().encode(layout.snapshot)
        let restored = try JSONDecoder().decode(SimplePageLayout<String>.Snapshot.self, from: data)
        XCTAssertEqual(restored, layout.snapshot)
    }
}
