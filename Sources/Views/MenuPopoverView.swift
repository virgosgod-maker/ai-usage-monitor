import SwiftUI

struct MenuPopoverView: View {
    let onOpenReport: () -> Void
    let onOpenMimoLogin: () -> Void
    let onOpenDeepSeekLogin: () -> Void
    let onOpenConfig: () -> Void
    let onQuit: () -> Void
    
    @State private var hoveredItem: String?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.blue)
                Text("AI Usage Monitor")
                    .font(.system(size: 13, weight: .semibold))
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)
            
            Divider()
            
            menuItem(id: "report", icon: "doc.text.magnifyingglass", title: "查看用量报告", shortcut: "⌘R", action: onOpenReport)
            
            Divider().padding(.horizontal, 10).padding(.vertical, 2)
            
            menuItem(id: "mimo", icon: "person.crop.circle", title: "MiMo 登录", action: onOpenMimoLogin)
            menuItem(id: "ds", icon: "person.crop.circle", title: "DeepSeek 登录", action: onOpenDeepSeekLogin)
            
            Divider().padding(.horizontal, 10).padding(.vertical, 2)
            
            menuItem(id: "config", icon: "gearshape", title: "配置", action: onOpenConfig)
            
            Divider().padding(.horizontal, 10).padding(.vertical, 2)
            
            menuItem(id: "quit", icon: "power", title: "退出", isDestructive: true, action: onQuit)
        }
        .padding(.bottom, 8)
        .frame(width: 230)
    }
    
    private func menuItem(id: String, icon: String, title: String, shortcut: String? = nil, isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 13))
                Spacer()
                if let shortcut = shortcut {
                    Text(shortcut)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .foregroundStyle(isDestructive ? .red : .primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
            .background(hoveredItem == id ? Color.blue.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .onHover { hovering in hoveredItem = hovering ? id : nil }
        .padding(.horizontal, 6)
    }
}
