#if canImport(UIKit) && !os(tvOS) && !os(watchOS)
import SwiftUI

/// Settings rows that share the tab presentation's overflow and stale-reorder rules.
/// Supply the complete row, including its NavigationLink and app-specific icon.
public struct SimplePageSettingsSection<ID: Hashable, Row: View, Footer: View>: View {
    @Binding private var layout: SimplePageLayout<ID>
    @Environment(\.editMode) private var editMode
    @State private var rowsID = UUID()
    private let tabLimit: Int?
    private let includes: (ID) -> Bool
    private let title: Text
    private let row: (ID) -> Row
    private let footer: (SimplePageLayout<ID>.TabPresentation, Bool) -> Footer

    public init(layout: Binding<SimplePageLayout<ID>>, tabLimit: Int? = nil,
                including includes: @escaping (ID) -> Bool = { _ in true },
                title: Text? = nil, @ViewBuilder row: @escaping (ID) -> Row,
                @ViewBuilder footer: @escaping (SimplePageLayout<ID>.TabPresentation, Bool) -> Footer) {
        _layout = layout; self.tabLimit = tabLimit; self.includes = includes
        self.title = title ?? Text("Pages", bundle: .module); self.row = row
        self.footer = footer
    }

    public var body: some View {
        let presentation = layout.presentation(tabLimit: tabLimit, including: includes)
        let editing = editMode?.wrappedValue.isEditing == true
        Section {
            ForEach(presentation.pages, id: \.self) { page in
                HStack {
                    row(page)
                    if editing {
                        Spacer()
                        if !layout.isVisible(page) { Text("Hidden", bundle: .module).foregroundStyle(.secondary) }
                        else if presentation.overflow.contains(page) { Text("More", bundle: .module).foregroundStyle(.secondary) }
                    }
                }
            }
            .onMove(perform: editing ? { offsets, destination in
                var updated = layout
                guard updated.presentation(tabLimit: tabLimit, including: includes) == presentation,
                      updated.moveTabs(from: offsets, to: destination, in: presentation) else { rowsID = UUID(); return }
                layout = updated
            } : nil)
            .id(rowsID)
        } header: {
            HStack {
                if editing { Text("Tab Order", bundle: .module) } else { title }
                Spacer()
                EditButton().buttonStyle(.borderless)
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
}

/// Embed in the app's page-specific settings. The app supplies any explanatory footer.
public struct SimplePageVisibilityToggle<ID: Hashable>: View {
    @Binding private var layout: SimplePageLayout<ID>
    private let page: ID
    private let label: Text

    public init(_ page: ID, layout: Binding<SimplePageLayout<ID>>,
                label: Text? = nil) {
        self.page = page; _layout = layout; self.label = label ?? Text("Show in tab bar", bundle: .module)
    }

    public var body: some View {
        Toggle(isOn: Binding(get: { layout.isVisible(page) }, set: { layout.setVisible($0, for: page) })) { label }
            .disabled(layout.isVisible(page) && !layout.canHide(page))
    }
}
#endif
