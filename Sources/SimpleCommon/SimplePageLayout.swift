import Foundation

/// Which entry point must remain directly reachable when a tab bar overflows.
public enum SimplePageNavigationPolicy: String, Codable, Sendable {
    /// Prefer the first available visible entry in `navigationPages` (for example, Pages before Settings).
    case preferred
    /// Any visible navigation entry may occupy a direct tab slot.
    case anyVisible
}

/// A persistable layout, independent of page metadata, navigation, and storage.
///
/// Use stable identities, including identities for temporarily unavailable pages. Filter
/// only when presenting a layout; subset edits retain the unavailable pages' saved slots.
public struct SimplePageLayout<ID: Hashable>: Equatable {
    public private(set) var tabOrder: [ID]
    public private(set) var hiddenTabs: Set<ID>
    public private(set) var gridPages: [ID]
    private var removedGridPages: [ID] = []
    public let navigationPages: [ID]
    public let navigationPolicy: SimplePageNavigationPolicy
    public let fallbackNavigationPage: ID?

    public init(
        tabOrder: [ID], visibleTabs: Set<ID>, gridPages: [ID],
        navigationPages: [ID] = [], navigationPolicy: SimplePageNavigationPolicy = .preferred,
        fallbackNavigationPage: ID? = nil
    ) {
        self.tabOrder = unique(tabOrder + navigationPages)
        self.hiddenTabs = Set(self.tabOrder).subtracting(visibleTabs)
        self.gridPages = unique(gridPages)
        self.navigationPages = unique(navigationPages)
        self.navigationPolicy = navigationPolicy
        self.fallbackNavigationPage = fallbackNavigationPage.flatMap { navigationPages.contains($0) ? $0 : nil } ?? navigationPages.first
        restoreNavigation()
    }

    /// Restores saved state, adding newly introduced default pages without reviving removed grid entries.
    public init(restoring snapshot: Snapshot, defaults: Self) {
        self = defaults
        let known = Set(snapshot.tabOrder + snapshot.gridPages + snapshot.removedGridPages)
        tabOrder = unique(snapshot.tabOrder + defaults.tabOrder)
        hiddenTabs = snapshot.hiddenTabs.intersection(tabOrder)
            .union(defaults.hiddenTabs.subtracting(snapshot.tabOrder))
        gridPages = unique(snapshot.gridPages + defaults.gridPages.filter { !known.contains($0) })
        removedGridPages = unique(snapshot.removedGridPages + defaults.removedGridPages.filter { !known.contains($0) })
            .filter { !tabOrder.contains($0) && !gridPages.contains($0) }
        restoreNavigation()
    }

    public var visibleTabs: [ID] { tabOrder.filter(isTabVisible) }
    public var navigationPage: ID? { navigationPages.first(where: isTabVisible) }
    public var snapshot: Snapshot {
        Snapshot(tabOrder: tabOrder, hiddenTabs: hiddenTabs, gridPages: gridPages, removedGridPages: removedGridPages)
    }

    public func isTabVisible(_ page: ID) -> Bool { tabOrder.contains(page) && !hiddenTabs.contains(page) }

    public func canHideTab(_ page: ID) -> Bool {
        !navigationPages.contains(page) || navigationPages.contains { $0 != page && isTabVisible($0) }
    }

    /// Showing an unregistered dynamic page pins it at the beginning of the saved tab order.
    @discardableResult public mutating func setTabVisible(_ visible: Bool, for page: ID) -> Bool {
        let previous = self
        if visible {
            if !tabOrder.contains(page) { tabOrder.insert(page, at: 0) }
            hiddenTabs.remove(page)
            removedGridPages.removeAll { $0 == page }
        } else if tabOrder.contains(page), canHideTab(page) {
            hiddenTabs.insert(page)
        }
        return self != previous
    }

    public func isGridVisible(_ page: ID) -> Bool { gridPages.contains(page) }

    /// Changes Pages grid placement independently of tab placement.
    public mutating func setGridVisible(_ enabled: Bool, for page: ID) {
        if enabled {
            if !gridPages.contains(page) { gridPages.append(page) }
            removedGridPages.removeAll { $0 == page }
        } else {
            gridPages.removeAll { $0 == page }
            if !tabOrder.contains(page), !removedGridPages.contains(page) { removedGridPages.append(page) }
        }
    }

    /// Writable projections preserve SwiftUI binding transactions and always edit the latest layout.
    public subscript(tabVisibility page: ID) -> Bool {
        get { isTabVisible(page) }
        set { setTabVisible(newValue, for: page) }
    }

    public subscript(gridVisibility page: ID) -> Bool {
        get { isGridVisible(page) }
        set { setGridVisible(newValue, for: page) }
    }

    /// Retains an available tab selection, otherwise prefers an available navigation entry,
    /// then the first available visible tab. Returns nil when no selectable tab is available.
    /// Grid placement has no effect. This does not mutate preferences or navigation state.
    public func resolvedSelection(_ selection: ID?, including includes: (ID) -> Bool = { _ in true }) -> ID? {
        if let selection, isTabVisible(selection), includes(selection) { return selection }
        return navigationPages.first { isTabVisible($0) && includes($0) }
            ?? tabOrder.first { isTabVisible($0) && includes($0) }
    }

    /// A deliberate permanent removal; availability filtering should not call this method.
    public mutating func remove(_ page: ID) {
        guard !navigationPages.contains(page) else { return }
        tabOrder.removeAll { $0 == page }
        gridPages.removeAll { $0 == page }
        hiddenTabs.remove(page)
        removedGridPages.removeAll { $0 == page }
    }

    /// Applies a sidebar's visible tabs, preserving the saved slots of unavailable pages.
    public mutating func setTabs(_ pages: [ID], availablePages: Set<ID>? = nil) {
        let editable = tabOrder.filter { availablePages?.contains($0) ?? true }
        let selected = unique(pages).filter(Set(editable).contains)
        hiddenTabs.subtract(editable)
        hiddenTabs.formUnion(Set(editable).subtracting(selected))
        tabOrder = replacingSubset(in: tabOrder, with: selected + editable.filter { !selected.contains($0) })
        restoreNavigation()
    }

    /// A presentation is also a snapshot for rejecting stale settings-list reorder callbacks.
    /// `includes` may exclude unavailable pages and tab-hidden dynamic shortcuts.
    public func presentation(tabLimit: Int? = nil, including includes: (ID) -> Bool = { _ in true }) -> TabPresentation {
        let pages = adjusted(tabOrder.filter(includes), limit: tabLimit)
        let tabs = pages.filter(isTabVisible)
        let overflowStart = overflowStart(count: tabs.count, limit: tabLimit)
        return TabPresentation(pages: pages, tabs: tabs,
                               overflow: overflowStart.map { Array(tabs.dropFirst($0)) } ?? [],
                               sourceOrder: tabOrder, sourceHidden: hiddenTabs,
                               navigationPages: navigationPages, policy: navigationPolicy, limit: tabLimit)
    }

    /// Moves settings rows using SwiftUI/List destination semantics. Invalid or stale moves return false.
    @discardableResult public mutating func moveTabs(from offsets: IndexSet, to destination: Int,
                                                   in presentation: TabPresentation) -> Bool {
        guard presentation.sourceOrder == tabOrder, presentation.sourceHidden == hiddenTabs,
              presentation.navigationPages == navigationPages, presentation.policy == navigationPolicy,
              validMove(offsets, destination, count: presentation.pages.count) else { return false }
        let displayed = presentation.pages
        let included = Set(displayed)
        let saved = tabOrder.filter(included.contains)
        var proposed = moving(displayed, from: offsets, to: destination)
        guard proposed != displayed else { return false }
        guard let start = overflowStart(count: displayed.filter(isTabVisible).count, limit: presentation.limit),
              let anchor = navigationPage(in: displayed) else {
            tabOrder = replacingSubset(in: tabOrder, with: proposed)
            return true
        }

        let dragged = offsets.map { displayed[$0] }
        let moved = Set(dragged)
        let proposedTabs = proposed.filter(isTabVisible)
        if navigationPolicy == .anyVisible {
            // ChainOfCustody allows the other navigation entry to replace a dragged one.
            proposed = adjusted(proposed, limit: presentation.limit, moved: moved)
        } else if proposedTabs == displayed.filter(isTabVisible) {
            proposed = moving(saved, from: offsets, to: destination)
        } else {
            if !proposedTabs.prefix(start).contains(anchor), moved.contains(anchor) { return false }
            guard let target = proposed.firstIndex(where: moved.contains) else { return false }
            var reordered = saved.filter { !moved.contains($0) }
            let next = proposed.dropFirst(target + dragged.count).first { $0 != anchor }
            let insertion = next.flatMap { reordered.firstIndex(of: $0) } ?? reordered.endIndex
            reordered.insert(contentsOf: dragged, at: insertion)
            let slots = target..<(target + dragged.count)
            let preservesCrossed = dragged.allSatisfy { page in
                let before = Set(displayed.prefix { $0 != page })
                let after = Set(proposed.prefix { $0 != page })
                let stored = Set(reordered.prefix { $0 != page })
                let crossed = before.symmetricDifference(after).subtracting(hiddenTabs).subtracting([anchor])
                return crossed.allSatisfy { after.contains($0) == stored.contains($0) }
            }
            if preservesCrossed && adjusted(reordered, limit: presentation.limit)[slots].elementsEqual(dragged) {
                proposed = reordered
            } else {
                proposed = adjusted(proposed, limit: presentation.limit, moved: moved)
            }
        }
        let updated = replacingSubset(in: tabOrder, with: proposed)
        guard updated != tabOrder else { return false }
        tabOrder = updated
        return true
    }

    public func gridPages(availablePages: Set<ID>?) -> [ID] {
        gridPages.filter { availablePages?.contains($0) ?? true }
    }

    /// Commits a complete reorder of the displayed subset, retaining unavailable slots.
    @discardableResult public mutating func setGridOrder(_ pages: [ID], from initialOrder: [ID],
                                                           availablePages: Set<ID>? = nil) -> Bool {
        let current = gridPages(availablePages: availablePages)
        guard initialOrder == current, pages.count == current.count, Set(pages) == Set(current) else { return false }
        gridPages = replacingSubset(in: gridPages, with: pages)
        return true
    }

    public mutating func moveGridPage(_ page: ID, to target: ID) {
        guard let source = gridPages.firstIndex(of: page),
              let destination = gridPages.firstIndex(of: target) else { return }
        gridPages.remove(at: source)
        gridPages.insert(page, at: destination)
    }

    private mutating func restoreNavigation() {
        if navigationPage == nil, let fallback = fallbackNavigationPage { hiddenTabs.remove(fallback) }
    }

    private func navigationPage(in pages: [ID]) -> ID? {
        let included = Set(pages)
        return navigationPages.first { included.contains($0) && isTabVisible($0) }
    }

    private func adjusted(_ pages: [ID], limit: Int?, moved: Set<ID> = []) -> [ID] {
        guard let start = overflowStart(count: pages.filter(isTabVisible).count, limit: limit) else { return pages }
        let visibleIndices = pages.indices.filter { isTabVisible(pages[$0]) }
        let direct = Array(visibleIndices.prefix(start))
        let entries = navigationPolicy == .preferred ? navigationPage(in: pages).map { [$0] } ?? [] : navigationPages
        guard !direct.contains(where: { entries.contains(pages[$0]) }) else { return pages }
        let candidates = visibleIndices.dropFirst(start).filter { entries.contains(pages[$0]) }
        guard let entry = candidates.first(where: { !moved.contains(pages[$0]) }) ?? candidates.first,
              let displaced = direct.last(where: { !moved.contains(pages[$0]) }) ?? direct.last else { return pages }
        var result = pages
        result.swapAt(displaced, entry)
        return result
    }

    public struct TabPresentation: Equatable {
        public let pages: [ID]
        public let tabs: [ID]
        public let overflow: [ID]
        fileprivate let sourceOrder: [ID]
        fileprivate let sourceHidden: Set<ID>
        fileprivate let navigationPages: [ID]
        fileprivate let policy: SimplePageNavigationPolicy
        fileprivate let limit: Int?
    }

    public struct Snapshot: Equatable {
        public let tabOrder: [ID]
        public let hiddenTabs: Set<ID>
        public let gridPages: [ID]
        /// Explicit grid removals for identities that have no saved tab entry.
        public let removedGridPages: [ID]

        public init(tabOrder: [ID], hiddenTabs: Set<ID>, gridPages: [ID], removedGridPages: [ID] = []) {
            self.tabOrder = unique(tabOrder)
            self.hiddenTabs = hiddenTabs.intersection(tabOrder)
            self.gridPages = unique(gridPages)
            self.removedGridPages = unique(removedGridPages).filter { !tabOrder.contains($0) && !gridPages.contains($0) }
        }
    }
}

extension SimplePageLayout.Snapshot: Codable where ID: Codable {
    private enum CodingKeys: String, CodingKey {
        case tabOrder = "order", hiddenTabs = "hidden", gridPages = "launcherPages", removedGridPages
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(tabOrder: try values.decode([ID].self, forKey: .tabOrder),
                  hiddenTabs: try values.decode(Set<ID>.self, forKey: .hiddenTabs),
                  gridPages: try values.decode([ID].self, forKey: .gridPages),
                  removedGridPages: try values.decodeIfPresent([ID].self, forKey: .removedGridPages) ?? [])
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(tabOrder, forKey: .tabOrder)
        try values.encode(tabOrder.filter(hiddenTabs.contains), forKey: .hiddenTabs)
        try values.encode(gridPages, forKey: .gridPages)
        if !removedGridPages.isEmpty { try values.encode(removedGridPages, forKey: .removedGridPages) }
    }
}

extension SimplePageLayout {
    /// Reads the existing `-hidden,visible|tile,order` format used by AFT, NetUtils, and ChainOfCustody.
    /// The app decides which IDs are valid, including dynamic IDs not currently loaded.
    public init(legacyRawValue: String, defaults: Self, pageForID: (String) -> ID?,
                isLauncherPage: (ID) -> Bool, missingTilesFollowTabOrder: Bool = false) {
        self = defaults
        let sections = legacyRawValue.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        var restored: [ID] = []
        for token in sections.first?.split(separator: ",") ?? [] {
            let isHidden = token.hasPrefix("-")
            let name = isHidden ? token.dropFirst() : token
            guard let page = pageForID(String(name)), !restored.contains(page) else { continue }
            restored.append(page)
            if isHidden { hiddenTabs.insert(page) } else { hiddenTabs.remove(page) }
        }
        tabOrder = restored + tabOrder.filter { !restored.contains($0) }
        restoreNavigation()
        var tiles: [ID] = []
        var removed: [ID] = []
        var seen: Set<ID> = []
        if sections.count == 2 {
            for token in sections[1].split(separator: ",") {
                let isRemoved = token.hasPrefix("-")
                let name = isRemoved ? token.dropFirst() : token
                guard let page = pageForID(String(name)), isLauncherPage(page), seen.insert(page).inserted else { continue }
                if isRemoved { removed.append(page) } else { tiles.append(page) }
            }
        }
        let fallback = missingTilesFollowTabOrder
            ? tabOrder.filter(Set(defaults.gridPages).contains) + defaults.gridPages.filter { !tabOrder.contains($0) }
            : defaults.gridPages
        // With an explicit grid section, an omitted known page is an intentional removal.
        // Without it, older shared-order strings retain their default grid membership.
        let known = sections.count == 2 ? Set(restored).union(seen) : []
        gridPages = tiles + fallback.filter { !known.contains($0) }
        removedGridPages = unique(removed + defaults.removedGridPages.filter { !known.contains($0) })
            .filter { !tabOrder.contains($0) && !gridPages.contains($0) }
    }

    /// Encodes the legacy format without changing IDs or preference keys.
    /// IDs containing its delimiters require the Codable snapshot format instead.
    public func legacyRawValue(pageID: (ID) -> String) throws -> String {
        func checked(_ page: ID) throws -> String {
            let value = pageID(page)
            guard !value.isEmpty, !value.hasPrefix("-"), !value.contains(","), !value.contains("|"),
                  !value.contains("\n") else { throw SimplePageLayoutEncodingError.invalidLegacyIdentifier }
            return value
        }
        let tabs = try tabOrder.map { (hiddenTabs.contains($0) ? "-" : "") + (try checked($0)) }
        let tiles = try gridPages.map(checked) + removedGridPages.map { "-" + (try checked($0)) }
        return tabs.joined(separator: ",") + "|" + tiles.joined(separator: ",")
    }
}

public enum SimplePageLayoutEncodingError: Error { case invalidLegacyIdentifier }

extension SimplePageLayout: Sendable where ID: Sendable {}
extension SimplePageLayout.Snapshot: Sendable where ID: Sendable {}
extension SimplePageLayout.TabPresentation: Sendable where ID: Sendable {}

private func unique<ID: Hashable>(_ values: [ID]) -> [ID] {
    var seen: Set<ID> = []
    return values.filter { seen.insert($0).inserted }
}

private func overflowStart(count: Int, limit: Int?) -> Int? {
    guard let limit, limit > 1, count > limit else { return nil }
    return limit - 1
}

private func validMove(_ offsets: IndexSet, _ destination: Int, count: Int) -> Bool {
    !offsets.isEmpty && offsets.allSatisfy { (0..<count).contains($0) } && (0...count).contains(destination)
}

private func moving<ID>(_ pages: [ID], from offsets: IndexSet, to destination: Int) -> [ID] {
    let moved = offsets.map { pages[$0] }
    var result = pages.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
    result.insert(contentsOf: moved, at: destination - offsets.filter { $0 < destination }.count)
    return result
}

private func replacingSubset<ID: Hashable>(in saved: [ID], with pages: [ID]) -> [ID] {
    let included = Set(pages)
    var iterator = pages.makeIterator()
    return saved.map { page in included.contains(page) ? iterator.next() ?? page : page }
}
