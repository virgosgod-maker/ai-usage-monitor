import SwiftUI
import AppKit

/// Agent 权限窗口控制器
class AgentPermissionWindowController {
    static let shared = AgentPermissionWindowController()

    private var windows: [UUID: NSWindow] = [:]
    private let config = ConfigManager.shared

    private init() {}

    // MARK: - Show Permission Window

    /// 显示权限请求窗口
    func showPermission(_ permission: PendingPermission) {
        // 如果已有该权限的窗口，关闭它
        if let existing = windows[permission.id] {
            existing.close()
            windows.removeValue(forKey: permission.id)
        }

        // 根据权限类型选择视图
        let contentView: AnyView
        if permission.isElicitation {
            contentView = AnyView(ElicitationPermissionView(
                permission: permission,
                onAnswer: { [weak self] answers in
                    self?.handleElicitationAnswer(permission: permission, answers: answers)
                },
                onDecline: { [weak self] in
                    self?.handleDeny(permission: permission)
                }
            ))
        } else {
            contentView = AnyView(AgentPermissionView(
                permission: permission,
                onApprove: { [weak self] in
                    self?.handleApprove(permission: permission)
                },
                onDeny: { [weak self] in
                    self?.handleDeny(permission: permission)
                },
                onApproveAlways: { [weak self] in
                    self?.handleApproveAlways(permission: permission)
                }
            ))
        }

        let hostingController = NSHostingController(rootView: contentView)
        let window = createPermissionWindow(for: permission, contentViewController: hostingController)

        windows[permission.id] = window
        print("[AgentPermission] Showing popup for: \(permission.toolName)")
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFront(nil)

        // 播放通知声音
        NSSound.beep()
    }

    // MARK: - Window Creation

    /// 创建权限窗口
    private func createPermissionWindow(for permission: PendingPermission, contentViewController: NSViewController) -> NSWindow {
        let window = NSWindow(contentViewController: contentViewController)

        // 窗口属性
        window.title = "权限请求 - \(permission.toolName)"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.level = .statusBar
        window.isMovableByWindowBackground = true
        window.backgroundColor = NSColor.windowBackgroundColor
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]

        // 窗口大小
        let size = permission.isElicitation ? NSSize(width: 420, height: 400) : NSSize(width: 420, height: 250)
        window.setContentSize(size)

        // 居中显示
        window.center()

        // 设置代理以处理窗口关闭
        window.delegate = PermissionWindowDelegate.shared
        PermissionWindowDelegate.shared.register(window: window, permissionId: permission.id)

        // 超时自动关闭
        scheduleTimeout(for: permission, window: window)

        return window
    }

    // MARK: - Actions

    /// 处理批准
    private func handleApprove(permission: PendingPermission) {
        permission.responseHandler?(PermissionDecision(behavior: "allow", message: nil))
        closeWindow(for: permission)
    }

    /// 处理拒绝
    private func handleDeny(permission: PendingPermission) {
        permission.responseHandler?(PermissionDecision(behavior: "deny", message: "Denied by user"))
        closeWindow(for: permission)
    }

    /// 处理始终批准
    private func handleApproveAlways(permission: PendingPermission) {
        // 添加到始终允许列表
        let toolName = permission.toolName
        var allowedTools = config.agentAutoApproveTools
        if !allowedTools.contains(toolName) {
            allowedTools.append(toolName)
            config.agentAutoApproveTools = allowedTools
        }

        // 批准当前请求
        permission.responseHandler?(PermissionDecision(behavior: "allow", message: nil))
        closeWindow(for: permission)
    }

    /// 处理 elicitation 回答
    private func handleElicitationAnswer(permission: PendingPermission, answers: [String: String]) {
        // 构建 updatedInput
        var updatedInput = permission.request.toolInput.reduce(into: [String: Any]()) { result, pair in
            result[pair.key] = pair.value.value
        }
        updatedInput["answers"] = answers

        // 返回带 updatedInput 的响应
        permission.responseHandler?(PermissionDecision(
            behavior: "allow",
            message: nil,
            updatedInput: updatedInput
        ))
        closeWindow(for: permission)
    }

    // MARK: - Window Management

    /// 关闭窗口
    private func closeWindow(for permission: PendingPermission) {
        guard let window = windows[permission.id] else { return }

        // 淡出动画
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            window.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            window.close()
            self?.windows.removeValue(forKey: permission.id)
        }
    }

    /// 关闭所有窗口
    func closeAllWindows() {
        for (id, window) in windows {
            window.close()
            windows.removeValue(forKey: id)
        }
    }

    /// 关闭超时处理
    private func scheduleTimeout(for permission: PendingPermission, window: NSWindow) {
        DispatchQueue.main.asyncAfter(deadline: .now() + AgentServerConfig.permissionTimeout) { [weak self, weak window] in
            guard let window = window, window.isVisible else { return }
            self?.handleDeny(permission: permission)
        }
    }
}

// MARK: - Permission Window Delegate

/// 权限窗口代理，处理窗口关闭事件
class PermissionWindowDelegate: NSObject, NSWindowDelegate {
    static let shared = PermissionWindowDelegate()

    private var permissionIds: [NSWindow: UUID] = [:]

    private override init() {}

    func register(window: NSWindow, permissionId: UUID) {
        permissionIds[window] = permissionId
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let permissionId = permissionIds[window] else { return }

        permissionIds.removeValue(forKey: window)

        // 找到对应的权限并拒绝
        // 注意：这里需要通过 AppDelegate 或其他方式访问权限列表
        // 简化处理：直接通知关闭
        NotificationCenter.default.post(
            name: .permissionWindowClosed,
            object: nil,
            userInfo: ["permissionId": permissionId]
        )
    }
}

// MARK: - Notifications

extension Notification.Name {
    static let permissionWindowClosed = Notification.Name("permissionWindowClosed")
}
