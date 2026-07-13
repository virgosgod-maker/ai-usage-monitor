import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    var reportWindowController: NSWindowController?
    private var loginWindows: [String: NSWindowController] = [:]
    private var configWindowController: NSWindowController?
    private let permissionServer = AgentPermissionServer()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupPermissionServer()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePermissionWindowClosed(_:)),
            name: .permissionWindowClosed,
            object: nil
        )
    }

    // MARK: - Permission Server

    private func setupPermissionServer() {
        permissionServer.onPermissionRequest = { [weak self] permission in
            DispatchQueue.main.async {
                AgentPermissionWindowController.shared.showPermission(permission)
            }
        }

        do {
            try permissionServer.start()
            print("[AppDelegate] Permission server started on port \(permissionServer.port ?? 0)")
        } catch {
            print("[AppDelegate] Failed to start permission server: \(error)")
        }
    }

    @objc private func handlePermissionWindowClosed(_ notification: Notification) {
        guard let permissionId = notification.userInfo?["permissionId"] as? UUID else { return }
        if let permission = permissionServer.pendingPermissions.first(where: { $0.id == permissionId }) {
            permission.responseHandler?(PermissionDecision(behavior: "deny", message: "Window closed"))
            permissionServer.pendingPermissions.removeAll { $0.id == permissionId }
        }
    }

    // MARK: - Window Management

    func openReport() {
        if let wc = reportWindowController, wc.window?.isVisible == true {
            wc.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let hostingController = NSHostingController(rootView: ReportView())
        let window = NSWindow(contentViewController: hostingController)
        window.title = "AI 用量报告"
        window.setContentSize(NSSize(width: 1000, height: 680))
        window.minSize = NSSize(width: 780, height: 520)
        window.center()
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.backgroundColor = nil
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            self?.reportWindowController = nil
        }
        let wc = NSWindowController(window: window)
        reportWindowController = wc
        wc.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func openLogin(provider: String) {
        if let wc = loginWindows[provider], wc.window?.isVisible == true {
            wc.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let loginView = LoginWindowContent(provider: provider) { [weak self] key, value in
            ConfigManager.shared.updateKey(key, value: value)
            self?.loginWindows[provider]?.window?.close()
            self?.loginWindows.removeValue(forKey: provider)
            let alert = NSAlert()
            alert.messageText = provider == "mimo" ? "MiMo 登录" : "DeepSeek 登录"
            alert.informativeText = "登录成功，配置已保存"
            alert.alertStyle = .informational
            alert.addButton(withTitle: "确定")
            alert.runModal()
        }
        let hostingController = NSHostingController(rootView: loginView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = provider == "mimo" ? "MiMo 登录" : "DeepSeek 登录"
        window.setContentSize(NSSize(width: 600, height: 700))
        window.center()
        window.isReleasedWhenClosed = false
        let wc = NSWindowController(window: window)
        loginWindows[provider] = wc
        wc.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func openConfig() {
        if let wc = configWindowController, wc.window?.isVisible == true {
            wc.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let hostingController = NSHostingController(rootView: ConfigEditorView())
        let window = NSWindow(contentViewController: hostingController)
        window.title = "配置"
        window.setContentSize(NSSize(width: 560, height: 480))
        window.center()
        window.isReleasedWhenClosed = false
        let wc = NSWindowController(window: window)
        configWindowController = wc
        wc.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
