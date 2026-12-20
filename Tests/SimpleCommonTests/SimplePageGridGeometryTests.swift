import XCTest
@testable import SimpleCommon

final class SimplePageGridGeometryTests: XCTestCase {
    func testBookFoldSupportsUnequalPanelsAndAccessibility() {
        let fold = CGRect(x: 300, y: 0, width: 40, height: 700)
        let geometry = SimplePageGridGeometry()
        for accessibility in [false, true] {
            let result = geometry.frames(itemHeights: Array(repeating: 108, count: 12), viewport: CGSize(width: 800, height: 700),
                                         reservedRegions: [fold], accessibilitySize: accessibility)
            XCTAssertEqual(result.items[0].minX, 16)
            XCTAssertEqual(result.items[0].width, 284)
            XCTAssertEqual(result.items[1].minX, 340)
            XCTAssertEqual(result.items[1].width, 444)
            XCTAssertTrue(result.items.allSatisfy { !$0.intersects(fold) })
        }
    }

    func testTabletopExclusionStaysWithViewportDuringScroll() {
        let fold = CGRect(x: 0, y: 280, width: 800, height: 40)
        for offset: CGFloat in [0, 60, 170] {
            let result = SimplePageGridGeometry().frames(itemHeights: Array(repeating: 108, count: 30),
                                                         viewport: CGSize(width: 800, height: 700), reservedRegions: [fold],
                                                         contentOffset: CGPoint(x: 0, y: offset))
            let excluded = fold.offsetBy(dx: 0, dy: offset)
            XCTAssertTrue(result.items.allSatisfy { !$0.intersects(excluded) })
        }
    }

    func testLargeTextRowsGrowAndOrdinaryGridCollapsesToOneColumn() {
        let result = SimplePageGridGeometry().frames(itemHeights: [240, 108, 160], viewport: CGSize(width: 400, height: 800),
                                                     accessibilitySize: true)
        XCTAssertEqual(result.items[0].height, 240)
        XCTAssertEqual(result.items[1].minY, 268)
        XCTAssertEqual(result.items[0].width, 368)
        XCTAssertEqual(result.items[2].height, 160)
    }

    func testRTLReversesVisualColumnsWithoutChangingRowOrder() {
        let size = CGSize(width: 800, height: 700)
        let geometry = SimplePageGridGeometry()
        let ltr = geometry.frames(itemHeights: [108, 108], viewport: size).items
        let rtl = geometry.frames(itemHeights: [108, 108], viewport: size, isRightToLeft: true).items
        XCTAssertEqual(rtl, Array(ltr.reversed()))
    }

    func testAdaptiveColumnsInvalidRegionsAndNarrowBounds() {
        var geometry = SimplePageGridGeometry()
        geometry.columns = .adaptive(minimumWidth: 160, maximumColumns: 6)
        let result = geometry.frames(itemHeights: Array(repeating: 108, count: 10), viewport: CGSize(width: 900, height: 700),
                                     reservedRegions: [.null, .infinite, CGRect(x: -100, y: -100, width: 10, height: 10)])
        XCTAssertEqual(result.items.filter { $0.minY == 16 }.count, 5)
        geometry.columns = .fixed(0)
        let narrow = geometry.frames(itemHeights: [108], viewport: CGSize(width: 10, height: 700))
        XCTAssertTrue(narrow.items.allSatisfy { $0.minX >= 0 && $0.maxX <= 10 && $0.width >= 0 && $0.height.isFinite })
        geometry.columns = .fixed(64)
        let manyColumns = geometry.frames(itemHeights: Array(repeating: 108, count: 10), viewport: CGSize(width: 60, height: 700))
        XCTAssertTrue(manyColumns.items.allSatisfy { $0.minX >= 0 && $0.maxX <= 60 && $0.width > 0 })
    }
}
