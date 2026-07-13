import SwiftUI

@main
struct AIUsageMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // 用 MenuBarExtra 创建菜单栏图标（macOS 13+ API）
        MenuBarExtra {
            MenuPopoverView(
                onOpenReport: { appDelegate.openReport() },
                onOpenMimoLogin: { appDelegate.openLogin(provider: "mimo") },
                onOpenDeepSeekLogin: { appDelegate.openLogin(provider: "deepseek") },
                onOpenConfig: { appDelegate.openConfig() },
                onQuit: { NSApp.terminate(nil) }
            )
        } label: {
            Image(systemName: "chart.bar.fill")
        }

        // 保留空 Settings scene，避免 app 退出
        Settings {
            EmptyView()
        }
    }
}
