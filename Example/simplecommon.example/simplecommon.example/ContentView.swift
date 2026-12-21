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
                NavigationLink("Pages integration", destination: PagesIntegrationView())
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

let demoPageTitles = [
    "calendar": "Calendar", "notes": "Notes", "items": "Items", "stopwatch": "Stopwatch",
    "documents": "Documents", "calculator": "Calculator", "pages": "Pages", "settings": "Settings"
]
let demoPageSymbols = [
    "calendar": "calendar", "notes": "note.text", "items": "shippingbox", "stopwatch": "stopwatch",
    "documents": "doc", "calculator": "plus.forwardslash.minus"
]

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
