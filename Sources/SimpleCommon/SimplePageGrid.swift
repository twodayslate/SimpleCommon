#if canImport(UIKit) && !os(tvOS) && !os(watchOS)
import SwiftUI
import UIKit

/// A SwiftUI interface to ``SimplePageGridView``. Cards inherit the complete SwiftUI
/// environment, including app-defined values and observable models. Durable card state
/// should live in the app's model because collection cells are reused while scrolling.
/// Supply buttons and menus in the content builder. Array-backed grids enable moving
/// only when an ``onReorder(perform:)`` action is supplied.
@MainActor public struct SimplePageGrid<ID: Hashable, Card: View>: View {
    @StateObject private var editor = SimplePageGridEditor()
    private let pages: [ID]
    private var revision: AnyHashable?
    private var configuration = SimplePageGridConfiguration()
    private var label: (ID) -> String = { String(describing: $0) }
    private var identifier: (ID) -> String? = { _ in nil }
    private var select: ((ID) -> Void)?
    private var reorder: (([ID], [ID]) -> Bool)?
    private var remove: ((ID) -> Bool)?
    private var removalDisabled: (ID) -> Bool = { _ in false }
    private var menu: (ID) -> UIMenu? = { _ in nil }
    private var reorderDisabled: (ID) -> Bool = { _ in false }
    private var accessibilityActions: (ID) -> [UIAccessibilityCustomAction] = { _ in [] }
    private var reservedRegions: ((UIView) -> [CGRect])?
    private let card: (ID) -> Card

    /// Creates a grid with app-owned data. Add ``onReorder(perform:)`` to enable moving.
    public init(_ pages: [ID], @ViewBuilder content: @escaping (ID) -> Card) {
        self.pages = pages
        card = content
    }

    /// Creates a grid that automatically commits accepted moves to the binding.
    /// An explicit ``onReorder(perform:)`` replaces this behavior; passing nil disables it.
    public init(_ pages: Binding<[ID]>, @ViewBuilder content: @escaping (ID) -> Card) {
        self.init(pages.wrappedValue, content: content)
        reorder = { initial, proposed in
            guard pages.wrappedValue == initial else { return false }
            pages.wrappedValue = proposed
            return true
        }
    }

    /// Shows the layout's available Pages grid entries and commits safe reorders and
    /// confirmed removals. Tab placement is unchanged. Use a scope revision when switching accounts or pairings.
    /// An explicit ``onReorder(perform:)`` replaces the automatic commit; nil disables moving.
    public init(layout: Binding<SimplePageLayout<ID>>, availablePages: Set<ID>? = nil,
                @ViewBuilder content: @escaping (ID) -> Card) {
        self.init(layout.wrappedValue.gridPages(availablePages: availablePages), content: content)
        reorder = { initial, proposed in
            var updated = layout.wrappedValue
            guard updated.setGridOrder(proposed, from: initial, availablePages: availablePages) else { return false }
            layout.wrappedValue = updated
            return true
        }
        remove = { page in
            var updated = layout.wrappedValue
            guard updated.isGridVisible(page) else { return false }
            updated.setGridVisible(false, for: page)
            layout.wrappedValue = updated
            return true
        }
    }

    /// Enables the edit-mode minus control. Persist hiding the page and return true
    /// to accept. Layout-backed grids supply this automatically without changing tabs.
    /// The shared grid confirms removal before calling this action.
    public func onRemove(perform action: ((ID) -> Bool)?) -> Self {
        var grid = self
        grid.remove = action
        return grid
    }

    /// Prevents hiding particular cards while allowing other editing interactions.
    public func pageRemovalDisabled(_ isDisabled: @escaping (ID) -> Bool) -> Self {
        var grid = self
        grid.removalDisabled = isDisabled
        return grid
    }

    /// Sets the move action. Pass nil to disable editing, drag gestures, and move actions.
    /// Validate and persist the proposed order atomically, returning true to accept it.
    /// The arguments are the initial and proposed displayed orders, respectively.
    public func onReorder(perform action: (([ID], [ID]) -> Bool)?) -> Self {
        var grid = self
        grid.reorder = action
        return grid
    }

    /// Handles selection of an entire card and groups its accessibility content by default.
    /// Prefer a SwiftUI Button or NavigationLink in the content builder for native controls.
    public func onSelect(perform action: ((ID) -> Void)?) -> Self {
        var grid = self
        grid.select = action
        return grid
    }

    /// Configures layout and appearance using the shared UIKit grid configuration.
    public func pageGridConfiguration(_ configuration: SimplePageGridConfiguration) -> Self {
        var grid = self
        grid.configuration = configuration
        return grid
    }

    /// Distinguishes accounts, pairings, or other scopes to reject a stale move.
    /// This does not reset the SwiftUI identity of cards.
    public func pageGridRevision(_ revision: AnyHashable?) -> Self {
        var grid = self
        grid.revision = revision
        return grid
    }

    /// Labels the UIKit cell when using whole-card selection. For SwiftUI controls,
    /// apply the standard accessibility modifiers to the views in the content builder.
    public func pageAccessibilityLabel(_ label: @escaping (ID) -> String) -> Self {
        var grid = self
        grid.label = label
        return grid
    }

    /// Identifies the UIKit cell. SwiftUI controls can use accessibilityIdentifier directly.
    public func pageAccessibilityIdentifier(_ identifier: @escaping (ID) -> String?) -> Self {
        var grid = self
        grid.identifier = identifier
        return grid
    }

    /// Supplies UIKit menus for interoperability. SwiftUI content can use contextMenu directly.
    public func pageContextMenu(_ menu: @escaping (ID) -> UIMenu?) -> Self {
        var grid = self
        grid.menu = menu
        return grid
    }

    /// Prevents moving particular cards. Other cards may still move around them.
    public func pageReorderDisabled(_ isDisabled: @escaping (ID) -> Bool) -> Self {
        var grid = self
        grid.reorderDisabled = isDisabled
        return grid
    }

    /// Supplies additional UIKit accessibility actions. SwiftUI content can use
    /// accessibilityAction directly.
    public func pageAccessibilityActions(_ actions: @escaping (ID) -> [UIAccessibilityCustomAction]) -> Self {
        var grid = self
        grid.accessibilityActions = actions
        return grid
    }

    /// Supplies viewport-local exclusions for custom surfaces or previews.
    /// Pass nil to use automatic Duo reserved-region adaptation.
    public func pageGridReservedRegions(_ provider: ((UIView) -> [CGRect])?) -> Self {
        var grid = self
        grid.reservedRegions = provider
        return grid
    }

    public var body: some View {
        Representable(grid: self)
            // UIKit insets the cards while the full viewport lets the native scroll
            // indicator sit outside Duo's vertical bars. Keep keyboard avoidance.
            .ignoresSafeArea(.container)
            .background(Color(uiColor: configuration.backgroundColor), ignoresSafeAreaEdges: .all)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    if editor.isEditing {
                        Button { editor.finish() } label: { Text("Done", bundle: .module) }
                            .accessibilityIdentifier("pages-edit-done")
                    }
                }
            }
            .onDisappear { editor.finish() }
    }

    private struct Representable: UIViewControllerRepresentable {
        let grid: SimplePageGrid

        func makeUIViewController(context: Context) -> UIViewController {
            let controller = SimplePageGridHostingController<ID, Card>()
            grid.editor.connect(controller.grid)
            return controller
        }

        func updateUIViewController(_ controller: UIViewController, context: Context) {
            grid.updateUIViewController(controller, environment: context.environment)
        }

        static func dismantleUIViewController(_ controller: UIViewController, coordinator: ()) {
            let controller = controller as? SimplePageGridHostingController<ID, Card>
            controller?.grid.setEditing(false)
            controller?.detachCards()
        }
    }

    private func updateUIViewController(_ controller: UIViewController, environment: EnvironmentValues) {
        guard let controller = controller as? SimplePageGridHostingController<ID, Card> else { return }
        controller.loadViewIfNeeded()
        let grid = controller.grid
        var configuration = configuration
        configuration.allowsReordering = configuration.allowsReordering && reorder != nil && environment.isEnabled
        configuration.groupsCardAccessibility = configuration.groupsCardAccessibility && select != nil
        grid.semanticContentAttribute = environment.layoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
        grid.collectionView.allowsSelection = select != nil && environment.isEnabled
        grid.configureCell = { [weak controller] cell, page in
            if configuration.groupsCardAccessibility && !environment.isEnabled {
                cell.accessibilityTraits.insert(.notEnabled)
            }
            var cardEnvironment = environment
            cardEnvironment.simplePageReorderContext = controller?.grid.reorderContext(for: page)
            // Start each hosted card with an explicit unhandled value. A reused
            // hosting graph must not retain the previous control's nested marker.
            cardEnvironment.simplePageReorderActionsHandled = nil
            controller?.host(card, id: page, environment: cardEnvironment, in: cell)
        }
        grid.pageAccessibilityLabel = label
        grid.pageAccessibilityIdentifier = identifier
        grid.onSelect = { id in if environment.isEnabled { select?(id) } }
        grid.onReorder = { initial, proposed in
            guard configuration.allowsReordering else { return false }
            return reorder?(initial, proposed) ?? false
        }
        grid.onRemove = remove.map { action in
            { id in configuration.allowsReordering && environment.isEnabled && action(id) }
        }
        grid.canRemove = { !removalDisabled($0) }
        grid.contextMenu = { id in environment.isEnabled ? menu(id) : nil }
        grid.canReorder = { !reorderDisabled($0) }
        grid.additionalAccessibilityActions = accessibilityActions
        grid.reservedRegionProvider = reservedRegions
        grid.apply(pages, revision: revision, configuration: configuration)
    }
}

@MainActor private protocol SimplePageGridEditing: AnyObject {
    var isEditing: Bool { get }
    func setEditing(_ editing: Bool)
}

extension SimplePageGridView: SimplePageGridEditing {}

@MainActor private final class SimplePageGridEditor: ObservableObject {
    @Published private(set) var isEditing = false
    private weak var grid: (any SimplePageGridEditing)?

    func connect<ID>(_ grid: SimplePageGridView<ID>) {
        self.grid = grid
        grid.onEditingChanged = { [weak self, weak grid] editing in
            // Scope/permission changes may arrive during a representable update.
            DispatchQueue.main.async {
                guard let self, let grid, self.grid === grid, grid.isEditing == editing else { return }
                self.isEditing = editing
            }
        }
    }

    func finish() { grid?.setEditing(false) }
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
        let context = environment.simplePageReorderContext
        // Evaluate within a SwiftUI body so captured State/observable reads register
        // with this hosting graph, even when the parent representable is unchanged.
        card(id).environment(\.self, environment)
            .transformPreference(SimplePageReorderActionsPreferenceKey.self) { actions in
                // Keep an explicit false value when the last opted-in control is
                // removed, so switching back to plain content reports that change.
                if let context, actions[ObjectIdentifier(context)] == nil {
                    actions[ObjectIdentifier(context)] = false
                }
            }
            .onPreferenceChange(SimplePageReorderActionsPreferenceKey.self) { actions in
                guard let context else { return }
                let usesActions = actions[ObjectIdentifier(context)] ?? false
                DispatchQueue.main.async { [weak context] in
                    context?.setUsesSwiftUIReorderActions(usesActions)
                }
            }
            .id(id)
    }
}
#endif
