#if canImport(UIKit) && !os(tvOS) && !os(watchOS)
import SwiftUI

/// Settings rows that share the tab presentation's overflow and stale-reorder rules.
/// Supply the complete row, including its NavigationLink and app-specific icon.
public struct SimplePageSettingsSection<ID: Hashable, Row: View, Footer: View>: View {
    @Binding private var layout: SimplePageLayout<ID>
    @Environment(\.editMode) private var editMode
    @State private var rowsID = UUID()
    private let tabLimit: Int?
    private var includes: (ID, Bool) -> Bool
    private var showsEditButton = true
    private var move: ((IndexSet, Int, SimplePageLayout<ID>.TabPresentation) -> Bool)?
    private let title: Text
    private let row: (ID) -> Row
    private let footer: (SimplePageLayout<ID>.TabPresentation, Bool) -> Footer

    public init(layout: Binding<SimplePageLayout<ID>>, tabLimit: Int? = nil,
                including includes: @escaping (ID) -> Bool = { _ in true },
                title: Text? = nil, @ViewBuilder row: @escaping (ID) -> Row,
                @ViewBuilder footer: @escaping (SimplePageLayout<ID>.TabPresentation, Bool) -> Footer) {
        _layout = layout; self.tabLimit = tabLimit; self.includes = { id, _ in includes(id) }
        self.title = title ?? Text("Pages", bundle: .module); self.row = row
        self.footer = footer
        move = { offsets, destination, presentation in
            var updated = layout.wrappedValue
            guard updated.moveTabs(from: offsets, to: destination, in: presentation) else { return false }
            layout.wrappedValue = updated
            return true
        }
    }

    /// Creates a read-only section. Add onMove to dispatch reorder edits to a store/reducer.
    public init(layout: SimplePageLayout<ID>, tabLimit: Int? = nil,
                including includes: @escaping (ID) -> Bool = { _ in true },
                title: Text? = nil, @ViewBuilder row: @escaping (ID) -> Row,
                @ViewBuilder footer: @escaping (SimplePageLayout<ID>.TabPresentation, Bool) -> Footer) {
        self.init(layout: .constant(layout), tabLimit: tabLimit, including: includes,
                  title: title, row: row, footer: footer)
        move = nil
    }

    /// Replaces automatic binding edits. Return false to restore the displayed row order.
    /// Pass the presentation to layout.moveTabs inside the app's atomic edit transaction.
    /// Passing nil disables moving and the section's Edit button.
    public func onMove(perform action: ((IndexSet, Int, SimplePageLayout<ID>.TabPresentation) -> Bool)?) -> Self {
        var section = self
        section.move = action
        return section
    }

    /// Hide this section's button when the surrounding settings screen owns edit mode.
    public func pageSettingsEditButtonHidden(_ hidden: Bool = true) -> Self {
        var section = self
        section.showsEditButton = !hidden
        return section
    }

    /// Filter settings rows using both page identity and the current editing state.
    /// For example, dynamic shortcuts can appear only while editing.
    public func pageSettingsFilter(_ includes: @escaping (ID, Bool) -> Bool) -> Self {
        var section = self
        let previous = section.includes
        section.includes = { id, editing in previous(id, editing) && includes(id, editing) }
        return section
    }

    func commitMove(from offsets: IndexSet, to destination: Int,
                    in presentation: SimplePageLayout<ID>.TabPresentation, editing: Bool) -> Bool {
        guard layout.presentation(tabLimit: tabLimit, including: { includes($0, editing) }) == presentation else { return false }
        return move?(offsets, destination, presentation) ?? false
    }

    public var body: some View {
        let editing = editMode?.wrappedValue.isEditing == true
        let presentation = layout.presentation(tabLimit: tabLimit, including: { includes($0, editing) })
        Section {
            ForEach(presentation.pages, id: \.self) { page in
                HStack {
                    row(page)
                    if editing {
                        Spacer()
                        if !layout.isTabVisible(page) { Text("Not in Tab Bar", bundle: .module).foregroundStyle(.secondary) }
                        else if presentation.overflow.contains(page) { Text("More", bundle: .module).foregroundStyle(.secondary) }
                    }
                }
            }
            .onMove(perform: editing && move != nil ? { offsets, destination in
                if !commitMove(from: offsets, to: destination, in: presentation, editing: editing) { rowsID = UUID() }
            } : nil)
            .id(rowsID)
        } header: {
            HStack {
                if editing { Text("Tab Order", bundle: .module) } else { title }
                Spacer()
                if showsEditButton && move != nil { EditButton().buttonStyle(.borderless) }
            }
        } footer: {
            footer(presentation, editing)
        }
    }
}

extension SimplePageSettingsSection where Footer == EmptyView {
    public init(layout: Binding<SimplePageLayout<ID>>, tabLimit: Int? = nil,
                including includes: @escaping (ID) -> Bool = { _ in true },
                title: Text? = nil, @ViewBuilder row: @escaping (ID) -> Row) {
        self.init(layout: layout, tabLimit: tabLimit, including: includes, title: title, row: row,
                  footer: { _, _ in EmptyView() })
    }

    public init(layout: SimplePageLayout<ID>, tabLimit: Int? = nil,
                including includes: @escaping (ID) -> Bool = { _ in true },
                title: Text? = nil, @ViewBuilder row: @escaping (ID) -> Row) {
        self.init(layout: layout, tabLimit: tabLimit, including: includes, title: title, row: row,
                  footer: { _, _ in EmptyView() })
    }
}

/// Compatibility spelling; this control has always affected tab placement only.
@available(*, deprecated, message: "Use SimplePageTabVisibilityToggle; grid visibility is independent.")
public struct SimplePageVisibilityToggle<ID: Hashable>: View {
    private let page: ID
    private let layout: Binding<SimplePageLayout<ID>>
    private let label: Text?

    public init(_ page: ID, layout: Binding<SimplePageLayout<ID>>, label: Text? = nil) {
        self.page = page; self.layout = layout; self.label = label
    }

    public var body: some View { SimplePageTabVisibilityToggle(page, layout: layout, label: label) }
}
#endif
