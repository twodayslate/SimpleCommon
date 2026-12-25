import SwiftUI

extension View {
    /// Adds the enclosing page grid's Move Earlier/Later accessibility actions.
    /// Use this on a custom card's primary control. SimplePageGridButton includes it
    /// automatically. Outside a grid, or with whole-card accessibility, it adds no actions.
    @available(iOS 16.0, macCatalyst 16.0, tvOS 16.0, watchOS 9.0, *)
    public func pageGridReorderActions() -> some View {
        #if canImport(UIKit) && !os(tvOS) && !os(watchOS)
        modifier(SimplePageReorderActionsModifier())
        #else
        self
        #endif
    }
}

#if canImport(UIKit) && !os(tvOS) && !os(watchOS)
enum SimplePageReorderDirection: Int {
    case earlier = -1
    case later = 1
}

struct SimplePageReorderAction: Identifiable, Equatable {
    let direction: SimplePageReorderDirection
    let title: String
    var id: Int { direction.rawValue }
}

@MainActor protocol SimplePageReorderHandling: AnyObject {
    func movePage(_ page: AnyHashable, direction: SimplePageReorderDirection, revision: AnyHashable?) -> Bool
    func beginEditing(_ page: AnyHashable, revision: AnyHashable?) -> Bool
    func reorderActionsChanged(for context: SimplePageReorderContext)
}

/// A stable per-card reference keeps environment comparison independent of closures.
/// The handler remains weak, and checks current scope, order and permissions on invocation.
@MainActor final class SimplePageReorderContext: ObservableObject {
    @Published private(set) var actions: [SimplePageReorderAction]
    @Published private(set) var canEdit: Bool
    let page: AnyHashable
    let revision: AnyHashable?
    private(set) var usesSwiftUIReorderActions = false
    private weak var handler: SimplePageReorderHandling?
    private var pendingActions: [SimplePageReorderAction]?
    private var updateScheduled = false
    private var pendingCanEdit = false

    init(page: AnyHashable, revision: AnyHashable?, actions: [SimplePageReorderAction], canEdit: Bool, handler: SimplePageReorderHandling) {
        self.page = page; self.revision = revision; self.actions = actions; self.canEdit = canEdit; self.handler = handler
    }

    func update(_ actions: [SimplePageReorderAction], canEdit: Bool) {
        guard updateScheduled || self.actions != actions || self.canEdit != canEdit else { return }
        pendingActions = actions
        pendingCanEdit = canEdit
        guard !updateScheduled else { return }
        updateScheduled = true
        // A diffable completion can run inside updateUIViewController. Publish on
        // the next turn rather than mutating an observed object during that update.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.updateScheduled = false
            let actions = self.pendingActions
            self.pendingActions = nil
            if let actions, self.actions != actions { self.actions = actions }
            if self.canEdit != self.pendingCanEdit { self.canEdit = self.pendingCanEdit }
        }
    }

    func invalidate() {
        handler = nil
        update([], canEdit: false)
    }

    func setUsesSwiftUIReorderActions(_ usesActions: Bool) {
        guard usesSwiftUIReorderActions != usesActions else { return }
        usesSwiftUIReorderActions = usesActions
        handler?.reorderActionsChanged(for: self)
    }

    @discardableResult func beginEditing() -> Bool {
        handler?.beginEditing(page, revision: revision) ?? false
    }

    @discardableResult func perform(_ direction: SimplePageReorderDirection) -> Bool {
        handler?.movePage(page, direction: direction, revision: revision) ?? false
    }
}

/// Add this alongside visibility actions in a SwiftUI card's context menu.
@MainActor public struct SimplePageEditButton: View {
    @Environment(\.simplePageReorderContext) private var context

    public init() {}

    public var body: some View {
        if let context { SimplePageObservedEditButton(context: context) }
    }
}

private struct SimplePageObservedEditButton: View {
    @ObservedObject var context: SimplePageReorderContext

    var body: some View {
        if context.canEdit {
            Button { context.beginEditing() } label: {
                Label { Text("Edit Pages", bundle: .module) } icon: { Image(systemName: "square.grid.2x2") }
            }
        }
    }
}

private struct SimplePageReorderContextKey: EnvironmentKey {
    static let defaultValue: SimplePageReorderContext? = nil
}

private struct SimplePageReorderActionsHandledKey: EnvironmentKey {
    static let defaultValue: SimplePageReorderContext? = nil
}

/// Each hosted card reports adoption independently, including when its scope changes.
struct SimplePageReorderActionsPreferenceKey: PreferenceKey {
    static let defaultValue: [ObjectIdentifier: Bool] = [:]

    static func reduce(value: inout [ObjectIdentifier: Bool], nextValue: () -> [ObjectIdentifier: Bool]) {
        value.merge(nextValue(), uniquingKeysWith: { $0 || $1 })
    }
}

extension EnvironmentValues {
    var simplePageReorderContext: SimplePageReorderContext? {
        get { self[SimplePageReorderContextKey.self] }
        set { self[SimplePageReorderContextKey.self] = newValue }
    }

    var simplePageReorderActionsHandled: SimplePageReorderContext? {
        get { self[SimplePageReorderActionsHandledKey.self] }
        set { self[SimplePageReorderActionsHandledKey.self] = newValue }
    }
}

@available(iOS 16.0, macCatalyst 16.0, *)
private struct SimplePageReorderActionsModifier: ViewModifier {
    @Environment(\.simplePageReorderContext) private var context
    @Environment(\.simplePageReorderActionsHandled) private var handled

    @ViewBuilder func body(content: Content) -> some View {
        if let context, context !== handled {
            content.modifier(SimplePageObservedReorderActions(context: context))
                .environment(\.simplePageReorderActionsHandled, context)
                .preference(key: SimplePageReorderActionsPreferenceKey.self, value: [ObjectIdentifier(context): true])
        } else {
            content
        }
    }
}

@available(iOS 16.0, macCatalyst 16.0, *)
private struct SimplePageObservedReorderActions: ViewModifier {
    @ObservedObject var context: SimplePageReorderContext
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.accessibilityActions {
            if isEnabled {
                if context.canEdit {
                    Button { context.beginEditing() } label: { Text("Edit Pages", bundle: .module) }
                }
                ForEach(context.actions) { action in
                    Button(action.title) { context.perform(action.direction) }
                }
            }
        }
    }
}
#endif
