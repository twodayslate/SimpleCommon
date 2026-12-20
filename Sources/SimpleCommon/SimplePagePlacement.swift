import SwiftUI

extension Binding {
    /// Projects tab placement, preserving the binding's transaction and the layout's navigation rules.
    public func tabVisibility<ID: Hashable>(for page: ID) -> Binding<Bool> where Value == SimplePageLayout<ID> {
        self[tabVisibility: page]
    }

    /// Projects Pages grid placement independently of tab placement.
    public func gridVisibility<ID: Hashable>(for page: ID) -> Binding<Bool> where Value == SimplePageLayout<ID> {
        self[gridVisibility: page]
    }
}

/// A tab-placement switch. Hiding a tab does not hide its Pages grid entry.
public struct SimplePageTabVisibilityToggle: View {
    @Binding private var isOn: Bool
    private let canHide: Bool
    private let label: Text

    public init(isOn: Binding<Bool>, canHide: Bool = true, label: Text? = nil) {
        _isOn = isOn; self.canHide = canHide
        self.label = label ?? Text("Show in tab bar", bundle: .module)
    }

    public init<ID: Hashable>(_ page: ID, layout: Binding<SimplePageLayout<ID>>, label: Text? = nil) {
        self.init(isOn: layout.tabVisibility(for: page), canHide: layout.wrappedValue.canHideTab(page), label: label)
    }

    /// Dispatch an edit to an app-owned store/reducer. Supply its current value on each update.
    public init(isOn: Bool, canHide: Bool = true, label: Text? = nil, onChange: @escaping (Bool) -> Void) {
        self.init(isOn: Binding(get: { isOn }, set: onChange), canHide: canHide, label: label)
    }

    public var body: some View {
        Toggle(isOn: $isOn) { label }
            .disabled(isOn && !canHide)
    }
}

/// A Pages grid placement switch. Tab placement and tab ordering are unchanged.
public struct SimplePageGridVisibilityToggle: View {
    @Binding private var isOn: Bool
    private let label: Text

    public init(isOn: Binding<Bool>, label: Text? = nil) {
        _isOn = isOn; self.label = label ?? Text("Show in Pages grid", bundle: .module)
    }

    public init<ID: Hashable>(_ page: ID, layout: Binding<SimplePageLayout<ID>>, label: Text? = nil) {
        self.init(isOn: layout.gridVisibility(for: page), label: label)
    }

    public init(isOn: Bool, label: Text? = nil, onChange: @escaping (Bool) -> Void) {
        self.init(isOn: Binding(get: { isOn }, set: onChange), label: label)
    }

    public var body: some View { Toggle(isOn: $isOn) { label } }
}

/// A standard action for a SwiftUI contextMenu or Menu. The app owns persistence.
public struct SimplePageTabVisibilityButton: View {
    @Binding private var isOn: Bool
    private let canHide: Bool

    public init(isOn: Binding<Bool>, canHide: Bool = true) { _isOn = isOn; self.canHide = canHide }

    public init<ID: Hashable>(_ page: ID, layout: Binding<SimplePageLayout<ID>>) {
        self.init(isOn: layout.tabVisibility(for: page), canHide: layout.wrappedValue.canHideTab(page))
    }

    public init(isOn: Bool, canHide: Bool = true, onChange: @escaping (Bool) -> Void) {
        self.init(isOn: Binding(get: { isOn }, set: onChange), canHide: canHide)
    }

    public var body: some View {
        Button { isOn.toggle() } label: {
            Label {
                if isOn { Text("Remove from Tab Bar", bundle: .module) }
                else { Text("Add to Tab Bar", bundle: .module) }
            } icon: { Image(systemName: isOn ? "minus" : "plus") }
        }
        .disabled(isOn && !canHide)
    }
}

/// A standard grid-placement action, independent of tab placement and navigation protection.
public struct SimplePageGridVisibilityButton: View {
    @Binding private var isOn: Bool

    public init(isOn: Binding<Bool>) { _isOn = isOn }

    public init<ID: Hashable>(_ page: ID, layout: Binding<SimplePageLayout<ID>>) {
        self.init(isOn: layout.gridVisibility(for: page))
    }

    public init(isOn: Bool, onChange: @escaping (Bool) -> Void) {
        self.init(isOn: Binding(get: { isOn }, set: onChange))
    }

    public var body: some View {
        Button { isOn.toggle() } label: {
            Label {
                if isOn { Text("Remove from Pages Grid", bundle: .module) }
                else { Text("Add to Pages Grid", bundle: .module) }
            } icon: { Image(systemName: isOn ? "minus" : "plus") }
        }
    }
}

/// Tab placement and a localized explanation when the last navigation entry cannot be hidden.
/// Titles are app-supplied Text so localization, custom bundles, and dynamic names are preserved.
public struct SimplePageTabVisibilitySection<ID: Hashable>: View {
    @Binding private var layout: SimplePageLayout<ID>
    private let page: ID
    private let isOn: Binding<Bool>
    private let label: Text?
    private let title: (ID) -> Text

    public init(_ page: ID, layout: Binding<SimplePageLayout<ID>>, label: Text? = nil,
                title: @escaping (ID) -> Text) {
        self.page = page; _layout = layout; isOn = layout.tabVisibility(for: page)
        self.label = label; self.title = title
    }

    /// Read state from a store and dispatch visibility edits instead of replacing its layout.
    public init(_ page: ID, layout: SimplePageLayout<ID>, label: Text? = nil,
                onChange: @escaping (Bool) -> Void, title: @escaping (ID) -> Text) {
        self.page = page; _layout = .constant(layout)
        isOn = Binding(get: { layout.isTabVisible(page) }, set: onChange)
        self.label = label; self.title = title
    }

    public var body: some View {
        let alternatives = layout.navigationPages.filter { $0 != page }
        Section {
            SimplePageTabVisibilityToggle(isOn: isOn, canHide: layout.canHideTab(page), label: label)
        } footer: {
            SimplePageTabVisibilityFooter(
                isProtected: layout.isTabVisible(page) && !layout.canHideTab(page),
                pageTitle: title(page),
                alternativeTitle: alternatives.count == 1 ? alternatives.first.map(title) : nil)
        }
    }
}

private struct SimplePageTabVisibilityFooter: View {
    let isProtected: Bool
    let pageTitle: Text
    let alternativeTitle: Text?

    var body: some View {
        if isProtected {
            if let alternativeTitle {
                Text("Show \(alternativeTitle) in the tab bar to hide \(pageTitle).", bundle: .module,
                     comment: "First title is an alternative navigation entry; second is the protected entry.")
            } else {
                Text("Keep at least one navigation page in the tab bar.", bundle: .module)
            }
        }
    }
}
