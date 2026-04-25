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

    var body: some Scene {
        Settings { EmptyView() }
    }
}
