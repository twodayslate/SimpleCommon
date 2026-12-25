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

    func testSwiftUIBackgroundCoversSafeAreaAndUpdatesWithConfiguration() async throws {
        func root(_ color: UIColor) -> some View {
            var configuration = SimplePageGridConfiguration()
            configuration.backgroundColor = color
            return SimplePageGrid(["a", "b"]) { Text($0) }
                .pageGridConfiguration(configuration)
        }

        let host = UIHostingController(rootView: root(.red))
        host.additionalSafeAreaInsets = UIEdgeInsets(top: 40, left: 32, bottom: 56, right: 48)
        host.view.backgroundColor = .magenta
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)

        for style in [UIUserInterfaceStyle.light, .dark] {
            host.overrideUserInterfaceStyle = style
            for color in [UIColor.red, .blue, .systemGroupedBackground] {
                host.rootView = root(color)
                host.view.layoutIfNeeded()
                await settle(grid)
                let frame = grid.convert(grid.bounds, to: host.view)
                let bounds = host.view.bounds
                XCTAssertEqual(frame.minX, bounds.minX, accuracy: 0.5)
                XCTAssertEqual(frame.minY, bounds.minY, accuracy: 0.5)
                XCTAssertEqual(frame.maxX, bounds.maxX, accuracy: 0.5)
                XCTAssertEqual(frame.maxY, bounds.maxY, accuracy: 0.5)
                let safeFrame = host.view.safeAreaLayoutGuide.layoutFrame
                let points = [CGPoint(x: bounds.midX, y: safeFrame.minY / 2),
                              CGPoint(x: safeFrame.minX / 2, y: bounds.midY),
                              CGPoint(x: (safeFrame.maxX + bounds.maxX) / 2, y: bounds.midY),
                              CGPoint(x: bounds.midX, y: (safeFrame.maxY + bounds.maxY) / 2)]
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                format.preferredRange = .standard
                let image = UIGraphicsImageRenderer(bounds: bounds, format: format).image { context in
                    host.view.layer.render(in: context.cgContext)
                }
                var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
                color.resolvedColor(with: host.traitCollection).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
                for point in points {
                    let sample = try XCTUnwrap(image.cgImage?.cropping(to: CGRect(origin: point, size: CGSize(width: 1, height: 1))))
                    var pixel = [UInt8](repeating: 0, count: 4)
                    let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8,
                                                         bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                    context.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                    XCTAssertEqual(CGFloat(pixel[0]) / 255, red, accuracy: 0.02, "Background at \(point)")
                    XCTAssertEqual(CGFloat(pixel[1]) / 255, green, accuracy: 0.02, "Background at \(point)")
                    XCTAssertEqual(CGFloat(pixel[2]) / 255, blue, accuracy: 0.02, "Background at \(point)")
                }
            }
        }
    }

    func testSwiftUIScrollViewportIncludesSafeAreasWithoutMovingRestingCards() async throws {
        let host = UIHostingController(rootView: SimplePageGrid((0..<40).map(String.init)) { _ in
            Color(uiColor: .green).frame(height: 120)
        })
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        let collection = grid.collectionView
        for insets in [UIEdgeInsets(top: 80, left: 32, bottom: 100, right: 48),
                       UIEdgeInsets(top: 40, left: 48, bottom: 60, right: 16)] {
            host.additionalSafeAreaInsets = insets
            host.view.layoutIfNeeded()
            await settle(grid)
            collection.setContentOffset(CGPoint(x: -collection.adjustedContentInset.left,
                                                y: -collection.adjustedContentInset.top), animated: false)
            await settle(grid)
            let frame = grid.convert(grid.bounds, to: host.view)
            let bounds = host.view.bounds
            let safeFrame = host.view.safeAreaLayoutGuide.layoutFrame
            XCTAssertEqual(frame.minX, bounds.minX, accuracy: 0.5)
            XCTAssertEqual(frame.maxX, bounds.maxX, accuracy: 0.5)
            XCTAssertEqual(frame.minY, bounds.minY, accuracy: 0.5)
            XCTAssertEqual(frame.maxY, bounds.maxY, accuracy: 0.5)
            let first = try XCTUnwrap(collection.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
            let firstFrame = collection.convert(first.frame, to: host.view)
            XCTAssertEqual(firstFrame.minY, safeFrame.minY + 16, accuracy: 0.5)
            XCTAssertEqual(firstFrame.minX, safeFrame.minX + 16, accuracy: 0.5)
            let second = try XCTUnwrap(collection.layoutAttributesForItem(at: IndexPath(item: 1, section: 0)))
            XCTAssertEqual(collection.convert(second.frame, to: host.view).maxX, safeFrame.maxX - 16, accuracy: 0.5)

            // Render cards inside both excluded edge strips, not just an extended background.
            for (item, y) in [(0, safeFrame.minY / 2), (16, (safeFrame.maxY + bounds.maxY) / 2)] {
                let path = IndexPath(item: item, section: 0)
                for _ in 0..<4 {
                    let attributes = try XCTUnwrap(collection.layoutAttributesForItem(at: path))
                    let offset = frame.minY + attributes.frame.minY - y + 20
                    collection.setContentOffset(CGPoint(x: -collection.adjustedContentInset.left, y: offset), animated: false)
                    await settle(grid)
                }
                let attributes = try XCTUnwrap(collection.layoutAttributesForItem(at: path))
                let card = collection.convert(attributes.frame, to: host.view)
                let point = CGPoint(x: card.midX, y: y)
                XCTAssertTrue(card.contains(point))
                try assertGreenPixel(in: host.view, at: point)
            }

            for _ in 0..<4 {
                let maximum = collection.contentSize.height - collection.bounds.height + collection.adjustedContentInset.bottom
                collection.setContentOffset(CGPoint(x: -collection.adjustedContentInset.left, y: maximum), animated: false)
                await settle(grid)
            }
            let last = try XCTUnwrap(collection.layoutAttributesForItem(at: IndexPath(item: 39, section: 0)))
            let lastFrame = collection.convert(last.frame, to: host.view)
            XCTAssertEqual(lastFrame.maxY, safeFrame.maxY - 16, accuracy: 0.5)
        }
    }

    func testSwiftUINavigationKeepsRestingCardsBelowItsBarWithAFullHeightViewport() async throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("NavigationStack requires iOS 16") }
        let host = UIHostingController(rootView: NavigationStack {
            SimplePageGrid((0..<40).map(String.init)) { Text($0) }
                .navigationTitle("Pages")
                .navigationBarTitleDisplayMode(.inline)
        })
        host.additionalSafeAreaInsets = UIEdgeInsets(top: 40, left: 32, bottom: 56, right: 48)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        await settle(grid)
        let viewport = grid.convert(grid.bounds, to: host.view)
        XCTAssertEqual(viewport.minY, host.view.bounds.minY, accuracy: 0.5)
        XCTAssertEqual(viewport.maxY, host.view.bounds.maxY, accuracy: 0.5)
        let first = try XCTUnwrap(grid.collectionView.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
        let card = grid.collectionView.convert(first.frame, to: host.view)
        func navigationController(in controller: UIViewController) -> UINavigationController? {
            if let navigation = controller as? UINavigationController { return navigation }
            return controller.children.compactMap { navigationController(in: $0) }.first
        }
        let navigation = try XCTUnwrap(navigationController(in: host))
        let content = try XCTUnwrap(navigation.topViewController?.view)
        let safeFrame = content.convert(content.safeAreaLayoutGuide.layoutFrame, to: host.view)
        XCTAssertGreaterThan(safeFrame.minY, host.view.safeAreaLayoutGuide.layoutFrame.minY)
        XCTAssertEqual(card.minY, safeFrame.minY + 16, accuracy: 0.5)
    }

    private func assertGreenPixel(in view: UIView, at point: CGPoint, file: StaticString = #filePath, line: UInt = #line) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { context in
            view.layer.render(in: context.cgContext)
        }
        let sample = try XCTUnwrap(image.cgImage?.cropping(to: CGRect(origin: point, size: CGSize(width: 1, height: 1))))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8,
                                             bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        XCTAssertEqual(pixel[0], 0, accuracy: 2, "Card at \(point)", file: file, line: line)
        XCTAssertEqual(pixel[1], 255, accuracy: 2, "Card at \(point)", file: file, line: line)
        XCTAssertEqual(pixel[2], 0, accuracy: 2, "Card at \(point)", file: file, line: line)
    }

    func testHorizontalSafeAreasUpdateInBothLayoutDirections() async throws {
        let grid = SimplePageGridView<String>()
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        grid.apply(["a", "b", "c", "d"])
        let window = window(for: grid)
        defer { window.isHidden = true }
        let controller = try XCTUnwrap(window.rootViewController)
        for direction in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            grid.semanticContentAttribute = direction
            for (left, right): (CGFloat, CGFloat) in [(40, 20), (12, 48), (0, 0)] {
                controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: left, bottom: 0, right: right)
                await settle(grid)
                let frames = try (0...1).map { item -> CGRect in
                    let cell = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: item, section: 0)))
                    return grid.convert(cell.bounds, from: cell)
                }
                XCTAssertEqual(try XCTUnwrap(frames.map(\.minX).min()), grid.safeAreaInsets.left + 16, accuracy: 0.5)
                XCTAssertEqual(try XCTUnwrap(frames.map(\.maxX).max()), grid.bounds.width - grid.safeAreaInsets.right - 16, accuracy: 0.5)
            }
        }
    }

    func testSafeAreasAndExplicitContentInsetsAreAppliedOnce() async throws {
        for behavior in [UIScrollView.ContentInsetAdjustmentBehavior.automatic, .always, .never] {
            let grid = SimplePageGridView<String>()
            grid.collectionView.contentInsetAdjustmentBehavior = behavior
            let insets = UIEdgeInsets(top: 8, left: 12, bottom: 10, right: 18)
            grid.collectionView.contentInset = insets
            grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
            grid.apply(["a", "b"])
            let window = window(for: grid)
            defer { window.isHidden = true }
            let controller = try XCTUnwrap(window.rootViewController)
            controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 40, bottom: 0, right: 20)
            await settle(grid)
            let frames = try (0...1).map { item -> CGRect in
                let cell = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: item, section: 0)))
                return grid.convert(cell.bounds, from: cell)
            }
            XCTAssertEqual(try XCTUnwrap(frames.map(\.minX).min()), grid.safeAreaInsets.left + insets.left + 16, accuracy: 0.5)
            XCTAssertEqual(try XCTUnwrap(frames.map(\.maxX).max()), grid.bounds.width - grid.safeAreaInsets.right - insets.right - 16, accuracy: 0.5)
            XCTAssertEqual(frames[0].minY, grid.safeAreaInsets.top + insets.top + 16, accuracy: 0.5)
        }
    }

    func testTallHorizontalOcclusionKeepsNarrowGridClearWhileScrolling() async throws {
        let grid = SimplePageGridView<String>()
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        grid.reservedRegionProvider = { view in [CGRect(x: 0, y: 300, width: view.bounds.width, height: 400)] }
        grid.apply((0..<12).map(String.init))
        let window = window(for: grid, size: CGSize(width: 320, height: 1000))
        defer { window.isHidden = true }
        await settle(grid)
        let fold = CGRect(x: 0, y: 300, width: grid.bounds.width, height: 400)
        for offset: CGFloat in [0, 120, 240, 360] {
            grid.collectionView.setContentOffset(CGPoint(x: -grid.collectionView.adjustedContentInset.left,
                                                        y: offset - grid.collectionView.adjustedContentInset.top), animated: false)
            await settle(grid)
            XCTAssertFalse(grid.collectionView.visibleCells.isEmpty)
            for cell in grid.collectionView.visibleCells {
                let frame = grid.convert(cell.bounds, from: cell)
                XCTAssertFalse(frame.intersects(fold), "Card \(cell.accessibilityLabel ?? "") overlaps occlusion at offset \(offset): \(frame)")
            }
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

    func testMinusRequiresEditingPermissionAndConfirmationWithoutStartingDrag() async throws {
        let grid = SimplePageGridView<String>()
        var removals: [String] = []
        grid.onRemove = { removals.append($0); return true }
        grid.canRemove = { $0 != "b" }
        grid.apply(["a", "b"], revision: "account")
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let first = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)) as? SimplePageGridCell)
        let second = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 1, section: 0)) as? SimplePageGridCell)
        XCTAssertTrue(first.removeButton.isHidden)
        XCTAssertFalse(grid.requestRemoval("a", revision: "account"))
        grid.setEditing(true)
        XCTAssertFalse(first.removeButton.isHidden)
        XCTAssertTrue(second.removeButton.isHidden)
        XCTAssertTrue(first.accessibilityCustomActions?.contains { $0.name == "Remove from Pages" } == true)
        let receiver = try XCTUnwrap(grid.collectionView.delegate as? SimplePageGridDelegate)
        let press = try XCTUnwrap(grid.collectionView.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first { $0.delegate === receiver })
        let point = first.convert(CGPoint(x: 8, y: 8), to: grid.collectionView)
        XCTAssertFalse(receiver.gestureRecognizer(press, shouldReceive: PageGridTestTouch(point: point)))
        first.removeButton.sendActions(for: .touchUpInside)
        XCTAssertTrue(window.rootViewController?.presentedViewController is UIAlertController)
        XCTAssertEqual(removals, [], "Tapping minus must wait for confirmation")
        XCTAssertEqual(grid.pages, ["a", "b"])
        grid.setEditing(false)
        XCTAssertTrue(first.removeButton.isHidden)
        XCTAssertFalse(grid.removePage("a", revision: "account"), "Done invalidates a pending confirmation")
        XCTAssertEqual(removals, [])
        first.prepareForReuse()
        XCTAssertTrue(first.removeButton.isHidden)
        XCTAssertNil(first.onRemove)
    }

    func testRemovalRevalidatesScopePermissionAndAppAcceptance() async {
        let grid = SimplePageGridView<String>()
        var calls = 0
        var accept = false
        grid.onRemove = { _ in calls += 1; return accept }
        grid.apply(["a", "b"], revision: "first")
        XCTAssertFalse(grid.removePage("a", revision: "first"))
        grid.setEditing(true)
        XCTAssertFalse(grid.removePage("a", revision: "old"))
        XCTAssertFalse(grid.removePage("missing", revision: "first"))
        grid.canRemove = { _ in false }
        XCTAssertFalse(grid.removePage("a", revision: "first"))
        XCTAssertEqual(calls, 0)
        grid.canRemove = { _ in true }
        XCTAssertFalse(grid.removePage("a", revision: "first"))
        XCTAssertEqual(grid.pages, ["a", "b"])
        accept = true
        XCTAssertTrue(grid.removePage("a", revision: "first"))
        XCTAssertEqual(grid.pages, ["b"])
        XCTAssertTrue(grid.isEditing)
        XCTAssertFalse(grid.removePage("a", revision: "first"))
        XCTAssertTrue(grid.removePage("b", revision: "first"))
        XCTAssertFalse(grid.isEditing)
        XCTAssertEqual(calls, 3)
        await settle(grid)
    }

    func testRemovalDoesNotOverwriteSynchronousScopeChange() async {
        let grid = SimplePageGridView<String>()
        grid.apply(["a", "b"], revision: "first")
        grid.setEditing(true)
        grid.onRemove = { _ in
            grid.apply(["a", "c"], revision: "second")
            return true
        }
        XCTAssertTrue(grid.removePage("a", revision: "first"))
        XCTAssertEqual(grid.pages, ["a", "c"])
        XCTAssertFalse(grid.isEditing)
        await settle(grid)
    }

    func testLayoutBindingRemovalHidesOnlyGridCardAndCanBeDisabled() async throws {
        var layout = SimplePageLayout(tabOrder: ["a", "b"], visibleTabs: ["a", "b"], gridPages: ["a", "b"])
        let binding = Binding(get: { layout }, set: { layout = $0 })
        func root(_ disabled: Bool) -> some View {
            SimplePageGrid(layout: binding) { Text($0) }.pageRemovalDisabled { _ in disabled }
        }
        let host = UIHostingController(rootView: root(true))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        await settle(grid)
        grid.setEditing(true)
        XCTAssertFalse(grid.removePage("a", revision: nil))
        host.rootView = root(false)
        await settle(grid)
        XCTAssertTrue(grid.removePage("a", revision: nil))
        XCTAssertEqual(layout.gridPages, ["b"])
        XCTAssertEqual(layout.tabOrder, ["a", "b"])
        XCTAssertEqual(layout.visibleTabs, ["a", "b"])
        XCTAssertEqual(grid.pages, ["b"])
        await settle(grid)
    }

    func testEditingGatesDraggingSelectionAndWiggleWithoutChangingOrder() async throws {
        let grid = SimplePageGridView<String>()
        grid.configuration.groupsCardAccessibility = false
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        var selections: [String] = []
        grid.onSelect = { selections.append($0) }
        grid.apply(["a", "b"])
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let collection = grid.collectionView
        let receiver = try XCTUnwrap(collection.delegate as? SimplePageGridDelegate)
        let press = try XCTUnwrap(collection.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first { $0.delegate === receiver })
        let path = IndexPath(item: 0, section: 0)
        let cell = try XCTUnwrap(collection.cellForItem(at: path) as? SimplePageGridCell)
        let touch = PageGridTestTouch(point: cell.center)
        XCTAssertFalse(press.isEnabled, "Normal scrolling must have no reorder recognizer competing for touches")
        XCTAssertFalse(receiver.gestureRecognizer(press, shouldReceive: touch))
        receiver.collectionView(collection, didSelectItemAt: path)
        XCTAssertEqual(selections, ["a"])
        XCTAssertFalse(cell.isAccessibilityElement)
        XCTAssertNil(cell.layer.animation(forKey: "pages.wiggle"))
        XCTAssertTrue(grid.reorderContext(for: "a").beginEditing())
        XCTAssertTrue(grid.isEditing)
        XCTAssertTrue(press.isEnabled)
        XCTAssertTrue(receiver.gestureRecognizer(press, shouldReceive: touch))
        XCTAssertTrue(cell.isAccessibilityElement)
        XCTAssertTrue(cell.contentView.accessibilityElementsHidden)
        XCTAssertEqual(cell.layer.animation(forKey: "pages.wiggle") != nil, !UIAccessibility.isReduceMotionEnabled)
        receiver.collectionView(collection, didSelectItemAt: path)
        XCTAssertEqual(selections, ["a"], "Editing must not open a page")
        grid.setEditing(false)
        XCTAssertFalse(press.isEnabled)
        XCTAssertNil(cell.layer.animation(forKey: "pages.wiggle"))
        XCTAssertFalse(cell.isAccessibilityElement)
        XCTAssertEqual(grid.pages, ["a", "b"])
        receiver.collectionView(collection, didSelectItemAt: path)
        XCTAssertEqual(selections, ["a", "a"])
        cell.updateEditing(true, wiggling: true)
        cell.prepareForReuse()
        XCTAssertNil(cell.layer.animation(forKey: "pages.wiggle"), "Reused cards must stop wiggling")
    }

    func testEditMenuContextRejectsStaleScopeRemovedPagesAndRevokedPermission() async throws {
        let grid = SimplePageGridView<String>()
        grid.apply(["a", "b"], revision: "first")
        let old = grid.reorderContext(for: "a")
        grid.apply(["a", "b"], revision: "second")
        XCTAssertFalse(old.beginEditing())
        let current = grid.reorderContext(for: "a")
        XCTAssertTrue(current.beginEditing())
        grid.apply(["a", "b"], revision: "third")
        XCTAssertFalse(grid.isEditing, "Switching scope must end editing")
        XCTAssertFalse(current.beginEditing())
        let removed = grid.reorderContext(for: "a")
        grid.apply(["b"], revision: "third")
        XCTAssertFalse(removed.beginEditing())
        let locked = grid.reorderContext(for: "b")
        grid.canReorder = { _ in false }
        XCTAssertFalse(locked.beginEditing())
        grid.canReorder = { _ in true }
        grid.configuration.allowsReordering = false
        XCTAssertFalse(locked.beginEditing())
        XCTAssertFalse(grid.isEditing)
        await settle(grid)
        XCTAssertFalse(locked.canEdit)
    }

    func testEditingMovementKeepsInitialCardWhenRecognitionBeginsAcrossFold() async throws {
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
        grid.setEditing(true)
        let collection = grid.collectionView
        let first = IndexPath(item: 0, section: 0)
        let target = IndexPath(item: 1, section: 0)
        let destination = try XCTUnwrap(collection.layoutAttributesForItem(at: target)).center
        let cell = try XCTUnwrap(collection.cellForItem(at: first) as? SimplePageGridCell)
        let handlePoint = cell.center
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

    func testNativeDragRefreshesBoundaryActionsOnMovedCell() async throws {
        let grid = SimplePageGridView<String>()
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        grid.pageAccessibilityIdentifier = { $0 }
        grid.onReorder = { _, _ in true }
        grid.apply(["a", "b", "c", "d"])
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        grid.setEditing(true)
        let collection = grid.collectionView
        let source = try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 3, section: 0)) as? SimplePageGridCell)
        let destination = try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 0, section: 0)))
        let point = source.center
        let receiver = try XCTUnwrap(collection.delegate as? SimplePageGridDelegate)
        let press = try XCTUnwrap(collection.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first { $0.delegate === receiver })
        XCTAssertEqual(press.delegate?.gestureRecognizer?(press, shouldReceive: PageGridTestTouch(point: point)), true)
        let drag = PageGridTestPress()
        drag.point = point; drag.phase = .began
        receiver.handleMove(drag)
        drag.point = CGPoint(x: destination.center.x + point.x - source.center.x,
                             y: destination.center.y + point.y - source.center.y)
        drag.phase = .changed
        receiver.handleMove(drag)
        await settle(grid)
        drag.phase = .ended
        receiver.handleMove(drag)
        await settle(grid)
        XCTAssertEqual(grid.pages, ["d", "a", "b", "c"])
        let moved = try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 0, section: 0)))
        XCTAssertEqual(moved.accessibilityIdentifier, "d")
        XCTAssertEqual(moved.accessibilityCustomActions?.map(\.name), [grid.configuration.moveLaterLabel])
        let action = try XCTUnwrap(moved.accessibilityCustomActions?.first)
        XCTAssertTrue(action.actionHandler?(action) ?? false)
        await settle(grid)
        XCTAssertEqual(grid.pages, ["a", "d", "b", "c"])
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

    func testOldAccessibilityActionRejectsNewScopeWithSamePages() async throws {
        let grid = SimplePageGridView<String>()
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        grid.apply(["a", "b"], revision: "pairing-one")
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let cell = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)))
        let oldAction = try XCTUnwrap(cell.accessibilityCustomActions?.first)
        var newScopeCommits = 0
        grid.onReorder = { _, _ in newScopeCommits += 1; return true }
        grid.apply(["a", "b"], revision: "pairing-two")
        await settle(grid)
        let accepted = oldAction.actionHandler?(oldAction) ?? false
        XCTAssertFalse(accepted)
        XCTAssertEqual(newScopeCommits, 0)
        XCTAssertEqual(grid.pages, ["a", "b"])
    }

    func testOldNativeAccessibilityActionRejectsDisabledReordering() async throws {
        let grid = SimplePageGridView<String>()
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        grid.apply(["a", "b"])
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let cell = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)))
        let oldAction = try XCTUnwrap(cell.accessibilityCustomActions?.first)
        var commits = 0
        grid.onReorder = { _, _ in commits += 1; return true }
        grid.configuration.allowsReordering = false
        await settle(grid)
        let accepted = oldAction.actionHandler?(oldAction) ?? false
        XCTAssertFalse(accepted)
        XCTAssertEqual(commits, 0)
    }

    func testAccessibilityActionRemainsUsableAfterSameScopeContentRefresh() async throws {
        let grid = SimplePageGridView<String>()
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        grid.apply(["a", "b"], revision: "pairing-one")
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let cell = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)))
        let action = try XCTUnwrap(cell.accessibilityCustomActions?.first)
        var commits = 0
        grid.onReorder = { _, _ in commits += 1; return true }
        grid.apply(["a", "b"], revision: "pairing-one")
        await settle(grid)
        XCTAssertTrue(action.actionHandler?(action) ?? false)
        XCTAssertEqual(commits, 1)
        XCTAssertEqual(grid.pages, ["b", "a"])
    }

    func testScopeChangeDuringEditingDragRestoresLatestOrder() async throws {
        let grid = SimplePageGridView<String>()
        grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
        grid.apply(["a", "b"], revision: "first")
        var commits = 0
        grid.onReorder = { _, _ in commits += 1; return true }
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        grid.setEditing(true)
        let collection = grid.collectionView
        let receiver = try XCTUnwrap(collection.delegate as? SimplePageGridDelegate)
        let press = try XCTUnwrap(collection.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first { $0.delegate === receiver })
        let cell = try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 0, section: 0)) as? SimplePageGridCell)
        let point = cell.center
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

    func testEditingDragRechecksGlobalAndPerPagePermissionAtCommit() async throws {
        for revokedPermission in ["grid", "dragged-card", "other-card"] {
            let grid = SimplePageGridView<String>()
            grid.configureCell = { cell, id in cell.contentConfiguration = SimplePageCardContentConfiguration(title: id) }
            var lockedPage: String?
            grid.canReorder = { $0 != lockedPage }
            var proposals: [[String]] = []
            grid.onReorder = { initial, proposed in
                XCTAssertEqual(initial, ["a", "b"])
                proposals.append(proposed)
                return true
            }
            grid.apply(["a", "b"])
            let window = window(for: grid)
            defer { window.isHidden = true }
            await settle(grid)
            grid.setEditing(true)
            let collection = grid.collectionView
            let receiver = try XCTUnwrap(collection.delegate as? SimplePageGridDelegate)
            let press = try XCTUnwrap(collection.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first { $0.delegate === receiver })
            let cell = try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 0, section: 0)) as? SimplePageGridCell)
            let point = cell.center
            XCTAssertTrue(receiver.gestureRecognizer(press, shouldReceive: PageGridTestTouch(point: point)))
            let probe = PageGridTestPress()
            probe.point = point; probe.phase = .began
            receiver.handleMove(probe)
            let target = try XCTUnwrap(collection.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))).center
            probe.point.x += target.x - cell.center.x
            probe.phase = .changed
            receiver.handleMove(probe)

            if revokedPermission == "grid" { grid.configuration.allowsReordering = false }
            else {
                lockedPage = revokedPermission == "dragged-card" ? "a" : "b"
                grid.refresh()
            }
            await settle(grid)
            probe.phase = .ended
            receiver.handleMove(probe)
            await settle(grid)
            let allowed = revokedPermission == "other-card"
            XCTAssertEqual(proposals, allowed ? [["b", "a"]] : [], revokedPermission)
            XCTAssertEqual(grid.pages, allowed ? ["b", "a"] : ["a", "b"], revokedPermission)
            XCTAssertEqual(collection.cellForItem(at: IndexPath(item: 0, section: 0))?.accessibilityLabel,
                           allowed ? "b" : "a", revokedPermission)
        }
    }

    func testSwiftUICardsInheritEnvironmentAndRetainStateOnContentRefresh() async throws {
        let probe = CardProbe()
        func root(_ marker: String) -> some View {
            SimplePageGrid(["a", "b"]) { id in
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
        XCTAssertFalse(grid.configuration.allowsReordering)
        XCTAssertFalse(grid.collectionView.allowsSelection)
        XCTAssertFalse(cell.isAccessibilityElement)
        XCTAssertFalse(cell.contentView.accessibilityElementsHidden)
        XCTAssertFalse(grid.isEditing)
        XCTAssertTrue(cell.accessibilityCustomActions?.isEmpty ?? true)
    }

    func testSwiftUICardsShareCurrentReorderActionsAndRejectOldScope() async throws {
        let probe = CardProbe()
        var pages = ["a", "b", "c"]
        func root(_ scope: String, enabled: Bool = true, grouped: Bool = false) -> some View {
            var configuration = SimplePageGridConfiguration()
            configuration.allowsReordering = enabled
            configuration.moveEarlierLabel = "Earlier"
            configuration.moveLaterLabel = "Later"
            return SimplePageGrid(Binding(get: { pages }, set: { pages = $0 })) {
                EnvironmentCard(id: $0, probe: probe)
            }
            .pageGridConfiguration(configuration)
            .pageGridRevision(scope)
            .pageReorderDisabled { $0 == "b" }
            .onSelect(perform: grouped ? { _ in } : nil)
            .environment(\.pageGridTestMarker, scope)
        }
        let host = UIHostingController(rootView: root("one"))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        await settle(grid)
        let a = try XCTUnwrap(probe.contexts["a"])
        let b = try XCTUnwrap(probe.contexts["b"])
        let identity = try XCTUnwrap(probe.values["a"]?.identity)
        XCTAssertEqual(a.actions.map(\.title), ["Later"])
        XCTAssertTrue(b.actions.isEmpty)
        XCTAssertFalse(b.perform(.later))
        XCTAssertTrue(a.perform(.later))
        await settle(grid)
        XCTAssertEqual(pages, ["b", "a", "c"])
        XCTAssertEqual(a.actions.map(\.title), ["Earlier", "Later"])
        XCTAssertTrue(a.perform(.earlier))
        await settle(grid)
        XCTAssertEqual(pages, ["a", "b", "c"])
        XCTAssertTrue(grid.reorderContext(for: "a") === a)

        host.rootView = root("two")
        await settle(grid)
        XCTAssertFalse(a.perform(.later))
        let current = try XCTUnwrap(probe.contexts["a"])
        XCTAssertFalse(current === a)
        XCTAssertEqual(probe.values["a"]?.identity, identity)
        XCTAssertTrue(current.perform(.later))
        await settle(grid)

        host.rootView = root("two", enabled: false)
        await settle(grid)
        XCTAssertTrue(current.actions.isEmpty)
        XCTAssertFalse(current.perform(.earlier))
        XCTAssertEqual(pages, ["b", "a", "c"])
        host.rootView = root("two", grouped: true)
        await settle(grid)
        XCTAssertTrue(current.actions.isEmpty, "Grouped cards use native cell actions instead of duplicating them on SwiftUI content")
        XCTAssertFalse(try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 1, section: 0))).accessibilityCustomActions?.isEmpty ?? true)
        XCTAssertEqual(probe.values["a"]?.identity, identity)
    }

    func testSwiftUIReorderFallbackFollowsEachCardsOptInAndScope() async throws {
        guard #available(iOS 16.0, macCatalyst 16.0, *) else { throw XCTSkip("Direct SwiftUI actions require iOS 16") }
        var pages = ["a", "b", "c"]
        func root(_ directActions: Bool, scope: String) -> some View {
            SimplePageGrid(Binding(get: { pages }, set: { pages = $0 })) { page in
                if page == "a" && directActions {
                    SimplePageGridButton(page, systemImage: "star", action: {})
                        .pageGridReorderActions()
                } else if page == "c" {
                    NavigationLink(destination: Text(page)) { Text(page) }
                } else {
                    Button(page, action: {})
                }
            }
            .pageGridRevision(scope)
        }
        let host = UIHostingController(rootView: root(true, scope: "one"))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        for (directActions, scope) in [(true, "one"), (false, "one"), (true, "one"),
                                       (true, "two"), (false, "two"), (true, "two")] {
            host.rootView = root(directActions, scope: scope)
            // Preference delivery and adoption each schedule work asynchronously.
            // Wait for this scope's complete state rather than a fixed layout delay.
            let deadline = ProcessInfo.processInfo.systemUptime + 5
            var actionsInstalled = false
            repeat {
                host.view.layoutIfNeeded()
                grid.setNeedsLayout(); grid.layoutIfNeeded(); grid.collectionView.layoutIfNeeded()
                actionsInstalled = pages.enumerated().allSatisfy { index, page in
                    let direct = page == "a" && directActions
                    let context = grid.reorderContext(for: page)
                    guard context.revision == AnyHashable(scope),
                          context.usesSwiftUIReorderActions == direct,
                          let cell = grid.collectionView.cellForItem(at: IndexPath(item: index, section: 0)) else {
                        return false
                    }
                    return (cell.accessibilityCustomActions?.isEmpty ?? true) == direct
                }
                if actionsInstalled { break }
                try await Task.sleep(nanoseconds: 20_000_000)
            } while ProcessInfo.processInfo.systemUptime < deadline
            XCTAssertTrue(actionsInstalled, "Timed out waiting for reorder actions: direct=\(directActions) scope=\(scope)")
            for (index, page) in pages.enumerated() {
                let direct = page == "a" && directActions
                let cell = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: index, section: 0)))
                XCTAssertEqual(grid.reorderContext(for: page).usesSwiftUIReorderActions, direct, "\(page) direct=\(directActions) scope=\(scope)")
                XCTAssertEqual(cell.accessibilityCustomActions?.isEmpty ?? true, direct,
                               "Only the opted-in card should suppress inherited actions")
            }
        }
        let cell = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 1, section: 0)))
        let earlier = try XCTUnwrap(cell.accessibilityCustomActions?.first)
        XCTAssertTrue(earlier.actionHandler?(earlier) ?? false)
        XCTAssertEqual(pages, ["b", "a", "c"], "A plain Button must retain a working inherited move action")
    }

    func testOverlappingAnimatedSnapshotsInvalidateRemovedReorderContexts() async throws {
        var configuration = SimplePageGridConfiguration()
        configuration.groupsCardAccessibility = false
        let grid = SimplePageGridView<String>(configuration: configuration)
        grid.apply(["a", "b"], revision: "one")
        grid.onReorder = { _, _ in true }
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let old = grid.reorderContext(for: "a")
        let cell = try XCTUnwrap(grid.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)))
        let oldNativeAction = try XCTUnwrap(cell.accessibilityCustomActions?.first)
        grid.apply(["b"], revision: "one", animatingDifferences: true)
        grid.apply(["a", "b"], revision: "one", animatingDifferences: true)
        XCTAssertFalse(grid.reorderContext(for: "a") === old)
        XCTAssertFalse(old.perform(.later), "Removal must invalidate actions before snapshot completion")
        XCTAssertFalse(oldNativeAction.actionHandler?(oldNativeAction) ?? true)
        try await Task.sleep(nanoseconds: 600_000_000)
        await settle(grid)
        XCTAssertFalse(old.perform(.later))
        XCTAssertFalse(oldNativeAction.actionHandler?(oldNativeAction) ?? true)
        XCTAssertEqual(grid.pages, ["a", "b"])
    }

    func testOverlappingScopeChangesInvalidateOriginalReorderContext() async throws {
        let grid = SimplePageGridView<String>()
        grid.apply(["a", "b"], revision: "one")
        grid.onReorder = { _, _ in true }
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let old = grid.reorderContext(for: "a")
        grid.apply(["a", "b"], revision: "two", animatingDifferences: true)
        grid.apply(["a", "b"], revision: "one", animatingDifferences: true)
        XCTAssertFalse(grid.reorderContext(for: "a") === old)
        XCTAssertFalse(old.perform(.later), "Returning to a revision must not reactivate its old context")
        XCTAssertEqual(grid.pages, ["a", "b"])
    }

    func testSwiftUIReorderContextRejectsCallbackAndRemovedCard() async throws {
        var configuration = SimplePageGridConfiguration()
        configuration.groupsCardAccessibility = false
        let grid = SimplePageGridView<String>(configuration: configuration)
        grid.apply(["a", "b"])
        grid.onReorder = { _, _ in false }
        let window = window(for: grid)
        defer { window.isHidden = true }
        await settle(grid)
        let context = grid.reorderContext(for: "a")
        XCTAssertFalse(context.perform(.later))
        XCTAssertEqual(grid.pages, ["a", "b"])
        grid.apply(["b"])
        await settle(grid)
        XCTAssertTrue(context.actions.isEmpty)
        grid.onReorder = { _, _ in XCTFail("An invalidated context must not commit"); return true }
        grid.apply(["a", "b"])
        await settle(grid)
        XCTAssertFalse(context.perform(.later))
        XCTAssertFalse(grid.reorderContext(for: "a") === context)
    }

    func testSwiftUIReorderModifierCanBeRemovedWithoutResettingCardState() async throws {
        let probe = CardProbe()
        var pages = ["a", "b"]
        var accept = false
        var proposals: [[String]] = []
        let commit: ([String], [String]) -> Bool = { initial, proposed in
            XCTAssertEqual(initial, pages)
            proposals.append(proposed)
            if accept { pages = proposed }
            return accept
        }
        func root(_ action: (([String], [String]) -> Bool)?) -> some View {
            SimplePageGrid(pages) { EnvironmentCard(id: $0, probe: probe) }
                .onReorder(perform: action)
        }
        let host = UIHostingController(rootView: root(nil))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        await settle(grid)
        let original = try XCTUnwrap(probe.values["a"]?.identity)
        let collection = grid.collectionView
        let receiver = try XCTUnwrap(collection.delegate as? SimplePageGridDelegate)
        let press = try XCTUnwrap(collection.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first { $0.delegate === receiver })
        func firstCell() throws -> SimplePageGridCell {
            try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 0, section: 0)) as? SimplePageGridCell)
        }
        let disabledCell = try firstCell()
        XCTAssertFalse(press.isEnabled)
        XCTAssertTrue(disabledCell.accessibilityCustomActions?.isEmpty ?? true)
        XCTAssertEqual(press.delegate?.gestureRecognizer?(press, shouldReceive: PageGridTestTouch(point: disabledCell.center)), false)

        host.rootView = root(commit)
        await settle(grid)
        let enabledCell = try firstCell()
        XCTAssertTrue(grid.reorderContext(for: "a").canEdit)
        XCTAssertFalse(press.isEnabled, "Reordering permission alone must not intercept scrolling")
        XCTAssertTrue(enabledCell.accessibilityCustomActions?.isEmpty ?? true, "Ungrouped containers must not duplicate hosted controls' actions")
        let context = grid.reorderContext(for: "a")
        XCTAssertEqual(context.actions.map(\.direction), [.later])
        XCTAssertFalse(context.perform(.later))
        XCTAssertEqual(grid.pages, ["a", "b"])
        accept = true
        XCTAssertTrue(context.perform(.later))
        await settle(grid)
        XCTAssertEqual(grid.pages, ["b", "a"])
        XCTAssertEqual(proposals, [["b", "a"], ["b", "a"]])

        grid.setEditing(true)
        await settle(grid)
        XCTAssertEqual(probe.values["a"]?.identity, original)
        host.rootView = root(nil)
        await settle(grid)
        XCTAssertFalse(grid.isEditing)
        XCTAssertFalse(press.isEnabled)
        XCTAssertTrue(try firstCell().accessibilityCustomActions?.isEmpty ?? true)
        XCTAssertFalse(context.perform(.later))
        XCTAssertEqual(proposals.count, 2)
        XCTAssertEqual(probe.values["a"]?.identity, original)
        XCTAssertTrue(descendants(host.view).contains { $0 === grid })
    }

    func testSwiftUIBindingReordersRejectsStaleDataAndAllowsOverride() async throws {
        var pages = ["a", "b"]
        let binding = Binding(get: { pages }, set: { pages = $0 })
        func root() -> SimplePageGrid<String, Text> {
            SimplePageGrid(binding) { Text($0) }
        }
        let host = UIHostingController(rootView: root())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        await settle(grid)
        func firstMove() throws -> () -> Bool {
            let context = grid.reorderContext(for: try XCTUnwrap(grid.pages.first))
            XCTAssertEqual(context.actions.map(\.direction), [.later])
            return { context.perform(.later) }
        }
        let staleAction = try firstMove()
        pages = ["a", "b", "c"]
        XCTAssertFalse(staleAction())
        XCTAssertEqual(pages, ["a", "b", "c"])

        host.rootView = root()
        await settle(grid)
        let action = try firstMove()
        XCTAssertTrue(action())
        XCTAssertEqual(pages, ["b", "a", "c"])
        XCTAssertEqual(grid.pages, pages)

        host.rootView = root().onReorder(perform: nil)
        await settle(grid)
        XCTAssertFalse(grid.configuration.allowsReordering)
        XCTAssertFalse(action())

        var proposedOrder: [String]?
        host.rootView = root().onReorder { _, proposed in proposedOrder = proposed; return false }
        await settle(grid)
        let overrideAction = try firstMove()
        XCTAssertFalse(overrideAction())
        XCTAssertEqual(proposedOrder, ["a", "b", "c"])
        XCTAssertEqual(pages, ["b", "a", "c"])
    }

    func testLayoutBackedGridCommitsAvailableSubsetAndRetainsLatestTabEdits() async throws {
        var layout = SimplePageLayout(tabOrder: ["a", "offline", "b", "pages"],
                                      visibleTabs: ["a", "pages"], gridPages: ["a", "offline", "b"],
                                      navigationPages: ["pages"])
        let available: Set<String> = ["a", "b", "pages"]
        let binding = Binding(get: { layout }, set: { layout = $0 })
        func root() -> SimplePageGrid<String, Text> {
            SimplePageGrid(layout: binding, availablePages: available) { Text($0) }
        }
        let host = UIHostingController(rootView: root())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        await settle(grid)
        XCTAssertEqual(grid.pages, ["a", "b"])
        layout.setTabVisible(true, for: "b")
        XCTAssertTrue(grid.onReorder(["a", "b"], ["b", "a"]))
        XCTAssertEqual(layout.gridPages, ["b", "offline", "a"])
        XCTAssertTrue(layout.isTabVisible("b"))
        XCTAssertEqual(layout.tabOrder, ["a", "offline", "b", "pages"])
        XCTAssertFalse(grid.onReorder(["a", "b"], ["b", "a"]))

        host.rootView = root().onReorder(perform: nil)
        await settle(grid)
        XCTAssertFalse(grid.configuration.allowsReordering)
        var overrideCalled = false
        host.rootView = root().onReorder { _, _ in overrideCalled = true; return false }
        await settle(grid)
        XCTAssertFalse(grid.onReorder(["b", "a"], ["a", "b"]))
        XCTAssertTrue(overrideCalled)
        XCTAssertEqual(layout.gridPages, ["b", "offline", "a"])
    }

    func testSwiftUIModifiersRespectDisabledStateAndPerPageMoveVeto() async throws {
        var selections: [String] = []
        var commits = 0
        func root(disabled: Bool, revision: String) -> some View {
            SimplePageGrid(["a", "b"]) { id in
                SimplePageGridButton(id, systemImage: "star") { selections.append("button-\(id)") }
            }
                .onReorder { _, _ in commits += 1; return true }
                .onSelect { selections.append($0) }
                .pageAccessibilityLabel { "Page \($0)" }
                .pageAccessibilityIdentifier { "page-\($0)" }
                .pageReorderDisabled { $0 == "b" }
                .pageGridRevision(revision)
                .disabled(disabled)
                .environment(\.layoutDirection, .rightToLeft)
        }
        let host = UIHostingController(rootView: root(disabled: false, revision: "first"))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        await settle(grid)
        let firstPath = IndexPath(item: 0, section: 0)
        let secondPath = IndexPath(item: 1, section: 0)
        let first = try XCTUnwrap(grid.collectionView.cellForItem(at: firstPath) as? SimplePageGridCell)
        let second = try XCTUnwrap(grid.collectionView.cellForItem(at: secondPath) as? SimplePageGridCell)
        XCTAssertEqual(grid.effectiveUserInterfaceLayoutDirection, .rightToLeft)
        XCTAssertGreaterThan(first.frame.minX, second.frame.minX)
        XCTAssertTrue(first.isAccessibilityElement)
        XCTAssertEqual(first.accessibilityLabel, "Page a")
        XCTAssertEqual(first.accessibilityIdentifier, "page-a")
        XCTAssertFalse(grid.isEditing)
        XCTAssertTrue(grid.reorderContext(for: "a").canEdit)
        XCTAssertFalse(grid.reorderContext(for: "b").canEdit)
        XCTAssertTrue(second.accessibilityCustomActions?.isEmpty ?? true)
        grid.collectionView.delegate?.collectionView?(grid.collectionView, didSelectItemAt: firstPath)
        XCTAssertEqual(selections, ["a"])

        // Disabling while a native drag is active must also reject its pending commit.
        let collection = grid.collectionView
        let receiver = try XCTUnwrap(collection.delegate as? SimplePageGridDelegate)
        let press = try XCTUnwrap(collection.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first { $0.delegate === receiver })
        XCTAssertFalse(press.isEnabled)
        grid.setEditing(true)
        XCTAssertTrue(press.isEnabled)
        XCTAssertFalse(receiver.gestureRecognizer(press, shouldReceive: PageGridTestTouch(point: second.center)))
        let point = first.center
        XCTAssertEqual(press.delegate?.gestureRecognizer?(press, shouldReceive: PageGridTestTouch(point: point)), true)
        let drag = PageGridTestPress()
        drag.point = point; drag.phase = .began
        receiver.handleMove(drag)
        drag.point.x += second.center.x - first.center.x; drag.phase = .changed
        receiver.handleMove(drag)
        host.rootView = root(disabled: true, revision: "first")
        await settle(grid)
        drag.phase = .ended
        receiver.handleMove(drag)
        await settle(grid)
        XCTAssertEqual(commits, 0)
        XCTAssertEqual(grid.pages, ["a", "b"])
        XCTAssertFalse(grid.collectionView.allowsSelection)
        XCTAssertFalse(grid.configuration.allowsReordering)
        grid.collectionView.delegate?.collectionView?(grid.collectionView, didSelectItemAt: firstPath)
        XCTAssertEqual(selections, ["a"])
        let disabledCell = try XCTUnwrap(grid.collectionView.cellForItem(at: firstPath))
        XCTAssertTrue(disabledCell.accessibilityTraits.contains(.notEnabled))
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
        let host = UIHostingController(rootView: SimplePageGrid(["a", "b", "c", "d"]) { id in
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

    func testTallSwiftUICardCanScrollThroughHorizontalFold() async throws {
        let host = UIHostingController(rootView: SimplePageGrid(["a"]) { _ in
            Color.blue.frame(height: 1000)
        }.pageGridReservedRegions { view in
            [CGRect(x: 0, y: 280, width: view.bounds.width, height: 40)]
        })
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let grid = try XCTUnwrap(descendants(host.view).compactMap { $0 as? SimplePageGridView<String> }.first)
        await settle(grid)
        let collection = grid.collectionView
        let path = IndexPath(item: 0, section: 0)
        XCTAssertEqual(try XCTUnwrap(collection.layoutAttributesForItem(at: path)).frame.height, 1000, accuracy: 0.5)
        let minimum = -collection.adjustedContentInset.top
        let maximum = max(minimum, collection.contentSize.height - collection.bounds.height + collection.adjustedContentInset.bottom)
        let samples: Set<CGFloat> = [0, 250, 500, 750, 999]
        var reached: Set<CGFloat> = []
        let fold = CGRect(x: 0, y: 280, width: grid.bounds.width, height: 40)
        for offset in Array(stride(from: minimum, through: maximum, by: 4)) + [maximum] {
            collection.setContentOffset(CGPoint(x: -collection.adjustedContentInset.left, y: offset), animated: false)
            collection.layoutIfNeeded()
            let frame = try XCTUnwrap(collection.layoutAttributesForItem(at: path)).frame
            for sample in samples {
                let point = grid.convert(CGPoint(x: frame.midX, y: frame.minY + sample), from: collection)
                if grid.bounds.inset(by: grid.safeAreaInsets).contains(point), !fold.contains(point) { reached.insert(sample) }
            }
        }
        XCTAssertEqual(reached, samples)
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
    var contexts: [String: SimplePageReorderContext] = [:]
}
private struct EnvironmentCard: View {
    let id: String
    let probe: CardProbe
    @Environment(\.pageGridTestMarker) private var marker
    @Environment(\.simplePageReorderContext) private var reorderContext
    @State private var identity = UUID()

    var body: some View {
        SimplePageGridButton(action: {}, icon: { Image(systemName: "star") }, title: { Text(marker) })
            .task(id: marker) {
                await MainActor.run {
                    probe.values[id] = (marker, identity)
                    probe.contexts[id] = reorderContext
                }
            }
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
        SimplePageGrid(["a"]) { id in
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
        SimplePageGridButton(action: {}) {
            Color.blue.frame(height: id == "a" ? height : 108)
        }
            .onAppear { if id == "a" { driver.update = { height = $0 } } }
    }
}
#endif
