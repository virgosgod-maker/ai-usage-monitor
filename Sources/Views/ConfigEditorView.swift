import SwiftUI

struct ConfigEditorView: View {
    @StateObject private var config = ConfigManager.shared
    @State private var mimoCookie = ""
    @State private var deepseekToken = ""
    @State private var deepseekCookie = ""
    @State private var mimoCurrentPlan = ""
    @State private var agentAutoApproveEnabled = false
    @State private var agentAutoApproveToolsText = ""
    @State private var saved = false

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("MiMo Cookie", text: $mimoCookie, axis: .vertical)
                        .lineLimit(3...6)
                        .font(.system(.caption, design: .monospaced))

                    Picker("当前套餐", selection: $mimoCurrentPlan) {
                        Text("自动判断").tag("")
                        ForEach(config.mimoPlans, id: \.name) { plan in
                            Text("\(plan.name) (¥\(String(format: "%.0f", plan.monthlyCost))/月)").tag(plan.name)
                        }
                    }
                } header: {
                    Label("MiMo", systemImage: "m.circle.fill")
                }

                Section {
                    SecureField("Auth Token", text: $deepseekToken)
                        .font(.system(.caption, design: .monospaced))
                    TextField("DeepSeek Cookie", text: $deepseekCookie, axis: .vertical)
                        .lineLimit(3...6)
                        .font(.system(.caption, design: .monospaced))
                } header: {
                    Label("DeepSeek", systemImage: "d.circle.fill")
                }

                Section {
                    Toggle("启用自动放行", isOn: $agentAutoApproveEnabled)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("自动放行工具列表")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        TextEditor(text: $agentAutoApproveToolsText)
                            .font(.system(.caption, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .background(Color.black.opacity(0.05))
                            .cornerRadius(6)
                            .frame(minHeight: 60)

                        Text("每行一个工具名，使用 * 表示全部放行")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                } header: {
                    Label("Agent 权限", systemImage: "lock.shield")
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("配置说明")
                            .font(.caption)
                            .fontWeight(.medium)

                        Text("1. 在 ~/.claude/settings.json 中添加 hook 配置：")
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        codeBlock("""
                        "PermissionRequest": [{
                          "matcher": "",
                          "hooks": [{
                            "type": "http",
                            "url": "http://127.0.0.1:23333/permission",
                            "timeout": 600
                          }]
                        }]
                        """)

                        Text("2. 启用后，Claude Code 的权限请求将自动批准")
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        Text("3. 点击「始终」按钮可将工具添加到自动放行列表")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 8)
                }
            }
            .formStyle(.grouped)
            
            // Bottom bar
            HStack(spacing: 10) {
                Button { saveConfig() } label: { Label("保存", systemImage: "checkmark.circle.fill") }
                    .buttonStyle(.borderedProminent)
                
                Button { openConfigFile() } label: { Label("打开文件", systemImage: "doc.text") }
                    .buttonStyle(.bordered)
                
                if saved {
                    Label("已保存", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green).font(.callout)
                        .transition(.opacity)
                }
                Spacer()
            }
            .padding(16)
        }
        .frame(minWidth: 520, minHeight: 400)
        .onAppear { loadCurrentValues() }
    }
    
    private func loadCurrentValues() {
        mimoCookie = config.mimoCookie
        deepseekToken = config.deepseekAuthToken
        deepseekCookie = config.deepseekCookie
        mimoCurrentPlan = config.mimoCurrentPlan
        agentAutoApproveEnabled = config.agentAutoApproveEnabled
        agentAutoApproveToolsText = config.agentAutoApproveTools.joined(separator: "\n")
    }

    private func saveConfig() {
        config.mimoCookie = mimoCookie
        config.deepseekAuthToken = deepseekToken
        config.deepseekCookie = deepseekCookie
        config.mimoCurrentPlan = mimoCurrentPlan
        config.agentAutoApproveEnabled = agentAutoApproveEnabled
        config.agentAutoApproveTools = agentAutoApproveToolsText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        config.save()
        withAnimation { saved = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation { saved = false } }
    }

    /// 代码块视图
    private func codeBlock(_ text: String) -> some View {
        Text(text)
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(.primary)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.05))
            .cornerRadius(6)
            .textSelection(.enabled)
    }
    
    private func openConfigFile() {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("AIUsageMonitor/billing.txt")
        if !FileManager.default.fileExists(atPath: url.path) { config.save() }
        NSWorkspace.shared.open(url)
    }
}
