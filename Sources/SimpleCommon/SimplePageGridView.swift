#if canImport(UIKit) && !os(tvOS) && !os(watchOS)
import UIKit

public struct SimplePageGridConfiguration {
    public var geometry = SimplePageGridGeometry()
    public var backgroundColor: UIColor = .systemGroupedBackground
    public var cardBackgroundColor: UIColor = .secondarySystemGroupedBackground
    public var cornerRadius: CGFloat = 20
    @available(*, deprecated, message: "Pages use Edit Pages instead of drag handles.")
    public var handleSize: CGFloat = 44
    public var allowsReordering = true
    @available(*, deprecated, message: "Pages use Edit Pages instead of drag handles.")
    public var showsReorderHandle = false
    /// False preserves accessibility for controls inside a custom card.
    public var groupsCardAccessibility = true
    public var adaptsToReservedRegions = true
    public var moveEarlierLabel: String
    public var moveLaterLabel: String

    public init() {
        moveEarlierLabel = String(localized: "Move Earlier", bundle: .module)
        moveLaterLabel = String(localized: "Move Later", bundle: .module)
    }
}

/// A UIKit page launcher with local reordering in Edit Pages mode. No drag payload or
/// Info.plist type declaration is required. The app owns page metadata and navigation.
@MainActor public final class SimplePageGridView<ID: Hashable>: UIView {
    public let collectionView: UICollectionView
    public var configuration: SimplePageGridConfiguration { didSet { if !applyingConfiguration { refresh() } } }
    /// Called for new cells and content-only updates, even when identities did not change.
    public var configureCell: (UICollectionViewCell, ID) -> Void = { _, _ in }
    public var pageAccessibilityLabel: (ID) -> String = { String(describing: $0) }
    public var pageAccessibilityIdentifier: (ID) -> String? = { _ in nil }
    public var additionalAccessibilityActions: (ID) -> [UIAccessibilityCustomAction] = { _ in [] }
    public var contextMenu: (ID) -> UIMenu? = { _ in nil }
    public var onSelect: (ID) -> Void = { _ in }
    public var canReorder: (ID) -> Bool = { _ in true }
    /// Persist atomically and return true to accept. False restores the latest applied order.
    /// The arguments are the initial and proposed displayed orders, respectively.
    public var onReorder: ([ID], [ID]) -> Bool = { _, _ in false }
    /// Hide a page atomically, returning true to accept. Nil omits the minus control.
    public var onRemove: ((ID) -> Bool)?
    public var canRemove: (ID) -> Bool = { _ in true }
    /// Optional viewport-local exclusions for custom surfaces or deterministic previews.
    /// With nil, reserved regions are read from UIKit on iOS 27.1 and later.
    public var reservedRegionProvider: ((UIView) -> [CGRect])? { didSet { setNeedsLayout() } }
    public private(set) var pages: [ID] = []
    public private(set) var isEditing = false
    public var onEditingChanged: (Bool) -> Void = { _ in }

    private var moveGesture: UILongPressGestureRecognizer!
    private var motionObserver: NSObjectProtocol?
    private weak var removalConfirmation: UIAlertController?

    private let gridLayout = SimplePageCollectionLayout()
    private let delegate = SimplePageGridDelegate()
    private var dataSource: UICollectionViewDiffableDataSource<Int, ID>!
    private var revision: AnyHashable?
    private var movementStart: (page: ID, point: CGPoint, revision: AnyHashable?)?
    private var movement: (page: ID, initial: [ID], revision: AnyHashable?, offset: CGPoint)?
    private var pendingApply = false
    private var applyingConfiguration = false
    private var applyGeneration: UInt = 0
    private var snapshotGeneration: UInt = 0
    private var reorderContexts: [ID: SimplePageReorderContext] = [:]
    private var pendingAccessibilityFocus: (page: ID, revision: AnyHashable?)?
    private var accessibilityUpdate: (page: ID, revision: AnyHashable?)?

    public init(configuration: SimplePageGridConfiguration = .init()) {
        self.configuration = configuration
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: gridLayout)
        super.init(frame: .zero)
        addSubview(collectionView)
        collectionView.backgroundColor = configuration.backgroundColor
        collectionView.alwaysBounceVertical = true
        collectionView.dragInteractionEnabled = false
        collectionView.delegate = delegate
        collectionView.register(SimplePageGridCell.self, forCellWithReuseIdentifier: "SimplePageGridCell")
        dataSource = UICollectionViewDiffableDataSource<Int, ID>(collectionView: collectionView) { [weak self] view, path, page in
            let cell = view.dequeueReusableCell(withReuseIdentifier: "SimplePageGridCell", for: path)
            self?.configure(cell, for: page)
            return cell
        }
        dataSource.reorderingHandlers.canReorderItem = { [weak self] page in
            guard let self else { return false }
            return self.isEditing && self.configuration.allowsReordering && self.canReorder(page)
        }
        dataSource.reorderingHandlers.didReorder = { [weak self] transaction in
            self?.finishReorder(initial: transaction.initialSnapshot.itemIdentifiers,
                                proposed: transaction.finalSnapshot.itemIdentifiers)
        }
        delegate.select = { [weak self] path in
            guard let self, !self.isEditing, let page = self.dataSource.itemIdentifier(for: path) else { return }
            self.onSelect(page)
        }
        delegate.menu = { [weak self] paths, _ in
            guard let self, !self.isEditing, paths.count == 1,
                  let path = paths.first, let page = self.dataSource.itemIdentifier(for: path) else { return nil }
            let supplied = self.contextMenu(page)
            let edit = self.editAction(for: page)
            guard supplied != nil || edit != nil else { return nil }
            let children = (supplied?.children ?? []) + (edit.map { [$0] } ?? [])
            let menu = supplied?.replacingChildren(children) ?? UIMenu(children: children)
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in menu }
        }
        delegate.acceptTouch = { [weak self] touch in
            guard let self, self.isEditing, self.configuration.allowsReordering else { return false }
            let point = touch.location(in: self.collectionView)
            guard let path = self.collectionView.indexPathForItem(at: point),
                  let page = self.dataSource.itemIdentifier(for: path), self.canReorder(page) else { return false }
            if let cell = self.collectionView.cellForItem(at: path) as? SimplePageGridCell,
               cell.isRemovalPoint(cell.convert(point, from: self.collectionView)) { return false }
            self.movementStart = (page, point, self.revision)
            return true
        }
        delegate.move = { [weak self] gesture in self?.move(gesture) }
        delegate.insetsChanged = { [weak self] in self?.setNeedsLayout() }
        let gesture = UILongPressGestureRecognizer(target: delegate, action: #selector(SimplePageGridDelegate.handleMove(_:)))
        gesture.minimumPressDuration = 0.2
        gesture.isEnabled = false
        gesture.delegate = delegate
        moveGesture = gesture
        collectionView.addGestureRecognizer(gesture)
        collectionView.panGestureRecognizer.require(toFail: gesture)
        motionObserver = NotificationCenter.default.addObserver(forName: UIAccessibility.reduceMotionStatusDidChangeNotification,
                                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateEditingCells() }
        }
    }

    deinit {
        if let motionObserver { NotificationCenter.default.removeObserver(motionObserver) }
    }

    /// Editing enables dragging anywhere on a movable card. Normal scrolling never starts a move.
    public func setEditing(_ editing: Bool) {
        let editing = editing && configuration.allowsReordering && !pages.isEmpty
        guard isEditing != editing else { return }
        isEditing = editing
        if !editing { dismissRemovalConfirmation() }
        if !editing, movement != nil {
            collectionView.cancelInteractiveMovement()
            finishMovement()
        }
        movementStart = nil
        moveGesture.isEnabled = editing
        updateEditingCells()
        synchronizeReorderContexts()
        onEditingChanged(editing)
    }

    private func updateEditingCells() {
        for cell in collectionView.visibleCells {
            guard let path = collectionView.indexPath(for: cell), let page = dataSource.itemIdentifier(for: path) else { continue }
            configureAccessibility(cell, for: page)
            configureEditing(cell, for: page)
        }
    }

    private func configureEditing(_ cell: UICollectionViewCell, for page: ID) {
        guard let cell = cell as? SimplePageGridCell else { return }
        let revision = revision
        cell.onRemove = { [weak self] in _ = self?.requestRemoval(page, revision: revision) }
        cell.updateRemoval(isEditing && onRemove != nil && canRemove(page) && movement?.page != page)
        cell.updateEditing(isEditing, wiggling: isEditing && canReorder(page) && movement?.page != page)
    }

    private func dismissRemovalConfirmation() {
        removalConfirmation?.dismiss(animated: false)
        removalConfirmation = nil
    }

    private func canRemovePage(_ page: ID, revision: AnyHashable?) -> Bool {
        self.revision == revision && isEditing && configuration.allowsReordering && movement == nil &&
            pages.contains(page) && onRemove != nil && canRemove(page)
    }

    @discardableResult func requestRemoval(_ page: ID, revision: AnyHashable?) -> Bool {
        guard canRemovePage(page, revision: revision), removalConfirmation == nil else { return false }
        var responder: UIResponder? = self
        while responder != nil && !(responder is UIViewController) { responder = responder?.next }
        guard let presenter = responder as? UIViewController, presenter.presentedViewController == nil,
              presenter.view.window != nil else { return false }
        let title = String(localized: "Remove “\(pageAccessibilityLabel(page))”?", bundle: .module,
                           comment: "Confirmation title containing the name of a Pages card.")
        let alert = UIAlertController(title: title,
                                      message: String(localized: "You can add this page back in Settings.", bundle: .module),
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "Cancel", bundle: .module), style: .cancel) { [weak self] _ in
            self?.removalConfirmation = nil
        })
        alert.addAction(UIAlertAction(title: String(localized: "Remove from Pages", bundle: .module), style: .default) { [weak self, weak alert] _ in
            guard let self, self.removalConfirmation === alert else { return }
            self.removalConfirmation = nil
            _ = self.removePage(page, revision: revision)
        })
        removalConfirmation = alert
        presenter.present(alert, animated: true) { [weak self, weak alert] in
            // Done or a scope switch can arrive while UIKit is still presenting.
            guard let alert, self?.removalConfirmation !== alert else { return }
            alert.dismiss(animated: false)
        }
        return true
    }

    @discardableResult func removePage(_ page: ID, revision: AnyHashable?) -> Bool {
        guard canRemovePage(page, revision: revision) else { return false }
        let generation = applyGeneration
        guard onRemove?(page) == true else { return false }
        // The app may synchronously apply a different account or a newer layout.
        if applyGeneration == generation {
            pages.removeAll { $0 == page }
            invalidateOutdatedReorderContexts()
            if pages.isEmpty { setEditing(false) }
            applySnapshot(animatingDifferences: !UIAccessibility.isReduceMotionEnabled)
        }
        return true
    }

    private func editAction(for page: ID) -> UIAction? {
        guard canEdit(page) else { return nil }
        let context = reorderContext(for: page)
        return UIAction(title: String(localized: "Edit Pages", bundle: .module), image: UIImage(systemName: "square.grid.2x2")) { _ in
            context.beginEditing()
        }
    }

    private func canEdit(_ page: ID) -> Bool {
        !isEditing && configuration.allowsReordering && pages.contains(page) && canReorder(page)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    /// `revision` distinguishes scopes such as accounts or pairings, even when IDs coincide.
    /// Content refreshes are deferred during a native movement transaction.
    public func apply(_ pages: [ID], revision: AnyHashable? = nil,
                      configuration: SimplePageGridConfiguration? = nil, animatingDifferences: Bool = false) {
        var seen: Set<ID> = []
        let scopeChanged = self.revision != revision
        self.pages = pages.filter { seen.insert($0).inserted }
        self.revision = revision
        invalidateOutdatedReorderContexts()
        applyGeneration &+= 1
        if let configuration {
            applyingConfiguration = true
            self.configuration = configuration
            applyingConfiguration = false
            updateAppearance()
        }
        if scopeChanged || !self.configuration.allowsReordering || self.pages.isEmpty { setEditing(false) }
        if movement != nil { pendingApply = true; return }
        applySnapshot(animatingDifferences: animatingDifferences)
    }

    public func refresh() {
        updateAppearance()
        apply(pages, revision: revision)
    }

    func updateCardHeight(_ height: CGFloat, for cell: SimplePageGridCell) {
        guard height.isFinite, let path = collectionView.indexPath(for: cell) else { return }
        if movement != nil { pendingApply = true; return }
        gridLayout.updateHeight(max(cell.minimumHeight, ceil(height)), at: path)
    }

    private func updateAppearance() {
        collectionView.backgroundColor = configuration.backgroundColor
        setNeedsLayout()
    }

    public override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let previousSize = collectionView.bounds.size
        let anchor = collectionView.indexPathsForVisibleItems.sorted().first.flatMap { path -> (ID, CGFloat)? in
            guard let id = dataSource.itemIdentifier(for: path),
                  let attributes = collectionView.layoutAttributesForItem(at: path) else { return nil }
            return (id, attributes.frame.minY - collectionView.contentOffset.y)
        }
        collectionView.frame = bounds
        var geometry = configuration.geometry
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let adjusted = collectionView.adjustedContentInset
        let explicit = collectionView.contentInset
        // Automatic adjustment may cover only the scrolling axis. Apply the safe
        // area that UIKit has not already included, while retaining explicit insets.
        let left = max(0, safeAreaInsets.left - (adjusted.left - explicit.left))
        let right = max(0, safeAreaInsets.right - (adjusted.right - explicit.right))
        geometry.insets.leading += rtl ? right : left
        geometry.insets.trailing += rtl ? left : right
        geometry.insets.top += max(0, safeAreaInsets.top - (adjusted.top - explicit.top))
        geometry.insets.bottom += max(0, safeAreaInsets.bottom - (adjusted.bottom - explicit.bottom))
        geometry.minimumCardHeight = UIFontMetrics(forTextStyle: .headline)
            .scaledValue(for: geometry.minimumCardHeight, compatibleWith: traitCollection)
        var regions: [CGRect] = []
        if configuration.adaptsToReservedRegions {
            if let provider = reservedRegionProvider { regions = provider(self) }
            else {
                #if compiler(>=6.4)
                if #available(iOS 27.1, *) {
                    regions = (reservedRegions(kind: .division) + reservedRegions(kind: .occlusion)).map(\.frame)
                }
                #endif
            }
        }
        let changed = gridLayout.update(geometry: geometry, regions: regions, viewportInsets: adjusted, rightToLeft: rtl,
                                        accessibility: traitCollection.preferredContentSizeCategory.isAccessibilityCategory)
        if changed || previousSize != bounds.size {
            if movement != nil { collectionView.cancelInteractiveMovement(); finishMovement() }
            collectionView.layoutIfNeeded()
            if let (id, offset) = anchor, let path = dataSource.indexPath(for: id),
               let attributes = collectionView.layoutAttributesForItem(at: path) {
                let minimum = -collectionView.adjustedContentInset.top
                let maximum = max(minimum, collectionView.contentSize.height - collectionView.bounds.height + collectionView.adjustedContentInset.bottom)
                collectionView.contentOffset.y = min(maximum, max(minimum, attributes.frame.minY - offset))
            }
        }
    }

    private func applySnapshot(animatingDifferences: Bool = false, accessibilityFocus: ID? = nil) {
        if let accessibilityFocus { accessibilityUpdate = (accessibilityFocus, revision) }
        if accessibilityUpdate?.revision != revision { accessibilityUpdate = nil }
        snapshotGeneration &+= 1
        let generation = snapshotGeneration
        var snapshot = NSDiffableDataSourceSnapshot<Int, ID>()
        snapshot.appendSections([0])
        snapshot.appendItems(pages)
        let existing = Set(dataSource.snapshot().itemIdentifiers)
        snapshot.reconfigureItems(pages.filter(existing.contains))
        gridLayout.resetMeasurements()
        dataSource.apply(snapshot, animatingDifferences: animatingDifferences) { [weak self] in
            guard let self, self.snapshotGeneration == generation else { return }
            self.synchronizeReorderContexts()
            guard let update = self.accessibilityUpdate else { return }
            // Publish the completed layout after hosted controls have received their
            // current actions. Never focus a hidden cell that delegates to SwiftUI.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.snapshotGeneration == generation,
                      self.revision == update.revision else { return }
                self.accessibilityUpdate = nil
                guard self.window != nil, let path = self.dataSource.indexPath(for: update.page) else { return }
                self.collectionView.layoutIfNeeded()
                let cell = self.collectionView.cellForItem(at: path)
                UIAccessibility.post(notification: .layoutChanged, argument: cell?.isAccessibilityElement == true ? cell : nil)
            }
        }
    }

    func reorderContext(for page: ID) -> SimplePageReorderContext {
        if let context = reorderContexts[page], context.revision == revision { return context }
        reorderContexts[page]?.invalidate()
        let context = SimplePageReorderContext(page: AnyHashable(page), revision: revision,
                                              actions: swiftUIReorderActions(for: page), canEdit: canEdit(page), handler: self)
        reorderContexts[page] = context
        return context
    }

    private func invalidateOutdatedReorderContexts() {
        let currentPages = Set(pages)
        for (page, context) in reorderContexts {
            if !currentPages.contains(page) || context.revision != revision {
                context.invalidate()
                reorderContexts.removeValue(forKey: page)
            }
        }
    }

    private func synchronizeReorderContexts() {
        invalidateOutdatedReorderContexts()
        for (page, context) in reorderContexts {
            context.update(swiftUIReorderActions(for: page), canEdit: canEdit(page))
        }
    }

    private func swiftUIReorderActions(for page: ID) -> [SimplePageReorderAction] {
        configuration.groupsCardAccessibility || isEditing ? [] : reorderActions(for: page)
    }

    private func reorderActions(for page: ID) -> [SimplePageReorderAction] {
        guard configuration.allowsReordering, canReorder(page), let index = pages.firstIndex(of: page) else { return [] }
        var actions: [SimplePageReorderAction] = []
        if index > 0 { actions.append(.init(direction: .earlier, title: configuration.moveEarlierLabel)) }
        if index + 1 < pages.count { actions.append(.init(direction: .later, title: configuration.moveLaterLabel)) }
        return actions
    }

    private func configure(_ cell: UICollectionViewCell, for page: ID) {
        var background = UIBackgroundConfiguration.clear()
        background.backgroundColor = configuration.cardBackgroundColor
        background.cornerRadius = max(0, configuration.cornerRadius)
        cell.backgroundConfiguration = background
        configureAccessibility(cell, for: page)
        configureCell(cell, page)
        if let cell = cell as? SimplePageGridCell {
            cell.minimumHeight = configuration.geometry.minimumCardHeight
            configureEditing(cell, for: page)
        }
    }

    private func configureAccessibility(_ cell: UICollectionViewCell, for page: ID) {
        let grouped = configuration.groupsCardAccessibility || isEditing
        cell.contentView.accessibilityElementsHidden = grouped
        cell.isAccessibilityElement = grouped
        cell.accessibilityTraits = .button
        cell.accessibilityLabel = pageAccessibilityLabel(page)
        cell.accessibilityIdentifier = pageAccessibilityIdentifier(page)
        cell.accessibilityCustomActions = accessibilityActions(for: page)
    }

    private func accessibilityActions(for page: ID) -> [UIAccessibilityCustomAction] {
        // Retain inherited actions until this particular card adopts direct ones.
        let includesMoves = isEditing || configuration.groupsCardAccessibility || !(reorderContexts[page]?.usesSwiftUIReorderActions ?? false)
        var actions = includesMoves ? moveActions(for: page) : []
        if includesMoves, canEdit(page) {
            let context = reorderContext(for: page)
            actions.append(UIAccessibilityCustomAction(name: String(localized: "Edit Pages", bundle: .module)) { _ in context.beginEditing() })
        }
        if canRemovePage(page, revision: revision) {
            let revision = revision
            actions.append(UIAccessibilityCustomAction(name: String(localized: "Remove from Pages", bundle: .module)) { [weak self] _ in
                self?.requestRemoval(page, revision: revision) ?? false
            })
        }
        return actions + additionalAccessibilityActions(page)
    }

    private func moveActions(for page: ID) -> [UIAccessibilityCustomAction] {
        let context = reorderContext(for: page)
        return reorderActions(for: page).map { action in
            UIAccessibilityCustomAction(name: action.title) { _ in
                context.perform(action.direction)
            }
        }
    }

    private func move(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: collectionView)
        switch gesture.state {
        case .began:
            // Recognition may begin after the finger has already crossed into another card.
            guard isEditing, configuration.allowsReordering, let start = movementStart, start.revision == revision,
                  let path = dataSource.indexPath(for: start.page), canReorder(start.page),
                  let cell = collectionView.cellForItem(at: path),
                  collectionView.beginInteractiveMovementForItem(at: path) else { return }
            let offset = CGPoint(x: cell.center.x - start.point.x, y: cell.center.y - start.point.y)
            movement = (start.page, pages, revision, offset)
            (cell as? SimplePageGridCell)?.updateRemoval(false)
            (cell as? SimplePageGridCell)?.updateEditing(true, wiggling: false)
            collectionView.updateInteractiveMovementTargetPosition(CGPoint(x: point.x + offset.x, y: point.y + offset.y))
        case .changed, .ended:
            guard let movement else { return }
            collectionView.updateInteractiveMovementTargetPosition(CGPoint(x: point.x + movement.offset.x, y: point.y + movement.offset.y))
            if gesture.state == .ended {
                collectionView.endInteractiveMovement()
                DispatchQueue.main.async { [weak self] in self?.finishMovement() }
            }
        case .cancelled, .failed:
            if movement != nil { collectionView.cancelInteractiveMovement() }
            finishMovement()
        default: break
        }
    }

    private func finishReorder(initial: [ID], proposed: [ID]) {
        let allowed = movement.map {
            $0.initial == initial && initial == pages && $0.revision == revision &&
                isEditing && configuration.allowsReordering && canReorder($0.page)
        } ?? false
        let generation = applyGeneration
        let movedPage = movement?.page
        let movedRevision = revision
        if allowed && onReorder(initial, proposed) {
            if applyGeneration == generation { pages = proposed }
            if initial != proposed, revision == movedRevision, let movedPage {
                pendingAccessibilityFocus = (movedPage, movedRevision)
            }
        }
        pendingApply = true
        // UIKit must finish its data source transaction before restoring/reconfiguring cells.
        DispatchQueue.main.async { [weak self] in self?.finishMovement() }
    }

    private func finishMovement() {
        movementStart = nil
        movement = nil
        updateEditingCells()
        if pendingApply {
            pendingApply = false
            let focus = pendingAccessibilityFocus.flatMap { $0.revision == revision ? $0.page : nil }
            pendingAccessibilityFocus = nil
            applySnapshot(accessibilityFocus: focus)
        }
    }
}

extension SimplePageGridView: SimplePageReorderHandling {
    func beginEditing(_ page: AnyHashable, revision: AnyHashable?) -> Bool {
        guard self.revision == revision, let page = pages.first(where: { AnyHashable($0) == page }), canEdit(page) else { return false }
        setEditing(true)
        return isEditing
    }

    func reorderActionsChanged(for context: SimplePageReorderContext) {
        guard context.revision == revision,
              let page = pages.first(where: { AnyHashable($0) == context.page }),
              reorderContexts[page] === context,
              let path = dataSource.indexPath(for: page),
              let cell = collectionView.cellForItem(at: path) else { return }
        cell.accessibilityCustomActions = accessibilityActions(for: page)
    }

    func movePage(_ page: AnyHashable, direction: SimplePageReorderDirection, revision: AnyHashable?) -> Bool {
        guard self.revision == revision, movement == nil, configuration.allowsReordering,
              let current = pages.firstIndex(where: { AnyHashable($0) == page }), canReorder(pages[current]),
              pages.indices.contains(current + direction.rawValue) else { return false }
        let initial = pages
        let generation = applyGeneration
        var proposed = initial
        proposed.swapAt(current, current + direction.rawValue)
        guard onReorder(initial, proposed) else { return false }
        if applyGeneration == generation { pages = proposed }
        applySnapshot(accessibilityFocus: self.revision == revision ? initial[current] : nil)
        return true
    }
}

@MainActor final class SimplePageGridDelegate: NSObject, UICollectionViewDelegate, UIGestureRecognizerDelegate {
    var select: (IndexPath) -> Void = { _ in }
    var menu: ([IndexPath], CGPoint) -> UIContextMenuConfiguration? = { _, _ in nil }
    var acceptTouch: (UITouch) -> Bool = { _ in false }
    var move: (UILongPressGestureRecognizer) -> Void = { _ in }
    var insetsChanged: () -> Void = {}

    func scrollViewDidChangeAdjustedContentInset(_ scrollView: UIScrollView) { insetsChanged() }
    @objc func handleMove(_ gesture: UILongPressGestureRecognizer) { move(gesture) }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { acceptTouch(touch) }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        select(indexPath)
    }
    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemsAt indexPaths: [IndexPath],
                        point: CGPoint) -> UIContextMenuConfiguration? { menu(indexPaths, point) }
    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath,
                        point: CGPoint) -> UIContextMenuConfiguration? { menu([indexPath], point) }
}

@MainActor final class SimplePageGridCell: UICollectionViewCell {
    var minimumHeight: CGFloat = 108
    var embeddedController: UIViewController?
    var fittingHeight: ((CGFloat) -> CGFloat)?
    private let editingShield = UIView()
    let removeButton = UIButton(type: .custom)
    var onRemove: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        editingShield.isAccessibilityElement = false
        editingShield.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        // VoiceOver exposes the equivalent Remove from Pages action on the grouped card.
        removeButton.isAccessibilityElement = false
        removeButton.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        let badge = UIImageView(image: UIImage(systemName: "minus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)))
        badge.frame = CGRect(x: -6, y: -6, width: 28, height: 28)
        badge.backgroundColor = .systemGray4
        badge.tintColor = .label
        badge.contentMode = .center
        badge.layer.cornerRadius = 14
        removeButton.addSubview(badge)
        removeButton.addAction(UIAction { [weak self] _ in self?.onRemove?() }, for: .touchUpInside)
        removeButton.isHidden = true
        addSubview(removeButton)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    func updateRemoval(_ visible: Bool) {
        removeButton.isHidden = !visible
        bringSubviewToFront(removeButton)
    }

    func isRemovalPoint(_ point: CGPoint) -> Bool {
        !removeButton.isHidden && removeButton.frame.contains(point)
    }

    func updateEditing(_ editing: Bool, wiggling: Bool) {
        if editing {
            editingShield.frame = contentView.bounds
            if editingShield.superview == nil { contentView.addSubview(editingShield) }
            contentView.bringSubviewToFront(editingShield)
        } else {
            editingShield.removeFromSuperview()
            updateRemoval(false)
        }
        // Additive animations leave the layout's transform untouched during native movement.
        if wiggling && !UIAccessibility.isReduceMotionEnabled {
            guard layer.animation(forKey: "pages.wiggle") == nil else { return }
            let wiggle = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            wiggle.values = [-0.012, 0.012, -0.012]
            wiggle.duration = Double.random(in: 0.24...0.29)
            wiggle.timeOffset = Double.random(in: 0...0.25)
            wiggle.repeatCount = .infinity
            wiggle.isAdditive = true
            layer.add(wiggle, forKey: "pages.wiggle")
        } else {
            layer.removeAnimation(forKey: "pages.wiggle")
        }
    }

    override func preferredLayoutAttributesFitting(_ attributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
        guard let result = attributes.copy() as? UICollectionViewLayoutAttributes else { return attributes }
        let size = contentView.systemLayoutSizeFitting(CGSize(width: attributes.size.width, height: 0),
                                                       withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        result.size.height = max(minimumHeight, ceil(fittingHeight?(attributes.size.width) ?? size.height))
        return result
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        updateEditing(false, wiggling: false)
        onRemove = nil
        detachController()
    }

    func detachController() {
        embeddedController?.willMove(toParent: nil)
        embeddedController?.view.removeFromSuperview()
        embeddedController?.removeFromParent()
        embeddedController = nil
        fittingHeight = nil
    }
}

@MainActor private final class SimplePageCollectionLayout: UICollectionViewLayout {
    private var geometry = SimplePageGridGeometry()
    private var regions: [CGRect] = []
    private var viewportInsets: UIEdgeInsets = .zero
    private var rightToLeft = false
    private var accessibility = false
    private var heights: [Int: CGFloat] = [:]
    private var items: [UICollectionViewLayoutAttributes] = []
    private var size: CGSize = .zero

    @discardableResult func update(geometry: SimplePageGridGeometry, regions: [CGRect], viewportInsets: UIEdgeInsets,
                                  rightToLeft: Bool, accessibility: Bool) -> Bool {
        guard self.geometry != geometry || self.regions != regions || self.viewportInsets != viewportInsets ||
                self.rightToLeft != rightToLeft || self.accessibility != accessibility else { return false }
        self.geometry = geometry; self.regions = regions; self.viewportInsets = viewportInsets
        self.rightToLeft = rightToLeft; self.accessibility = accessibility
        resetMeasurements()
        return true
    }
    func resetMeasurements() { heights.removeAll(); invalidateLayout() }
    func updateHeight(_ height: CGFloat, at path: IndexPath) {
        guard abs((heights[path.item] ?? geometry.minimumCardHeight) - height) > 0.5 else { return }
        heights[path.item] = height
        invalidateLayout()
    }
    override func prepare() {
        super.prepare()
        guard let view = collectionView else { return }
        let count = view.numberOfSections > 0 ? view.numberOfItems(inSection: 0) : 0
        let viewport = CGSize(width: max(0, view.bounds.width - viewportInsets.left - viewportInsets.right),
                              height: max(0, view.bounds.height - viewportInsets.top - viewportInsets.bottom))
        let exclusions = regions.map { $0.offsetBy(dx: -viewportInsets.left, dy: -viewportInsets.top) }
        let offset = CGPoint(x: view.contentOffset.x + viewportInsets.left, y: view.contentOffset.y + viewportInsets.top)
        let result = geometry.frames(itemHeights: (0..<count).map { heights[$0] ?? geometry.minimumCardHeight },
                                     viewport: viewport, reservedRegions: exclusions, contentOffset: offset,
                                     isRightToLeft: rightToLeft, accessibilitySize: accessibility)
        items = result.items.enumerated().map { index, frame in
            let attributes = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: index, section: 0))
            attributes.frame = frame
            return attributes
        }
        size = result.contentSize
    }
    override var collectionViewContentSize: CGSize { size }
    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? { items.filter { $0.frame.intersects(rect) } }
    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        items.indices.contains(indexPath.item) ? items[indexPath.item] : nil
    }
    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        guard let view = collectionView else { return false }
        if newBounds.size != view.bounds.size { heights.removeAll(); return true }
        let viewport = CGSize(width: max(0, view.bounds.width - viewportInsets.left - viewportInsets.right),
                              height: max(0, view.bounds.height - viewportInsets.top - viewportInsets.bottom))
        return regions.contains {
            !SimplePageGridGeometry.isVerticalRegion($0.offsetBy(dx: -viewportInsets.left, dy: -viewportInsets.top),
                                                     viewport: viewport)
        }
    }
    override func shouldInvalidateLayout(forPreferredLayoutAttributes preferred: UICollectionViewLayoutAttributes,
                                         withOriginalAttributes original: UICollectionViewLayoutAttributes) -> Bool {
        let previous = heights[preferred.indexPath.item] ?? geometry.minimumCardHeight
        guard abs(previous - preferred.size.height) > 0.5 else { return false }
        heights[preferred.indexPath.item] = preferred.size.height
        return true
    }
}
#endif
