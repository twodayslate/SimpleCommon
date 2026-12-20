// Adapted from AFT’s existing page-layout regression cases.
#if canImport(Testing)
import SwiftUI
import Testing

@testable import SimpleCommon

struct AFTPageLayoutCompatibilityTests {
    @Test func defaultTabsAndTiles() {
        let layout = PageLayout()
        let expected: [TabSelection] = [.calculator, .soldiers, .documents, .reverseCalculator, .pages]
        #expect(layout.tabs(compact: true) == expected)
        #expect(layout.tabs(compact: false) == expected)
        #expect(layout.tiles == TabSelection.allCases.filter { $0 != .settings && $0 != .pages })
    }

    @Test func extraTabsKeepPagesDirectlyAccessible() {
        var layout = PageLayout()
        layout.setVisible(true, for: .stopwatch)
        #expect(layout.tabs(compact: true) == [.calculator, .soldiers, .documents, .pages, .reverseCalculator, .stopwatch])
        #expect(layout.tabs(compact: false) == [.calculator, .soldiers, .documents, .reverseCalculator, .pages, .stopwatch])
        layout.setVisible(false, for: .stopwatch)
        #expect(layout == PageLayout())
    }

    @Test(arguments: 0..<3, [TabSelection.pages, .settings])
    func movingOutOfMorePreservesSavedOrder(_ destination: Int, _ launcher: TabSelection) throws {
        var layout = PageLayout()
        if launcher == .settings {
            layout.setVisible(true, for: .settings)
            layout.setVisible(false, for: .pages)
        }
        layout.setVisible(true, for: .cft)
        for page in [TabSelection.reverseCalculator, .cft] {
            var edited = layout
            let source = try #require(layout.pageOrder(compact: true).firstIndex(of: page))
            edited.moveTabs(from: [source], to: destination, compact: true)

            var restored = PageLayout(rawValue: edited.rawValue)
            let compact = restored.tabs(compact: true)
            #expect(compact[destination] == page)
            #expect(compact[3] == launcher)

            var expected = layout.tabs(compact: false).filter { $0 != page }
            expected.insert(page, at: destination)
            #expect(restored.tabs(compact: false) == expected)
            restored.setVisible(false, for: .cft)
            #expect(restored.tabs(compact: true) == expected.filter { $0 != .cft })
        }
    }

    @Test(arguments: [TabSelection.reverseCalculator, .cft], [TabSelection.pages, .settings])
    func reorderingWithinMoreSurvivesRemovingAnotherTab(_ page: TabSelection, _ launcher: TabSelection) throws {
        var layout = PageLayout()
        if launcher == .settings {
            layout.setVisible(true, for: .settings)
            // Use the same saved launcher position as the default Pages layout.
            let rows = layout.pageOrder(compact: false)
            let source = try #require(rows.firstIndex(of: .settings))
            let pages = try #require(rows.firstIndex(of: .pages))
            layout.moveTabs(from: [source], to: pages, compact: false)
            layout.setVisible(false, for: .pages)
        }
        layout.setVisible(true, for: .cft)
        let rows = layout.pageOrder(compact: true)
        #expect(Array(layout.tabs(compact: true).suffix(2)) == [.reverseCalculator, .cft])
        let source = try #require(rows.firstIndex(of: page))
        let destination = try #require(rows.firstIndex(of: page == .cft ? .reverseCalculator : .cft))
        layout.moveTabs(from: [source], to: destination + (page == .cft ? 0 : 1), compact: true)

        var restored = PageLayout(rawValue: layout.rawValue)
        #expect(Array(restored.tabs(compact: true).suffix(2)) == [.cft, .reverseCalculator])
        let saved = restored.tabs(compact: false)
        let cft = try #require(saved.firstIndex(of: .cft))
        let reverse = try #require(saved.firstIndex(of: .reverseCalculator))
        #expect(cft < reverse)
        restored.setVisible(false, for: .documents)
        let expected: [TabSelection] = [.calculator, .soldiers, launcher, .cft, .reverseCalculator]
        #expect(restored.tabs(compact: true) == expected)
    }

    @Test(arguments: [TabSelection.pages, .settings])
    func reorderingAroundDisplacedTabSurvivesRemovingTabs(_ launcher: TabSelection) throws {
        var layout = PageLayout()
        if launcher == .settings {
            layout.setVisible(true, for: .settings)
            layout.setVisible(false, for: .pages)
        }
        // Leave CFT before the launcher so the displaced Reverse tab sits in the middle of More.
        let rows = layout.pageOrder(compact: false)
        let source = try #require(rows.firstIndex(of: launcher))
        let cft = try #require(rows.firstIndex(of: .cft))
        layout.moveTabs(from: [source], to: cft + 1, compact: true)
        layout.setVisible(true, for: .cft)
        layout.setVisible(true, for: .mosChecker)
        #expect(Array(layout.tabs(compact: true).suffix(3)) == [.cft, .reverseCalculator, .mosChecker])

        let displayed = layout.pageOrder(compact: true)
        let mos = try #require(displayed.firstIndex(of: .mosChecker))
        let target = try #require(displayed.firstIndex(of: .cft))
        layout.moveTabs(from: [mos], to: target, compact: true)
        let expected: [TabSelection] = [.mosChecker, .cft, .reverseCalculator]
        #expect(Array(layout.tabs(compact: true).suffix(3)) == expected)

        var restored = PageLayout(rawValue: layout.rawValue)
        restored.setVisible(false, for: .calculator)
        restored.setVisible(false, for: .documents)
        #expect(!restored.hasOverflow(compact: true))
        #expect(restored.tabs(compact: true) == [.soldiers, launcher] + expected)
        #expect(restored.tabs(compact: false) == restored.tabs(compact: true))
    }

    @Test(arguments: [TabSelection.reverseCalculator, .cft])
    func movingFromMoreIntoFourthSlotKeepsDraggedTab(_ page: TabSelection) throws {
        var layout = PageLayout()
        layout.setVisible(true, for: .cft)
        let source = try #require(layout.pageOrder(compact: true).firstIndex(of: page))
        layout.moveTabs(from: [source], to: 3, compact: true)

        let restored = PageLayout(rawValue: layout.rawValue)
        #expect(Array(restored.tabs(compact: true).prefix(4)) == [.calculator, .soldiers, .pages, page])
    }

    @Test(arguments: [TabSelection.pages, .settings])
    func draggingLauncherIntoMoreLeavesSavedOrderUnchanged(_ launcher: TabSelection) throws {
        var layout = PageLayout()
        if launcher == .settings {
            layout.setVisible(true, for: .settings)
            layout.setVisible(false, for: .pages)
        }
        layout.setVisible(true, for: .cft)
        let before = layout
        let rows = layout.pageOrder(compact: true)
        let source = try #require(rows.firstIndex(of: launcher))
        let last = try #require(rows.lastIndex(where: layout.visible.contains))
        layout.moveTabs(from: [source], to: last + 1, compact: true)

        #expect(layout == before)
        #expect(PageLayout(rawValue: layout.rawValue).tabs(compact: true) == before.tabs(compact: true))
        layout.moveTabs(from: [source], to: 0, compact: true)
        #expect(layout.tabs(compact: true).first == launcher)
    }

    @Test(arguments: [TabSelection.pages, .settings])
    func reorderingDirectTabsDoesNotSaveTheCompactTabSwap(_ launcher: TabSelection) throws {
        var layout = PageLayout()
        if launcher == .settings {
            layout.setVisible(true, for: .settings)
            layout.setVisible(false, for: .pages)
        }
        layout.setVisible(true, for: .cft)
        var expected = layout
        expected.moveTabs(from: [1], to: 0, compact: false)

        let source = try #require(layout.pageOrder(compact: true).firstIndex(of: .soldiers))
        layout.moveTabs(from: [source], to: 0, compact: true)
        var restored = PageLayout(rawValue: layout.rawValue)
        #expect(Array(restored.tabs(compact: true).prefix(4)) == [.soldiers, .calculator, .documents, launcher])
        #expect(restored == expected)

        restored.setVisible(false, for: .cft)
        #expect(restored.tabs(compact: true) == [.soldiers, .calculator, .documents, .reverseCalculator, launcher])
    }

    @Test(arguments: [TabSelection.settings, .reverseCalculator])
    func movingAcrossOnlyHiddenRowsPreservesVisibleOrder(_ page: TabSelection) throws {
        var layout = PageLayout()
        layout.setVisible(true, for: .settings)
        layout.setVisible(false, for: .pages)
        layout.setVisible(true, for: .cft)
        let before = layout
        var rows = layout.pageOrder(compact: true)
        let source = try #require(rows.firstIndex(of: page))
        let cft = try #require(rows.firstIndex(of: .cft))
        let destination = page == .settings ? cft : cft + 1
        rows.move(fromOffsets: [source], toOffset: destination)
        layout.moveTabs(from: [source], to: destination, compact: true)

        let restored = PageLayout(rawValue: layout.rawValue)
        #expect(restored.pageOrder(compact: true) == rows)
        #expect(restored.tabs(compact: false) == before.tabs(compact: false))
    }

    @Test func movingHiddenRowsDoesNotSaveTheCompactTabSwap() throws {
        var layout = PageLayout()
        layout.setVisible(true, for: .cft)
        let rows = layout.pageOrder(compact: true)
        let source = try #require(rows.firstIndex(of: .instructions))
        let target = try #require(rows.firstIndex(of: .stopwatch))
        layout.moveTabs(from: [source], to: target, compact: true)

        var restored = PageLayout(rawValue: layout.rawValue)
        #expect(restored.pageOrder(compact: true)[target] == .instructions)
        restored.setVisible(false, for: .cft)
        #expect(restored.tabs(compact: true) == PageLayout().tabs(compact: true))
    }

    @Test func movingFromMoreKeepsSettingsReachableWhenPagesIsHidden() throws {
        var layout = PageLayout()
        layout.setVisible(true, for: .settings)
        layout.setVisible(false, for: .pages)
        layout.setVisible(true, for: .cft)
        let source = try #require(layout.pageOrder(compact: true).firstIndex(of: .cft))
        layout.moveTabs(from: [source], to: 3, compact: true)
        #expect(Array(layout.tabs(compact: true).prefix(4)) == [.calculator, .soldiers, .settings, .cft])
    }

    @Test func cannotHideBothWaysIntoSettings() {
        var layout = PageLayout()
        layout.setVisible(false, for: .pages)
        #expect(layout.visible.contains(.pages))
        layout.setVisible(true, for: .settings)
        layout.setVisible(false, for: .pages)
        layout.setVisible(false, for: .settings)
        #expect(layout.navigationTab == .settings)
        #expect(layout.visible.contains(.settings))
        #expect(!layout.visible.contains(.pages))
    }

    @Test func storesGridAndTabOrdersIndependently() {
        var layout = PageLayout()
        layout.moveTile(.instructions, to: .calculator)
        layout.moveTabs(from: [2], to: 0, compact: true)
        layout.setVisible(false, for: .soldiers)
        var restored = PageLayout(rawValue: layout.rawValue)
        #expect(restored == layout)
        #expect(restored.tiles.first == .instructions)
        #expect(restored.tabs(compact: true).first == .documents)
        restored.setVisible(true, for: .soldiers)
        #expect(restored.tabs(compact: true) == [.documents, .calculator, .soldiers, .reverseCalculator, .pages])
    }

    @Test func restoresMissingPagesAndIgnoresDuplicateOrUnknownEntries() {
        let layout = PageLayout(rawValue: "-pages,-settings,cft,cft,missing|pages,missing,cft,cft")
        #expect(layout.visible.contains(.pages))
        #expect(layout.tiles.first == .cft)
        #expect(layout.tiles.count == PageLayout().tiles.count)
        #expect(Set(layout.tiles) == Set(PageLayout().tiles))
        #expect(layout.pageOrder(compact: true).count == TabSelection.allCases.count)
    }

}

enum TabSelection: String, CaseIterable {
    case calculator, soldiers, documents, reverseCalculator, pages, cft, mosChecker
    case bodyComposition, waistToHeightRatio, stopwatch, instructions, settings
}

/// The thin adapter an app can use while preserving its existing preference format.
private struct PageLayout: Equatable {
    private var shared: SimplePageLayout<TabSelection>
    private static var defaults: SimplePageLayout<TabSelection> {
        SimplePageLayout(order: TabSelection.allCases,
                         visible: [.calculator, .soldiers, .documents, .reverseCalculator, .pages],
                         launcherPages: TabSelection.allCases.filter { $0 != .pages && $0 != .settings },
                         navigationPages: [.pages, .settings])
    }
    init() { shared = Self.defaults }
    init(rawValue: String) {
        shared = SimplePageLayout(legacyRawValue: rawValue, defaults: Self.defaults,
                                  pageForID: TabSelection.init(rawValue:),
                                  isLauncherPage: { $0 != .pages && $0 != .settings })
    }
    var rawValue: String { (try? shared.legacyRawValue { $0.rawValue }) ?? "" }
    var visible: Set<TabSelection> { Set(shared.visiblePages) }
    var tiles: [TabSelection] { shared.launcherPages }
    var navigationTab: TabSelection? { shared.navigationPage }
    func hasOverflow(compact: Bool) -> Bool { !shared.presentation(tabLimit: compact ? 5 : nil).overflow.isEmpty }
    func tabs(compact: Bool) -> [TabSelection] { shared.presentation(tabLimit: compact ? 5 : nil).tabs }
    func pageOrder(compact: Bool) -> [TabSelection] { shared.presentation(tabLimit: compact ? 5 : nil).pages }
    mutating func moveTabs(from offsets: IndexSet, to destination: Int, compact: Bool) {
        shared.moveTabs(from: offsets, to: destination, in: shared.presentation(tabLimit: compact ? 5 : nil))
    }
    mutating func setVisible(_ value: Bool, for page: TabSelection) { shared.setVisible(value, for: page) }
    mutating func moveTile(_ page: TabSelection, to target: TabSelection) { shared.moveLauncherPage(page, to: target) }
}

#endif
