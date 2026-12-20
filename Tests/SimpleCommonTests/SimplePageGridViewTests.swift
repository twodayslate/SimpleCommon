#if canImport(UIKit) && !os(tvOS) && !os(watchOS)
import XCTest
import SwiftUI
import UIKit
@testable import SimpleCommon

@MainActor final class SimplePageGridViewTests: XCTestCase {
    override func setUpWithError() throws {
        #if targetEnvironment(macCatalyst)
        throw XCTSkip("Hostless Catalyst package tests cannot create UIWindow; run renderer tests in the iOS test host.")
        #endif
    }

    private func window(for view: UIView, size: CGSize = CGSize(width: 600, height: 800)) -> UIWindow {
        let controller = UIViewController()
        controller.view = view
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = controller
        window.isHidden = false
        window.layoutIfNeeded()
        controller.view.layoutIfNeeded()
        return window
    }

    private func settle(_ grid: SimplePageGridView<String>) async {
        for _ in 0..<4 {
            grid.setNeedsLayout(); grid.layoutIfNeeded(); grid.collectionView.layoutIfNeeded()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    func testNativeCardsRefreshWithoutIdentityChangesAndRespectFold() async throws {
        let grid = SimplePageGridView<String>()
        var title = "Original"
        grid.configureCell = { cell, _ in cell.contentConfiguration = SimplePageCardContentConfiguration(title: title, image: UIImage(systemName: "star")) }
        grid.pageAccessibilityLabel = { _ in title }
        grid.pageAccessibilityIdentifier = { "launch-page-\($0)" }
        grid.reservedRegionProvider = { view in [CGRect(x: 250, y: 0, width: 40, height: view.bounds.height)] }
        grid.apply(["a", "b", "c"])
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let first = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)))
        XCTAssertEqual(first.accessibilityLabel, "Original")
        XCTAssertEqual(first.accessibilityIdentifier, "launch-page-a")
        let fold = CGRect(x: 250, y: 0, width: 40, height: grid.bounds.height)
        for cell in grid.collectionView.visibleCells { XCTAssertFalse(cell.frame.intersects(fold)) }
        title = "Changed"
        grid.apply(["a", "b", "c"])
        await settle(grid)
        XCTAssertEqual(grid.collectionView.cellForItem(at: IndexPath(item: 0, section: 0))?.accessibilityLabel, "Changed")
        XCTAssertEqual(grid.collectionView.numberOfItems(inSection: 0), 3)
    }

    func testAccessibilityReorderCommitsAndRejectsThroughAppCallback() async throws {
        let grid = SimplePageGridView<String>()
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        grid.apply(["a", "b", "c"])
        var accept = false
        var proposals: [[String]] = []
        grid.onReorder = { initial, proposed in
            XCTAssertEqual(initial, ["a", "b", "c"])
            proposals.append(proposed)
            return accept
        }
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let cell = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)))
        let action = try XCTUnwrap(cell.accessibilityCustomActions?.first)
        XCTAssertFalse(action.actionHandler?(action) ?? true)
        XCTAssertEqual(grid.pages, ["a", "b", "c"])
        accept = true
        XCTAssertTrue(action.actionHandler?(action) ?? false)
        await settle(grid)
        XCTAssertEqual(grid.pages, ["b", "a", "c"])
        XCTAssertEqual(proposals, [["b", "a", "c"], ["b", "a", "c"]])
    }

    func testHandleMovementKeepsInitialCardWhenRecognitionBeginsAcrossFold() async throws {
        let grid = SimplePageGridView<String>()
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        grid.reservedRegionProvider = { view in [CGRect(x: 250, y: 0, width: 40, height: view.bounds.height)] }
        var proposals: [[String]] = []
        grid.onReorder = { initial, proposed in
            XCTAssertEqual(initial, ["a", "b", "c", "d"])
            proposals.append(proposed)
            return true
        }
        grid.apply(["a", "b", "c", "d"])
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let collection = grid.collectionView
        let first = IndexPath(item: 0, section: 0)
        let target = IndexPath(item: 1, section: 0)
        let destination = try XCTUnwrap(collection.layoutAttributesForItem(at: target)).center
        let cell = try XCTUnwrap(collection.cellForItem(at: first) as? SimplePageGridCell)
        let handlePoint = collection.convert(cell.handle.center, from: cell.contentView)
        let receiver = try XCTUnwrap(collection.delegate as? SimplePageGridDelegate)
        let press = try XCTUnwrap(collection.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first { $0.delegate === receiver })
        let touch = PageGridTestTouch(point: handlePoint)
        XCTAssertEqual(press.delegate?.gestureRecognizer?(press, shouldReceive: touch), true)
        let probe = PageGridTestPress()
        probe.point = CGPoint(x: destination.x + handlePoint.x - cell.center.x,
                              y: destination.y + handlePoint.y - cell.center.y)
        probe.phase = .began
        receiver.handleMove(probe)
        await settle(grid)
        probe.phase = .ended
        receiver.handleMove(probe)
        await settle(grid)
        XCTAssertEqual(proposals, [["b", "a", "c", "d"]])
        XCTAssertEqual(grid.pages, ["b", "a", "c", "d"])
    }

    func testSynchronousScopeChangeIsNotOverwrittenByReorder() async throws {
        let grid = SimplePageGridView<String>()
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        grid.apply(["a", "b"], revision: "first")
        grid.onReorder = { _, _ in grid.apply(["a", "b"], revision: "second"); return true }
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let cell = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)))
        let action = try XCTUnwrap(cell.accessibilityCustomActions?.first)
        XCTAssertTrue(action.actionHandler?(action) ?? false)
        XCTAssertEqual(grid.pages, ["a", "b"])
    }

    func testScopeChangeDuringHandleDragRestoresLatestOrder() async throws {
        let grid = SimplePageGridView<String>()
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        grid.apply(["a", "b"], revision: "first")
        var commits = 0
        grid.onReorder = { _, _ in commits += 1; return true }
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let collection = grid.collectionView
        let receiver = try XCTUnwrap(collection.delegate as? SimplePageGridDelegate)
        let press = try XCTUnwrap(collection.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first { $0.delegate === receiver })
        let cell = try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 0, section: 0)) as? SimplePageGridCell)
        let point = collection.convert(cell.handle.center, from: cell.contentView)
        XCTAssertTrue(receiver.gestureRecognizer(press, shouldReceive: PageGridTestTouch(point: point)))
        let probe = PageGridTestPress()
        probe.point = point; probe.phase = .began
        receiver.handleMove(probe)
        let target = try XCTUnwrap(collection.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))).center
        probe.point.x += target.x - cell.center.x
        probe.phase = .changed
        receiver.handleMove(probe)
        grid.apply(["a", "b"], revision: "second")
        probe.phase = .ended
        receiver.handleMove(probe)
        await settle(grid)
        XCTAssertEqual(commits, 0)
        XCTAssertEqual(grid.pages, ["a", "b"])
        XCTAssertEqual(collection.cellForItem(at: IndexPath(item: 0, section: 0))?.accessibilityLabel, "a")
    }

    func testSwiftUICardsInheritEnvironmentAndRetainStateOnContentRefresh() async throws {
        let probe = CardProbe()
        func root(_ marker: String) -> some View {
            SimplePageGrid(["a", "b"], onReorder: { _, _ in true }) { id in
                EnvironmentCard(id: id, probe: probe)
            }.environment(\.pageGridTestMarker, marker)
        }
        let host = UIHostingController(rootView: root("first"))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true }
        for _ in 0..<50 where probe.values["a"] == nil {
            host.view.layoutIfNeeded()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        let original = try XCTUnwrap(probe.values["a"])
        XCTAssertEqual(original.marker, "first")
        host.rootView = root("second")
        for _ in 0..<50 where probe.values["a"]?.marker != "second" {
            host.view.layoutIfNeeded()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        let updated = try XCTUnwrap(probe.values["a"])
        XCTAssertEqual(updated.marker, "second")
        XCTAssertEqual(updated.identity, original.identity)
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        let cell = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)))
        XCTAssertGreaterThanOrEqual(cell.frame.height, 108)
        XCTAssertLessThan(cell.frame.height, 500)
    }

    func testCardBuilderObservesCapturedStateWithoutChangingIDs() async throws {
        let probe = CardProbe()
        let state = CardStateDriver()
        let host = UIHostingController(rootView: CapturedStateGrid(probe: probe, driver: state))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true }
        for _ in 0..<50 where probe.values["a"] == nil {
            host.view.layoutIfNeeded()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        let original = try XCTUnwrap(probe.values["a"])
        XCTAssertEqual(original.marker, "first")
        state.update?("second")
        for _ in 0..<50 where probe.values["a"]?.marker != "second" {
            host.view.layoutIfNeeded()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(probe.values["a"]?.marker, "second")
        XCTAssertEqual(probe.values["a"]?.identity, original.identity)
    }

    func testCardInternalStateResizesItsRowAndContentSize() async throws {
        let driver = CardHeightDriver()
        let host = UIHostingController(rootView: SimplePageGrid(["a", "b", "c", "d"], onReorder: { _, _ in true }) { id in
            ResizingCard(id: id, driver: driver)
        })
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true }
        for _ in 0..<50 where driver.update == nil {
            host.view.layoutIfNeeded()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        let update = try XCTUnwrap(driver.update)
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        for height: CGFloat in [400, 140, 108] {
            update(height)
            for _ in 0..<50 {
                host.view.layoutIfNeeded()
                grid.collectionView.layoutIfNeeded()
                let frame = grid.collectionView.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame
                if frame?.height == height { break }
                try? await Task.sleep(nanoseconds: 20_000_000)
            }
            let first = try XCTUnwrap(grid.collectionView.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
            let peer = try XCTUnwrap(grid.collectionView.layoutAttributesForItem(at: IndexPath(item: 1, section: 0)))
            let nextRow = try XCTUnwrap(grid.collectionView.layoutAttributesForItem(at: IndexPath(item: 2, section: 0)))
            XCTAssertEqual(first.frame.height, height, accuracy: 0.5)
            XCTAssertEqual(peer.frame.height, height, accuracy: 0.5)
            XCTAssertEqual(nextRow.frame.minY, first.frame.maxY + 12, accuracy: 0.5)
            XCTAssertEqual(grid.collectionView.contentSize.height, nextRow.frame.maxY + 16, accuracy: 0.5)

            // Reconfiguring the same identities must retain both state and the new height.
            grid.apply(grid.pages)
            await settle(grid)
            let refreshed = try XCTUnwrap(grid.collectionView.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
            XCTAssertEqual(refreshed.frame.height, height, accuracy: 0.5)
        }
    }

    private func descendants(_ view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap(descendants)
    }
}

private final class PageGridTestTouch: UITouch {
    let point: CGPoint
    init(point: CGPoint) { self.point = point; super.init() }
    override func location(in view: UIView?) -> CGPoint { point }
}

private final class PageGridTestPress: UILongPressGestureRecognizer {
    var point: CGPoint = .zero
    var phase: UIGestureRecognizer.State = .possible
    override var state: UIGestureRecognizer.State {
        get { phase }
        set { phase = newValue }
    }
    override func location(in view: UIView?) -> CGPoint { point }
}

private struct PageGridTestMarker: EnvironmentKey { static let defaultValue = "missing" }
private extension EnvironmentValues {
    var pageGridTestMarker: String {
        get { self[PageGridTestMarker.self] }
        set { self[PageGridTestMarker.self] = newValue }
    }
}
@MainActor private final class CardProbe {
    var values: [String: (marker: String, identity: UUID)] = [:]
}
private struct EnvironmentCard: View {
    let id: String
    let probe: CardProbe
    @Environment(\.pageGridTestMarker) private var marker
    @State private var identity = UUID()

    var body: some View {
        SimplePageCard(icon: { Image(systemName: "star") }, title: { Text(marker) })
            .task(id: marker) { await MainActor.run { probe.values[id] = (marker, identity) } }
    }
}

@MainActor private final class CardStateDriver {
    var update: ((String) -> Void)?
}

private struct CapturedStateGrid: View {
    let probe: CardProbe
    let driver: CardStateDriver
    @State private var marker = "first"

    var body: some View {
        SimplePageGrid(["a"], onReorder: { _, _ in true }) { id in
            EnvironmentCard(id: id, probe: probe).environment(\.pageGridTestMarker, marker)
        }
        .onAppear { driver.update = { marker = $0 } }
    }
}

@MainActor private final class CardHeightDriver {
    var update: ((CGFloat) -> Void)?
}

private struct ResizingCard: View {
    let id: String
    let driver: CardHeightDriver
    @State private var height: CGFloat = 108

    var body: some View {
        Color.blue.frame(height: id == "a" ? height : 108)
            .onAppear { if id == "a" { driver.update = { height = $0 } } }
    }
}
#endif
