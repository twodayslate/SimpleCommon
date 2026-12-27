import SimpleCommon
import SwiftUI
import UIKit

/// Exercises the grid inside an ordinary app-owned TabView and NavigationStack.
@available(iOS 18.0, *)
struct PagesTabNavigationDemo: View {
    @State private var selection = "pages"
    @State private var path: [Int] = []

    var body: some View {
        TabView(selection: $selection) {
            Tab("Pages", systemImage: "square.grid.2x2", value: "pages") {
                NavigationStack(path: $path) {
                    SimplePageGrid(Array(0..<60)) { page in
                        NavigationLink(value: page) {
                            SimplePageCard {
                                Image(systemName: "doc")
                            } title: {
                                Text("Page \(page)")
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("tab-page-\(page)")
                    }
                    .navigationTitle("Pages")
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationDestination(for: Int.self) { page in
                        Text("Page \(page) detail")
                            .accessibilityIdentifier("tab-page-detail")
                            .navigationTitle("Detail")
                    }
                }
            }

            Tab("Other", systemImage: "list.bullet", value: "other") {
                NavigationStack {
                    Text("Other tab")
                        .navigationTitle("Other")
                }
            }
        }
    }
}

enum PagesDemoWorkspace: String, CaseIterable, Identifiable {
    case personal = "Personal"
    case work = "Work"
    var id: Self { self }
}

enum PagesDemoCardStyle: String, CaseIterable, Identifiable {
    case button = "Buttons"
    case custom = "Custom controls"
    case plain = "Plain controls"
    case wholeCard = "Whole card"
    var id: Self { self }
}

@MainActor final class PagesDemoModel: ObservableObject {
    @Published private var layouts: [PagesDemoWorkspace: SimplePageLayout<String>] = [:]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, reset: Bool = false) {
        self.defaults = defaults
        for workspace in PagesDemoWorkspace.allCases {
            let key = "pages-demo.\(workspace.rawValue)"
            if reset { defaults.removeObject(forKey: key) }
            let initial = Self.initialLayout(workspace)
            if let data = defaults.data(forKey: key),
               let snapshot = try? JSONDecoder().decode(SimplePageLayout<String>.Snapshot.self, from: data) {
                layouts[workspace] = SimplePageLayout(restoring: snapshot, defaults: initial)
            } else {
                layouts[workspace] = initial
            }
        }
    }

    func layout(for workspace: PagesDemoWorkspace) -> SimplePageLayout<String> {
        layouts[workspace] ?? Self.initialLayout(workspace)
    }

    func setLayout(_ layout: SimplePageLayout<String>, for workspace: PagesDemoWorkspace) {
        layouts[workspace] = layout
        if let data = try? JSONEncoder().encode(layout.snapshot) {
            defaults.set(data, forKey: "pages-demo.\(workspace.rawValue)")
        }
    }

    private static func initialLayout(_ workspace: PagesDemoWorkspace) -> SimplePageLayout<String> {
        let cards = ["calendar", "notes", "items", "stopwatch", "documents", "calculator"]
        return SimplePageLayout(
            tabOrder: cards + ["pages", "settings"],
            visibleTabs: ["calendar", "notes", "items", "pages", "settings"],
            gridPages: workspace == .personal ? cards : Array(cards.reversed()),
            navigationPages: ["pages", "settings"]
        )
    }
}

struct PagesIntegrationView: View {
    @StateObject private var model = PagesDemoModel(reset: ProcessInfo.processInfo.arguments.contains("--reset-pages-demo"))
    @State private var workspace = PagesDemoWorkspace.personal
    @State private var style = PagesDemoCardStyle.button
    @State private var reordering = true
    @State private var settings = false
    @State private var selected: String?
    @State private var count = 3

    var body: some View {
        let scope = workspace
        let layout = Binding(
            get: { model.layout(for: scope) },
            set: { model.setLayout($0, for: scope) }
        )
        VStack(spacing: 0) {
            PagesDemoControls(workspace: $workspace, style: $style, reordering: $reordering)
            PagesDemoGrid(layout: layout, workspace: workspace, style: style, reordering: reordering, count: count,
                          select: { selected = $0 })
            PagesDemoStatus(layout: layout.wrappedValue, workspace: workspace)
        }
        .navigationTitle("Pages")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button { settings = true } label: { Label("Settings", systemImage: "gearshape") }
                .accessibilityIdentifier("page-settings")
            Button { count += 1 } label: { Label("Update Card Content", systemImage: "arrow.clockwise") }
                .accessibilityIdentifier("page-update-content")
        }
        .sheet(isPresented: $settings) {
            PagesDemoSettings(layout: layout, workspace: $workspace)
        }
        .alert("Opened \(selected.flatMap { demoPageTitles[$0] } ?? "page")", isPresented: Binding(
            get: { selected != nil }, set: { if !$0 { selected = nil } }
        )) { Button("OK") { selected = nil } }
    }
}

private struct PagesDemoControls: View {
    @Binding var workspace: PagesDemoWorkspace
    @Binding var style: PagesDemoCardStyle
    @Binding var reordering: Bool

    var body: some View {
        VStack {
            Picker("Workspace", selection: $workspace) {
                ForEach(PagesDemoWorkspace.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("page-workspace")
            HStack {
                Picker("Cards", selection: $style) {
                    ForEach(PagesDemoCardStyle.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("page-card-style")
                Spacer()
                Toggle("Reorder", isOn: $reordering)
                    .fixedSize()
                    .accessibilityIdentifier("page-reordering")
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }
}

private struct PagesDemoGrid: View {
    @Binding var layout: SimplePageLayout<String>
    let workspace: PagesDemoWorkspace
    let style: PagesDemoCardStyle
    let reordering: Bool
    let count: Int
    let select: (String) -> Void

    var body: some View {
        var configuration = SimplePageGridConfiguration()
        configuration.allowsReordering = reordering
        return SimplePageGrid(layout: $layout) { page in
            PagesDemoCard(page: page, style: style, count: count, action: { select(page) })
                .contextMenu {
                    SimplePageEditButton()
                    SimplePageTabVisibilityButton(page, layout: $layout)
                    SimplePageGridVisibilityButton(page, layout: $layout)
                }
        }
        .pageGridConfiguration(configuration)
        .pageGridRevision(workspace)
        .onSelect(perform: style == .wholeCard ? select : nil)
        .pageAccessibilityLabel { demoPageTitles[$0] ?? $0 }
        .pageAccessibilityIdentifier { "launch-page-\($0)" }
        .pageContextMenu { page in
            UIMenu(children: [
                SimplePageGridMenu.tabVisibility(isVisible: layout.isTabVisible(page), canHide: layout.canHideTab(page)) {
                    layout.setTabVisible($0, for: page)
                },
                SimplePageGridMenu.gridVisibility(isVisible: layout.isGridVisible(page)) {
                    layout.setGridVisible($0, for: page)
                }
            ])
        }
    }
}

private struct PagesDemoCard: View {
    let page: String
    let style: PagesDemoCardStyle
    let count: Int
    let action: () -> Void

    var body: some View {
        switch style {
        case .button:
            SimplePageGridButton(action: action) { PagesDemoCardContent(page: page, count: count) }
                .accessibilityIdentifier("launch-page-\(page)")
        case .custom:
            Button(action: action) {
                PagesDemoCardContent(page: page, count: count)
            }
            .buttonStyle(.plain)
            .pageGridReorderActions()
            .accessibilityAction(named: Text("Open page"), action)
            .accessibilityIdentifier("launch-page-\(page)")
        case .plain:
            Button(action: action) { PagesDemoCardContent(page: page, count: count) }
                .buttonStyle(.plain)
                .accessibilityAction(named: Text("Open page"), action)
                .accessibilityIdentifier("launch-page-\(page)")
        case .wholeCard:
            PagesDemoCardContent(page: page, count: count)
        }
    }
}

private struct PagesDemoCardContent: View {
    let page: String
    let count: Int

    var body: some View {
        SimplePageCard {
            Image(systemName: demoPageSymbols[page] ?? "square")
        } title: {
            Text(demoPageTitles[page] ?? page)
        } supplement: {
            if page == "items" { Text("\(count) active items") }
        }
    }
}

private struct PagesDemoStatus: View {
    let layout: SimplePageLayout<String>
    let workspace: PagesDemoWorkspace

    var body: some View {
        VStack(spacing: 2) {
            Text("\(workspace.rawValue) · \(layout.gridPages.count) cards")
                .accessibilityIdentifier("page-grid-order")
                .accessibilityValue(layout.gridPages.joined(separator: ","))
            Text("\(layout.presentation(tabLimit: 5).tabs.count) visible tabs")
                .accessibilityIdentifier("page-tab-order")
                .accessibilityValue(layout.presentation(tabLimit: 5).tabs.joined(separator: ","))
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(8)
    }
}

private struct PagesDemoSettings: View {
    @Binding var layout: SimplePageLayout<String>
    @Binding var workspace: PagesDemoWorkspace
    @Environment(\.dismiss) private var dismiss
    @State private var editMode = EditMode.inactive

    var body: some View {
        NavigationStack {
            List {
                Section("Workspace") {
                    Picker("Workspace", selection: $workspace) {
                        ForEach(PagesDemoWorkspace.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                SimplePageSettingsSection(layout: $layout, tabLimit: 5) { page in
                    NavigationLink {
                        PagesDemoPlacement(page: page, layout: $layout)
                    } label: {
                        Label(demoPageTitles[page] ?? page, systemImage: demoPageSymbols[page] ?? "square.grid.2x2")
                    }
                    .accessibilityIdentifier("settings-page-\(page)")
                } footer: { presentation, editing in
                    if editing && !presentation.overflow.isEmpty {
                        Text("Extra visible tabs appear under More. Card order is independent of tab order.")
                    }
                }
                .pageSettingsEditButtonHidden()
                .id(workspace)
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    EditButton().accessibilityIdentifier("page-settings-edit")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }.accessibilityIdentifier("page-settings-close")
                }
            }
        }
        .environment(\.editMode, $editMode)
    }
}

private struct PagesDemoPlacement: View {
    let page: String
    @Binding var layout: SimplePageLayout<String>

    var body: some View {
        List {
            SimplePageTabVisibilitySection(page, layout: $layout) { Text(demoPageTitles[$0] ?? $0) }
                .accessibilityIdentifier("page-tab-visibility")
            Section {
                SimplePageGridVisibilityToggle(page, layout: $layout)
                    .accessibilityIdentifier("page-grid-visibility")
            }
        }
        .navigationTitle(demoPageTitles[page] ?? page)
    }
}
