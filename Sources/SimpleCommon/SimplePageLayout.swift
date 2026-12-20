import Foundation

/// Which entry point must remain directly reachable when a tab bar overflows.
public enum SimplePageNavigationPolicy: String, Codable, Sendable {
    /// Prefer the first visible entry in `navigationPages` (for example, Pages before Settings).
    case preferred
    /// Any visible navigation entry may occupy a direct tab slot.
    case anyVisible
}

/// A persistable layout, independent of page metadata, navigation, and storage.
///
/// Use stable identities, including identities for temporarily unavailable pages. Filter
/// only when presenting a layout; subset edits retain the unavailable pages' saved slots.
public struct SimplePageLayout<ID: Hashable>: Equatable {
    public private(set) var order: [ID]
    public private(set) var hidden: Set<ID>
    public private(set) var launcherPages: [ID]
    public let navigationPages: [ID]
    public let navigationPolicy: SimplePageNavigationPolicy
    public let fallbackNavigationPage: ID?

    public init(
        order: [ID], visible: Set<ID>, launcherPages: [ID],
        navigationPages: [ID] = [], navigationPolicy: SimplePageNavigationPolicy = .preferred,
        fallbackNavigationPage: ID? = nil
    ) {
        self.order = unique(order + navigationPages)
        self.hidden = Set(self.order).subtracting(visible)
        self.launcherPages = unique(launcherPages)
        self.navigationPages = unique(navigationPages)
        self.navigationPolicy = navigationPolicy
        self.fallbackNavigationPage = fallbackNavigationPage.flatMap { navigationPages.contains($0) ? $0 : nil } ?? navigationPages.first
        restoreNavigation()
    }

    /// Restores saved state, adding newly introduced default pages without reviving removed tiles.
    public init(restoring snapshot: Snapshot, defaults: Self) {
        self = defaults
        let known = Set(snapshot.order + snapshot.launcherPages)
        order = unique(snapshot.order + defaults.order)
        hidden = snapshot.hidden.intersection(order)
            .union(defaults.hidden.subtracting(snapshot.order))
        launcherPages = unique(snapshot.launcherPages + defaults.launcherPages.filter { !known.contains($0) })
        restoreNavigation()
    }

    public var visiblePages: [ID] { order.filter(isVisible) }
    public var hiddenPages: [ID] { order.filter { !isVisible($0) } }
    public var navigationPage: ID? { navigationPages.first(where: isVisible) }
    public var snapshot: Snapshot { Snapshot(order: order, hidden: hidden, launcherPages: launcherPages) }

    public func isVisible(_ page: ID) -> Bool { order.contains(page) && !hidden.contains(page) }

    public func canHide(_ page: ID) -> Bool {
        !navigationPages.contains(page) || navigationPages.contains { $0 != page && isVisible($0) }
    }

    /// Showing an unregistered dynamic page pins it at the beginning of the saved tab order.
    @discardableResult public mutating func setVisible(_ visible: Bool, for page: ID) -> Bool {
        let previous = self
        if visible {
            if !order.contains(page) { order.insert(page, at: 0) }
            hidden.remove(page)
        } else if order.contains(page), canHide(page) {
            hidden.insert(page)
        }
        return self != previous
    }

    public mutating func setOnLauncher(_ enabled: Bool, for page: ID) {
        if enabled, !launcherPages.contains(page) { launcherPages.append(page) }
        if !enabled { launcherPages.removeAll { $0 == page } }
    }

    /// A deliberate permanent removal; availability filtering should not call this method.
    public mutating func remove(_ page: ID) {
        guard !navigationPages.contains(page) else { return }
        order.removeAll { $0 == page }
        launcherPages.removeAll { $0 == page }
        hidden.remove(page)
    }

    /// Applies a sidebar's visible tabs, preserving the saved slots of unavailable pages.
    public mutating func setTabs(_ pages: [ID], availablePages: Set<ID>? = nil) {
        let editable = order.filter { availablePages?.contains($0) ?? true }
        let selected = unique(pages).filter(Set(editable).contains)
        hidden.subtract(editable)
        hidden.formUnion(Set(editable).subtracting(selected))
        order = replacingSubset(in: order, with: selected + editable.filter { !selected.contains($0) })
        restoreNavigation()
    }

    /// A presentation is also a snapshot for rejecting stale settings-list reorder callbacks.
    /// `includes` may exclude unavailable pages and hidden dynamic shortcuts.
    public func presentation(tabLimit: Int? = nil, including includes: (ID) -> Bool = { _ in true }) -> TabPresentation {
        let pages = adjusted(order.filter(includes), limit: tabLimit)
        let tabs = pages.filter(isVisible)
        let overflowStart = overflowStart(count: tabs.count, limit: tabLimit)
        return TabPresentation(pages: pages, tabs: tabs,
                               overflow: overflowStart.map { Array(tabs.dropFirst($0)) } ?? [],
                               sourceOrder: order, sourceHidden: hidden,
                               navigationPages: navigationPages, policy: navigationPolicy, limit: tabLimit)
    }

    /// Moves settings rows using SwiftUI/List destination semantics. Invalid or stale moves return false.
    @discardableResult public mutating func moveTabs(from offsets: IndexSet, to destination: Int,
                                                   in presentation: TabPresentation) -> Bool {
        guard presentation.sourceOrder == order, presentation.sourceHidden == hidden,
              presentation.navigationPages == navigationPages, presentation.policy == navigationPolicy,
              validMove(offsets, destination, count: presentation.pages.count) else { return false }
        let displayed = presentation.pages
        let included = Set(displayed)
        let saved = order.filter(included.contains)
        var proposed = moving(displayed, from: offsets, to: destination)
        guard proposed != displayed else { return false }
        guard let start = overflowStart(count: displayed.filter(isVisible).count, limit: presentation.limit),
              let anchor = navigationPage else {
            order = replacingSubset(in: order, with: proposed)
            return true
        }

        let dragged = offsets.map { displayed[$0] }
        let moved = Set(dragged)
        let proposedTabs = proposed.filter(isVisible)
        if navigationPolicy == .anyVisible {
            // ChainOfCustody allows the other navigation entry to replace a dragged one.
            proposed = adjusted(proposed, limit: presentation.limit, moved: moved)
        } else if proposedTabs == displayed.filter(isVisible) {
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
                let crossed = before.symmetricDifference(after).subtracting(hidden).subtracting([anchor])
                return crossed.allSatisfy { after.contains($0) == stored.contains($0) }
            }
            if preservesCrossed && adjusted(reordered, limit: presentation.limit)[slots].elementsEqual(dragged) {
                proposed = reordered
            } else {
                proposed = adjusted(proposed, limit: presentation.limit, moved: moved)
            }
        }
        let updated = replacingSubset(in: order, with: proposed)
        guard updated != order else { return false }
        order = updated
        return true
    }

    public func launcherPages(availablePages: Set<ID>?) -> [ID] {
        launcherPages.filter { availablePages?.contains($0) ?? true }
    }

    /// Commits a complete reorder of the displayed subset, retaining unavailable slots.
    @discardableResult public mutating func setLauncherOrder(_ pages: [ID], from initialOrder: [ID],
                                                           availablePages: Set<ID>? = nil) -> Bool {
        let current = launcherPages(availablePages: availablePages)
        guard initialOrder == current, pages.count == current.count, Set(pages) == Set(current) else { return false }
        launcherPages = replacingSubset(in: launcherPages, with: pages)
        return true
    }

    public mutating func moveLauncherPage(_ page: ID, to target: ID) {
        guard let source = launcherPages.firstIndex(of: page),
              let destination = launcherPages.firstIndex(of: target) else { return }
        launcherPages.remove(at: source)
        launcherPages.insert(page, at: destination)
    }

    private mutating func restoreNavigation() {
        if navigationPage == nil, let fallback = fallbackNavigationPage { hidden.remove(fallback) }
    }

    private func adjusted(_ pages: [ID], limit: Int?, moved: Set<ID> = []) -> [ID] {
        guard let start = overflowStart(count: pages.filter(isVisible).count, limit: limit) else { return pages }
        let visibleIndices = pages.indices.filter { isVisible(pages[$0]) }
        let direct = Array(visibleIndices.prefix(start))
        let entries = navigationPolicy == .preferred ? navigationPage.map { [$0] } ?? [] : navigationPages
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
        public let order: [ID]
        public let hidden: Set<ID>
        public let launcherPages: [ID]

        public init(order: [ID], hidden: Set<ID>, launcherPages: [ID]) {
            self.order = unique(order)
            self.hidden = hidden.intersection(order)
            self.launcherPages = unique(launcherPages)
        }
    }
}

extension SimplePageLayout.Snapshot: Codable where ID: Codable {
    private enum CodingKeys: String, CodingKey { case order, hidden, launcherPages }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(order: try values.decode([ID].self, forKey: .order),
                  hidden: try values.decode(Set<ID>.self, forKey: .hidden),
                  launcherPages: try values.decode([ID].self, forKey: .launcherPages))
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(order, forKey: .order)
        try values.encode(order.filter(hidden.contains), forKey: .hidden)
        try values.encode(launcherPages, forKey: .launcherPages)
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
            if isHidden { hidden.insert(page) } else { hidden.remove(page) }
        }
        order = restored + order.filter { !restored.contains($0) }
        restoreNavigation()
        var tiles: [ID] = []
        if sections.count == 2 {
            for token in sections[1].split(separator: ",") {
                guard let page = pageForID(String(token)), isLauncherPage(page), !tiles.contains(page) else { continue }
                tiles.append(page)
            }
        }
        let fallback = missingTilesFollowTabOrder ? order.filter(Set(defaults.launcherPages).contains) : defaults.launcherPages
        launcherPages = tiles + fallback.filter { !tiles.contains($0) }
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
        let tabs = try order.map { (hidden.contains($0) ? "-" : "") + (try checked($0)) }
        return tabs.joined(separator: ",") + "|" + (try launcherPages.map(checked)).joined(separator: ",")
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
