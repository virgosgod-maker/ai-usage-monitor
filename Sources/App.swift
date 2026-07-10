import SwiftUI

@main
struct AIUsageMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        // Menu bar app — no main window scene needed.
        // All windows are managed programmatically in AppDelegate.
        Settings {
            EmptyView()
        }
    }
}
