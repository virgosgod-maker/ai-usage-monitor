import SwiftUI

struct ConfigEditorView: View {
    @StateObject private var config = ConfigManager.shared
    @State private var mimoCookie = ""
    @State private var deepseekToken = ""
    @State private var deepseekCookie = ""
    @State private var mimoCurrentPlan = ""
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
    }
    
    private func saveConfig() {
        config.mimoCookie = mimoCookie
        config.deepseekAuthToken = deepseekToken
        config.deepseekCookie = deepseekCookie
        config.mimoCurrentPlan = mimoCurrentPlan
        config.save()
        withAnimation { saved = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation { saved = false } }
    }
    
    private func openConfigFile() {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("AIUsageMonitor/billing.txt")
        if !FileManager.default.fileExists(atPath: url.path) { config.save() }
        NSWorkspace.shared.open(url)
    }
}
