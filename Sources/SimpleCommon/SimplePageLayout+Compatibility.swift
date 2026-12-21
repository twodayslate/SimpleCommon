import Foundation

// Keep source and storage compatibility while giving new call sites explicit placement names.
extension SimplePageLayout {
    @available(*, deprecated, message: "Use init(tabOrder:visibleTabs:gridPages:navigationPages:navigationPolicy:fallbackNavigationPage:).")
    public init(order: [ID], visible: Set<ID>, launcherPages: [ID],
                navigationPages: [ID] = [], navigationPolicy: SimplePageNavigationPolicy = .preferred,
                fallbackNavigationPage: ID? = nil) {
        self.init(tabOrder: order, visibleTabs: visible, gridPages: launcherPages,
                  navigationPages: navigationPages, navigationPolicy: navigationPolicy,
                  fallbackNavigationPage: fallbackNavigationPage)
    }

    @available(*, deprecated, renamed: "tabOrder")
    public var order: [ID] { tabOrder }
    @available(*, deprecated, renamed: "hiddenTabs")
    public var hidden: Set<ID> { hiddenTabs }
    @available(*, deprecated, renamed: "gridPages")
    public var launcherPages: [ID] { gridPages }
    @available(*, deprecated, renamed: "visibleTabs")
    public var visiblePages: [ID] { visibleTabs }
    @available(*, deprecated, message: "Use hiddenTabs, or filter tabOrder when an ordered array is needed.")
    public var hiddenPages: [ID] { tabOrder.filter { !isTabVisible($0) } }

    @available(*, deprecated, renamed: "isTabVisible(_:)")
    public func isVisible(_ page: ID) -> Bool { isTabVisible(page) }
    @available(*, deprecated, renamed: "canHideTab(_:)")
    public func canHide(_ page: ID) -> Bool { canHideTab(page) }
    @available(*, deprecated, renamed: "setTabVisible(_:for:)")
    @discardableResult public mutating func setVisible(_ visible: Bool, for page: ID) -> Bool {
        setTabVisible(visible, for: page)
    }
    @available(*, deprecated, renamed: "setGridVisible(_:for:)")
    public mutating func setOnLauncher(_ enabled: Bool, for page: ID) { setGridVisible(enabled, for: page) }
    @available(*, deprecated, renamed: "gridPages(availablePages:)")
    public func launcherPages(availablePages: Set<ID>?) -> [ID] { gridPages(availablePages: availablePages) }
    @available(*, deprecated, renamed: "setGridOrder(_:from:availablePages:)")
    @discardableResult public mutating func setLauncherOrder(_ pages: [ID], from initialOrder: [ID],
                                                           availablePages: Set<ID>? = nil) -> Bool {
        setGridOrder(pages, from: initialOrder, availablePages: availablePages)
    }
    @available(*, deprecated, renamed: "moveGridPage(_:to:)")
    public mutating func moveLauncherPage(_ page: ID, to target: ID) { moveGridPage(page, to: target) }
}

extension SimplePageLayout.Snapshot {
    @available(*, deprecated, message: "Use init(tabOrder:hiddenTabs:gridPages:).")
    public init(order: [ID], hidden: Set<ID>, launcherPages: [ID]) {
        self.init(tabOrder: order, hiddenTabs: hidden, gridPages: launcherPages)
    }
    @available(*, deprecated, renamed: "tabOrder")
    public var order: [ID] { tabOrder }
    @available(*, deprecated, renamed: "hiddenTabs")
    public var hidden: Set<ID> { hiddenTabs }
    @available(*, deprecated, renamed: "gridPages")
    public var launcherPages: [ID] { gridPages }
}
