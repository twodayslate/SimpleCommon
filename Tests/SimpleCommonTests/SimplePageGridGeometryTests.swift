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

    func testEveryPartOfTallCardsCanScrollIntoAClearPane() {
        let viewport = CGSize(width: 800, height: 700)
        let middle = CGRect(x: 0, y: 280, width: 800, height: 40)
        let low = CGRect(x: 0, y: 500, width: 800, height: 40)
        let top = CGRect(x: 0, y: 0, width: 800, height: 100)
        let bottom = CGRect(x: 0, y: 600, width: 800, height: 100)
        let geometry = SimplePageGridGeometry()
        for regions in [[middle], [low], [top], [bottom], [top, middle, bottom]] {
            for height: CGFloat in [500, 1000] {
                for prefix in [false, true] {
                    let heights: [CGFloat] = prefix ? [108, 108, height, 108, 108, 108] : [height]
                    let cardIndex = prefix ? 2 : 0
                    let initial = geometry.frames(itemHeights: heights, viewport: viewport, reservedRegions: regions)
                    let maximumOffset = max(0, initial.contentSize.height - viewport.height)
                    let samples = Set(Array(stride(from: CGFloat.zero, to: height, by: 25)) + [height - 1])
                    var reached: Set<CGFloat> = []
                    for offset in Array(stride(from: CGFloat.zero, through: maximumOffset, by: 2)) + [maximumOffset] {
                        let result = geometry.frames(itemHeights: heights, viewport: viewport, reservedRegions: regions,
                                                     contentOffset: CGPoint(x: 0, y: offset))
                        guard offset <= max(0, result.contentSize.height - viewport.height) else { continue }
                        let card = result.items[cardIndex]
                        for sample in samples {
                            let point = CGPoint(x: card.midX, y: card.minY + sample - offset)
                            if CGRect(origin: .zero, size: viewport).contains(point), !regions.contains(where: { $0.contains(point) }) {
                                reached.insert(sample)
                            }
                        }
                    }
                    XCTAssertTrue(samples.subtracting(reached).isEmpty,
                                  "Unreachable content in \(height)-point card, prefix=\(prefix), regions=\(regions): \(samples.subtracting(reached).sorted())")
                }
            }
        }
    }

    func testRowsThatFitOnlyAboveTheFinalFoldRemainReachable() {
        let viewport = CGSize(width: 800, height: 700)
        let low = CGRect(x: 0, y: 600, width: 800, height: 40)
        let bottom = CGRect(x: 0, y: 600, width: 800, height: 100)
        let middle = CGRect(x: 0, y: 280, width: 800, height: 40)
        let geometry = SimplePageGridGeometry()
        for regions in [[low], [bottom], [middle, low]] {
            for heights in [Array(repeating: CGFloat(108), count: 10),
                            Array(repeating: CGFloat(108), count: 8) + [180, 180]] {
                let initial = geometry.frames(itemHeights: heights, viewport: viewport, reservedRegions: regions)
                let maximumOffset = max(0, initial.contentSize.height - viewport.height)
                var reached = Array(repeating: Set<Int>(), count: heights.count)
                for offset in Array(stride(from: CGFloat.zero, through: maximumOffset, by: 1)) + [maximumOffset] {
                    let result = geometry.frames(itemHeights: heights, viewport: viewport, reservedRegions: regions,
                                                 contentOffset: CGPoint(x: 0, y: offset))
                    // A layout that removes its own scroll range cannot expose content at rest.
                    guard offset <= max(0, result.contentSize.height - viewport.height) else { continue }
                    for (index, card) in result.items.enumerated() {
                        for sample in 0..<Int(heights[index]) {
                            let point = CGPoint(x: card.midX, y: card.minY + CGFloat(sample) - offset)
                            if CGRect(origin: .zero, size: viewport).contains(point), !regions.contains(where: { $0.contains(point) }) {
                                reached[index].insert(sample)
                            }
                        }
                    }
                }
                for index in heights.indices {
                    XCTAssertEqual(reached[index].count, Int(heights[index]),
                                   "Unreachable content in card \(index), heights=\(heights), regions=\(regions)")
                }
            }
        }
    }

    func testMixedHeightRowsRemainReachableAcrossHorizontalRegions() {
        let viewport = CGSize(width: 800, height: 700)
        let top = CGRect(x: 0, y: 0, width: 800, height: 100)
        let high = CGRect(x: 0, y: 100, width: 800, height: 40)
        let middle = CGRect(x: 0, y: 280, width: 800, height: 40)
        let low = CGRect(x: 0, y: 600, width: 800, height: 40)
        let bottom = CGRect(x: 0, y: 600, width: 800, height: 100)
        let geometry = SimplePageGridGeometry()
        for regions in [[top], [high], [middle], [low], [bottom], [high, low], [top, middle, bottom]] {
            for heights: [CGFloat] in [[500, 108, 108, 108], [108, 108, 500, 108],
                                      [108, 108, 240, 108, 108, 108], [108, 108, 108, 108, 1000, 108],
                                      [108, 108, 240, 108, 108, 108, 108, 108],
                                      [240, 108, 108, 108, 108, 108, 108, 108, 108, 108],
                                      [240, 108, 240, 108, 240, 108]] {
                let initial = geometry.frames(itemHeights: heights, viewport: viewport, reservedRegions: regions)
                let maximumOffset = max(0, initial.contentSize.height - viewport.height)
                let samples = heights.map { height in
                    Set(Array(stride(from: CGFloat.zero, to: height, by: 25)) + [height - 1])
                }
                var reached = Array(repeating: Set<CGFloat>(), count: heights.count)
                for offset in Array(stride(from: CGFloat.zero, through: maximumOffset, by: 1)) + [maximumOffset] {
                    let result = geometry.frames(itemHeights: heights, viewport: viewport, reservedRegions: regions,
                                                 contentOffset: CGPoint(x: 0, y: offset))
                    guard offset <= max(0, result.contentSize.height - viewport.height) else { continue }
                    for (index, card) in result.items.enumerated() {
                        for sample in samples[index] {
                            let point = CGPoint(x: card.midX, y: card.minY + sample - offset)
                            if CGRect(origin: .zero, size: viewport).contains(point), !regions.contains(where: { $0.contains(point) }) {
                                reached[index].insert(sample)
                            }
                        }
                    }
                }
                for index in heights.indices {
                    XCTAssertEqual(reached[index], samples[index],
                                   "Unreachable content in card \(index), heights=\(heights), regions=\(regions)")
                }
            }
        }
    }

    func testVerticalEdgeExclusionsLeaveVisibleColumnsWhileScrolling() {
        let viewport = CGSize(width: 600, height: 700)
        let left = CGRect(x: -10, y: 0, width: 40, height: 700)
        let right = CGRect(x: 570, y: 0, width: 40, height: 700)
        for regions in [[left], [right], [left, right]] {
            for rtl in [false, true] {
                for offset: CGFloat in [0, 100] {
                    let result = SimplePageGridGeometry().frames(itemHeights: Array(repeating: 108, count: 20), viewport: viewport,
                                                                 reservedRegions: regions, contentOffset: CGPoint(x: 0, y: offset),
                                                                 isRightToLeft: rtl)
                    XCTAssertEqual(result.items.count, 20)
                    XCTAssertEqual(result.items[0].minY, 16)
                    XCTAssertTrue(result.items.contains { $0.offsetBy(dx: 0, dy: -offset).intersects(CGRect(origin: .zero, size: viewport)) })
                    let minimumX = regions.contains(left) ? left.maxX : 16
                    let maximumX = regions.contains(right) ? right.minX : 584
                    XCTAssertTrue(result.items.allSatisfy { $0.width > 0 && $0.minX >= minimumX && $0.maxX <= maximumX })
                }
            }
        }
    }

    func testFullyOccludedColumnsHaveNoCardFrames() {
        let result = SimplePageGridGeometry().frames(itemHeights: [108, 108], viewport: CGSize(width: 600, height: 700),
                                                     reservedRegions: [CGRect(x: -10, y: 0, width: 620, height: 700)])
        XCTAssertTrue(result.items.isEmpty)
        XCTAssertEqual(result.contentSize, CGSize(width: 600, height: 0))
    }

    func testPartialOcclusionsKeepClearSpaceAcrossViewportShapes() {
        let geometry = SimplePageGridGeometry()
        for width: CGFloat in [320, 414] {
            let viewport = CGSize(width: width, height: 800)
            let regions = [CGRect(x: 0, y: 400, width: width, height: 400),
                           CGRect(x: -10, y: -10, width: width + 20, height: 410),
                           CGRect(x: -10, y: 200, width: width + 20, height: 400)]
            for region in regions {
                for rtl in [false, true] {
                    let result = geometry.frames(itemHeights: [108, 108, 108, 108], viewport: viewport,
                                                 reservedRegions: [region], isRightToLeft: rtl)
                    XCTAssertEqual(result.items.count, 4, "Missing cards for \(viewport), region=\(region)")
                    XCTAssertTrue(result.items.allSatisfy {
                        CGRect(origin: .zero, size: viewport).contains($0) && !$0.intersects(region)
                    })
                }
            }
        }
        let viewport = CGSize(width: 800, height: 300)
        for region in [CGRect(x: 0, y: 0, width: 400, height: 300),
                       CGRect(x: 400, y: -10, width: 400, height: 320)] {
            let result = geometry.frames(itemHeights: [108, 108, 108, 108], viewport: viewport,
                                         reservedRegions: [region])
            XCTAssertEqual(result.items.count, 4)
            XCTAssertTrue(result.items.allSatisfy {
                CGRect(origin: .zero, size: viewport).contains($0) && !$0.intersects(region)
            })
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
