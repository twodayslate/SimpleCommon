//
//  ContentView.swift
//  simplecommon.example
//
//  Created by Zachary Gorak on 10/25/22.
//

import SwiftUI
import SimpleCommon
import UIKit



struct ContentView: View {
    var body: some View {
        NavigationView {
            List {
                NavigationLink("Pages (SwiftUI)", destination: PagesDemoView())
                NavigationLink("Pages (UIKit)", destination: UIKitPagesDemo())
                NavigationLink("Test Mail", destination: MailTestView())
                NavigationLink("Test Share Sheet", destination: ShareSheetTestView())
                NavigationLink("Test TrackableScrollView", destination: TrackableScrollViewTestView())
                NavigationLink("Test SimplePanel", destination: SimplePanelTestView())
                NavigationLink("Test Color", destination: ColorTestView())
                NavigationLink("Test AppIcon", destination: AppIcon())
            }
        }
        .navigationViewStyle(.stack)
    }
}

private let demoPageTitles = [
    "calendar": "Calendar", "notes": "Notes", "items": "Items", "stopwatch": "Stopwatch",
    "documents": "Documents", "calculator": "Calculator", "pages": "Pages", "settings": "Settings"
]
private let demoPageSymbols = [
    "calendar": "calendar", "notes": "note.text", "items": "shippingbox", "stopwatch": "stopwatch",
    "documents": "doc", "calculator": "plus.forwardslash.minus"
]

private struct PagesDemoView: View {
    @State private var layout = SimplePageLayout(
        order: ["calendar", "notes", "items", "stopwatch", "documents", "calculator", "pages", "settings"],
        visible: ["calendar", "notes", "items", "stopwatch", "pages"],
        launcherPages: ["calendar", "notes", "items", "stopwatch", "documents", "calculator"],
        navigationPages: ["pages", "settings"]
    )
    @State private var selected: String?
    @State private var settings = false
    @State private var count = 3

    var body: some View {
        SimplePageGrid(layout.launcherPages, accessibilityLabel: { demoPageTitles[$0] ?? $0 },
                       accessibilityIdentifier: { "launch-page-\($0)" },
                       onSelect: { selected = $0 },
                       onReorder: { initial, proposed in layout.setLauncherOrder(proposed, from: initial) },
                       contextMenu: { page in
            UIMenu(children: [SimplePageGridMenu.tabVisibility(isVisible: layout.isVisible(page),
                                                              canHide: layout.canHide(page)) {
                layout.setVisible($0, for: page)
            }])
        }) { page in
            DemoPageCard(page: page, count: count)
        }
        .navigationTitle("Pages")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { settings = true } label: { Label("Settings", systemImage: "gearshape") }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { count += 1 } label: { Label("Update Card Content", systemImage: "arrow.clockwise") }
            }
        }
        .sheet(isPresented: $settings) {
            NavigationStack {
                List {
                    SimplePageSettingsSection(layout: $layout, tabLimit: 5) { page in
                        NavigationLink {
                            List { SimplePageVisibilityToggle(page, layout: $layout) }
                                .navigationTitle(demoPageTitles[page] ?? page)
                        } label: {
                            Label(demoPageTitles[page] ?? page, systemImage: demoPageSymbols[page] ?? "square.grid.2x2")
                        }
                    } footer: { presentation, editing in
                        if editing && !presentation.overflow.isEmpty {
                            Text("Extra visible tabs appear under More. The saved order is shared across devices.")
                        }
                    }
                }
                .navigationTitle("Settings")
                .toolbar { Button("Done") { settings = false } }
            }
        }
        .alert("Opened \(selected.flatMap { demoPageTitles[$0] } ?? "page")", isPresented: Binding(
            get: { selected != nil }, set: { if !$0 { selected = nil } }
        )) { Button("OK") { selected = nil } }
    }
}

private struct DemoPageCard: View {
    let page: String
    let count: Int

    var body: some View {
        SimplePageCard {
            Image(systemName: demoPageSymbols[page] ?? "square")
        } title: {
            Text(demoPageTitles[page] ?? page)
        } supplement: {
            if page == "items" {
                Text("\(count) active items").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

private struct UIKitPagesDemo: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        let grid = SimplePageGridView<String>()
        controller.view = grid
        grid.configureCell = { cell, page in
            cell.contentConfiguration = SimplePageCardContentConfiguration(title: demoPageTitles[page] ?? page,
                                                                           image: UIImage(systemName: demoPageSymbols[page] ?? "square"))
        }
        grid.pageAccessibilityLabel = { demoPageTitles[$0] ?? $0 }
        grid.onReorder = { _, _ in true }
        grid.onSelect = { [weak controller] page in
            let alert = UIAlertController(title: demoPageTitles[page] ?? page, message: "Opened from UIKit", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            controller?.present(alert, animated: true)
        }
        grid.apply(["calendar", "notes", "items", "stopwatch", "documents", "calculator"])
        return controller
    }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
