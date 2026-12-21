//
//  simplecommon_exampleApp.swift
//  simplecommon.example
//
//  Created by Zachary Gorak on 10/25/22.
//

import SwiftUI

@main
struct simplecommon_exampleApp: App {
    var body: some Scene {
        WindowGroup {
            if #available(iOS 18.0, *), ProcessInfo.processInfo.arguments.contains("--pages-tab-navigation") {
                PagesTabNavigationDemo()
            } else if ProcessInfo.processInfo.arguments.contains("--pages-integration") {
                NavigationStack { PagesIntegrationView() }
            } else {
                ContentView()
            }
        }
    }
}
