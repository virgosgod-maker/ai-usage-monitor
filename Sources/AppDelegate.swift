import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var reportWindowController: NSWindowController?
    private var loginWindows: [String: NSWindowController] = [:]
    private var configWindowController: NSWindowController?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        setupPopover()
    }
    
    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            if let img = NSImage(systemSymbolName: "chart.bar.fill", accessibilityDescription: "AI Usage") {
                img.isTemplate = true
                img.size = NSSize(width: 16, height: 16)
                button.image = img
            } else {
                button.title = "📊"
            }
            button.action = #selector(togglePopover)
            button.target = self
        }
    }
    
    private func setupPopover() {
        popover = NSPopover()
        popover.contentSize = NSSize(width: 240, height: 260)
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: MenuPopoverView(
            onOpenReport: { [weak self] in self?.openReport() },
            onOpenMimoLogin: { [weak self] in self?.openLogin(provider: "mimo") },
            onOpenDeepSeekLogin: { [weak self] in self?.openLogin(provider: "deepseek") },
            onOpenConfig: { [weak self] in self?.openConfig() },
            onQuit: { NSApp.terminate(nil) }
        ))
    }
    
    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
    
    func openReport() {
        popover.performClose(nil)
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
        window.backgroundColor = nil  // let system decide
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            self?.reportWindowController = nil
        }
        let wc = NSWindowController(window: window)
        reportWindowController = wc
        wc.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    
    func openLogin(provider: String) {
        popover.performClose(nil)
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
        popover.performClose(nil)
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
