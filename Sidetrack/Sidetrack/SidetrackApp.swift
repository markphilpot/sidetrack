//
//  SidetrackApp.swift
//  Sidetrack
//
//  Created by Mark Philpot on 4/25/26.
//

import SwiftUI

@main
struct SidetrackApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    // A SwiftUI App must declare a scene. This one is never presented — windows are
    // owned by MainWindowController — but the App gives us the default main menu,
    // which is what makes ⌘C/⌘V/⌘W work once the app flips to .regular.
    var body: some Scene {
        Settings { EmptyView() }
            .commands {
                // Nothing opens the Settings scene, so hide its ⌘, menu item.
                CommandGroup(replacing: .appSettings) { }
            }
    }
}
