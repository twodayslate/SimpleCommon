#if canImport(UIKit) && !os(tvOS) && !os(watchOS)
import SwiftUI
import UIKit

/// A SwiftUI interface to ``SimplePageGridView``. Cards inherit the complete SwiftUI
/// environment, including app-defined values and observable models. Durable card state
/// should live in the app's model because collection cells are reused while scrolling.
@MainActor public struct SimplePageGrid<ID: Hashable, Card: View>: UIViewControllerRepresentable {
    private let pages: [ID]
    private let revision: AnyHashable?
    private let configuration: SimplePageGridConfiguration
    private let label: (ID) -> String
    private let identifier: (ID) -> String?
    private let select: (ID) -> Void
    private let reorder: ([ID], [ID]) -> Bool
    private let menu: (ID) -> UIMenu?
    private let reorderable: (ID) -> Bool
    private let accessibilityActions: (ID) -> [UIAccessibilityCustomAction]
    private let reservedRegions: ((UIView) -> [CGRect])?
    private let card: (ID) -> Card

    public init(
        _ pages: [ID], revision: AnyHashable? = nil,
        configuration: SimplePageGridConfiguration = .init(),
        accessibilityLabel: @escaping (ID) -> String = { String(describing: $0) },
        accessibilityIdentifier: @escaping (ID) -> String? = { _ in nil },
        onSelect: @escaping (ID) -> Void = { _ in },
        onReorder: @escaping ([ID], [ID]) -> Bool,
        contextMenu: @escaping (ID) -> UIMenu? = { _ in nil },
        canReorder: @escaping (ID) -> Bool = { _ in true },
        additionalAccessibilityActions: @escaping (ID) -> [UIAccessibilityCustomAction] = { _ in [] },
        reservedRegions: ((UIView) -> [CGRect])? = nil,
        @ViewBuilder card: @escaping (ID) -> Card
    ) {
        self.pages = pages; self.revision = revision; self.configuration = configuration
        label = accessibilityLabel; identifier = accessibilityIdentifier
        select = onSelect; reorder = onReorder; menu = contextMenu; reorderable = canReorder
        accessibilityActions = additionalAccessibilityActions; self.reservedRegions = reservedRegions
        self.card = card
    }

    /// Convenience for an app-owned array. Store-backed apps can use the callback initializer.
    public init(
        _ pages: Binding<[ID]>, revision: AnyHashable? = nil,
        configuration: SimplePageGridConfiguration = .init(),
        accessibilityLabel: @escaping (ID) -> String = { String(describing: $0) },
        onSelect: @escaping (ID) -> Void = { _ in },
        @ViewBuilder card: @escaping (ID) -> Card
    ) {
        self.init(pages.wrappedValue, revision: revision, configuration: configuration,
                  accessibilityLabel: accessibilityLabel, onSelect: onSelect, onReorder: { initial, proposed in
            guard pages.wrappedValue == initial else { return false }
            pages.wrappedValue = proposed
            return true
        }, card: card)
    }

    public func makeUIViewController(context: Context) -> UIViewController {
        SimplePageGridHostingController<ID, Card>()
    }

    public func updateUIViewController(_ controller: UIViewController, context: Context) {
        guard let controller = controller as? SimplePageGridHostingController<ID, Card> else { return }
        controller.loadViewIfNeeded()
        let grid = controller.grid
        let environment = context.environment
        grid.configureCell = { [weak controller] cell, page in
            controller?.host(card, id: page, environment: environment, in: cell)
        }
        grid.pageAccessibilityLabel = label
        grid.pageAccessibilityIdentifier = identifier
        grid.onSelect = select
        grid.onReorder = reorder
        grid.contextMenu = menu
        grid.canReorder = reorderable
        grid.additionalAccessibilityActions = accessibilityActions
        grid.reservedRegionProvider = reservedRegions
        grid.apply(pages, revision: revision, configuration: configuration)
    }

    public static func dismantleUIViewController(_ controller: UIViewController, coordinator: ()) {
        (controller as? SimplePageGridHostingController<ID, Card>)?.detachCards()
    }
}

@MainActor private final class SimplePageGridHostingController<ID: Hashable, Card: View>: UIViewController {
    let grid = SimplePageGridView<ID>()

    override func loadView() { view = grid }

    func host(_ card: @escaping (ID) -> Card, id: ID, environment: EnvironmentValues, in cell: UICollectionViewCell) {
        guard let cell = cell as? SimplePageGridCell else { return }
        let root = SimplePageHostedCard(id: id, card: card, environment: environment)
        if let host = cell.embeddedController as? UIHostingController<SimplePageHostedCard<ID, Card>> {
            host.rootView = root
            host.view.invalidateIntrinsicContentSize()
            return
        }
        cell.detachController()
        cell.contentConfiguration = nil
        let host = SimplePageCardHostingController(rootView: root)
        host.onHeightChange = { [weak self, weak cell, weak host] height in
            guard let cell, cell.embeddedController === host else { return }
            self?.grid.updateCardHeight(height, for: cell)
        }
        if #available(iOS 16.0, *) { host.sizingOptions = .intrinsicContentSize }
        if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
        addChild(host)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
            host.view.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor)
        ])
        host.didMove(toParent: self)
        cell.embeddedController = host
        cell.fittingHeight = { [weak host] width in
            host?.sizeThatFits(in: CGSize(width: width, height: UIView.layoutFittingExpandedSize.height)).height ?? 0
        }
    }

    func detachCards() {
        for case let cell as SimplePageGridCell in grid.collectionView.visibleCells { cell.detachController() }
        // Offscreen reusable cells may still have a child controller.
        for child in children {
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
        }
    }
}

@MainActor private final class SimplePageCardHostingController<Content: View>: UIHostingController<Content> {
    var onHeightChange: ((CGFloat) -> Void)?
    private var measurementScheduled = false
    private var measuredSize: CGSize?

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard !measurementScheduled else { return }
        measurementScheduled = true
        // SwiftUI can lay out again without a representable update. Measure after
        // that pass, and keep collection invalidation outside UIKit's layout callback.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.measurementScheduled = false
            guard self.parent != nil, self.view.bounds.width > 0 else { return }
            let size = self.sizeThatFits(in: CGSize(width: self.view.bounds.width, height: UIView.layoutFittingExpandedSize.height))
            guard size != self.measuredSize else { return }
            self.measuredSize = size
            self.onHeightChange?(size.height)
        }
    }
}

private struct SimplePageHostedCard<ID: Hashable, Card: View>: View {
    let id: ID
    let card: (ID) -> Card
    let environment: EnvironmentValues

    var body: some View {
        // Evaluate within a SwiftUI body so captured State/observable reads register
        // with this hosting graph, even when the parent representable is unchanged.
        card(id).environment(\.self, environment).id(id)
    }
}
#endif
