import Foundation
import Combine

/// Manages billing configuration stored in `~/Library/Application Support/AIUsageMonitor/billing.txt`
/// Uses a simple key=value text format (same as the Clawd original).
final class ConfigManager: ObservableObject {
    static let shared = ConfigManager()
    
    // MARK: - Published config fields
    
    @Published var mimoCookie: String = ""
    @Published var deepseekAuthToken: String = ""
    @Published var deepseekCookie: String = ""
    @Published var mimoCurrentPlan: String = ""
    @Published var tabOrder: String = "mimo-plan,mimo-payg,deepseek"
    
    // Feature settings
    @Published var costAlertEnabled: Bool = false
    @Published var costAlertThreshold: Double = 10.0  // RMB
    @Published var autoRefreshEnabled: Bool = false
    @Published var autoRefreshInterval: TimeInterval = 300  // 5 minutes
    @Published var autoRefreshStartHour: Int = 9
    @Published var autoRefreshEndHour: Int = 22

    // Agent permission settings
    @Published var agentAutoApproveEnabled: Bool = false
    @Published var agentAutoApproveTools: [String] = []
    
    // Prices (RMB per million tokens)
    @Published var mimoPrices: [String: ModelPrices] = [
        "mimo-v2.5":     ModelPrices(cacheHit: 2,    cacheMiss: 100, output: 200),
        "mimo-v2.5-pro": ModelPrices(cacheHit: 2.5,  cacheMiss: 300, output: 600),
    ]
    @Published var deepseekPrices: [String: ModelPrices] = [
        "deepseek-v4-pro":   ModelPrices(cacheHit: 0.02, cacheMiss: 1.00, output: 2.00),
        "deepseek-v4-flash": ModelPrices(cacheHit: 0.02, cacheMiss: 1.00, output: 2.00),
    ]
    @Published var mimoPlans: [PlanInfo] = [
        PlanInfo(name: "Lite",     annualCost: 411.84),
        PlanInfo(name: "Standard", annualCost: 1045.44),
        PlanInfo(name: "Pro",      annualCost: 3474.24),
        PlanInfo(name: "Max",      annualCost: 6959.04),
    ]
    @Published var mimoPlanCredits: [String: Int] = [
        "Lite": 492, "Standard": 1320, "Pro": 4560, "Max": 9840
    ]
    
    // MARK: - Private
    
    private let fileManager = FileManager.default
    
    private var billingDir: URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("AIUsageMonitor")
    }
    
    private var billingFile: URL {
        billingDir.appendingPathComponent("billing.txt")
    }
    
    private init() {
        load()
    }
    
    // MARK: - Load / Save
    
    func load() {
        ensureFileExists()
        let kv = parseFile()
        
        mimoCookie = stripQuotes(kv["mimo_cookie"] ?? "")
        deepseekAuthToken = stripQuotes(kv["deepseek_auth_token"] ?? "")
        deepseekCookie = stripQuotes(kv["deepseek_cookie"] ?? "")
        mimoCurrentPlan = kv["mimo_current_plan"] ?? ""
        tabOrder = kv["tab_order"] ?? "mimo-plan,mimo-payg,deepseek"
        costAlertEnabled = kv["cost_alert_enabled"] == "true"
        costAlertThreshold = Double(kv["cost_alert_threshold"] ?? "10") ?? 10.0
        autoRefreshEnabled = kv["auto_refresh_enabled"] == "true"
        autoRefreshInterval = Double(kv["auto_refresh_interval"] ?? "300") ?? 300
        autoRefreshStartHour = Int(kv["auto_refresh_start_hour"] ?? "9") ?? 9
        autoRefreshEndHour = Int(kv["auto_refresh_end_hour"] ?? "22") ?? 22

        // Agent permission settings
        agentAutoApproveEnabled = kv["agent_auto_approve_enabled"] == "true"
        if let raw = kv["agent_auto_approve_tools"], let data = raw.data(using: .utf8),
           let parsed = try? JSONDecoder().decode([String].self, from: data) {
            agentAutoApproveTools = parsed
        }
        
        if let raw = kv["mimo_prices"], let data = raw.data(using: .utf8),
           let parsed = try? JSONDecoder().decode([String: ModelPrices].self, from: data) {
            mimoPrices = parsed
        }
        if let raw = kv["deepseek_prices"], let data = raw.data(using: .utf8),
           let parsed = try? JSONDecoder().decode([String: ModelPrices].self, from: data) {
            deepseekPrices = parsed
        }
        if let raw = kv["mimo_plans"], let data = raw.data(using: .utf8),
           let parsed = try? JSONDecoder().decode([PlanInfo].self, from: data) {
            mimoPlans = parsed
        }
        if let raw = kv["mimo_plan_credits"], let data = raw.data(using: .utf8),
           let parsed = try? JSONDecoder().decode([String: Int].self, from: data) {
            mimoPlanCredits = parsed
        }
    }
    
    func save() {
        ensureFileExists()
        var lines: [String] = []
        
        lines.append("# ── MiMo ──")
        lines.append("mimo_cookie=\(mimoCookie)")
        lines.append("")
        lines.append("# ── DeepSeek ──")
        lines.append("deepseek_auth_token=\(deepseekAuthToken)")
        lines.append("deepseek_cookie=\(deepseekCookie)")
        lines.append("")
        
        if let plansData = try? JSONEncoder().encode(mimoPlans),
           let plansStr = String(data: plansData, encoding: .utf8) {
            lines.append("# ── MiMo 套餐（元/年，除以12为月费）──")
            lines.append("mimo_plans=\(plansStr)")
            lines.append("")
        }
        if let creditsData = try? JSONEncoder().encode(mimoPlanCredits),
           let creditsStr = String(data: creditsData, encoding: .utf8) {
            lines.append("# ── MiMo 套餐积分容量（亿积分/年，除以12为月额度）──")
            lines.append("mimo_plan_credits=\(creditsStr)")
            lines.append("")
        }
        lines.append("# ── 当前套餐名称（可选，留空则自动判断）──")
        lines.append("mimo_current_plan=\(mimoCurrentPlan)")
        lines.append("")
        
        if let pricesData = try? JSONEncoder().encode(mimoPrices),
           let pricesStr = String(data: pricesData, encoding: .utf8) {
            lines.append("# ── 模型价格（元/百万Token）──")
            lines.append("mimo_prices=\(pricesStr)")
        }
        if let dsPricesData = try? JSONEncoder().encode(deepseekPrices),
           let dsPricesStr = String(data: dsPricesData, encoding: .utf8) {
            lines.append("deepseek_prices=\(dsPricesStr)")
        }
        lines.append("")
        lines.append("")
        lines.append("# ── 功能设置 ──")
        lines.append("cost_alert_enabled=\(costAlertEnabled)")
        lines.append("cost_alert_threshold=\(costAlertThreshold)")
        lines.append("auto_refresh_enabled=\(autoRefreshEnabled)")
        lines.append("auto_refresh_interval=\(autoRefreshInterval)")
        lines.append("auto_refresh_start_hour=\(autoRefreshStartHour)")
        lines.append("auto_refresh_end_hour=\(autoRefreshEndHour)")
        lines.append("")
        lines.append("# ── Tab 显示顺序 ──")
        lines.append("tab_order=\(tabOrder)")
        lines.append("")
        lines.append("# ── Agent 权限设置 ──")
        lines.append("agent_auto_approve_enabled=\(agentAutoApproveEnabled)")
        if let toolsData = try? JSONEncoder().encode(agentAutoApproveTools),
           let toolsStr = String(data: toolsData, encoding: .utf8) {
            lines.append("agent_auto_approve_tools=\(toolsStr)")
        }
        lines.append("")
        
        let content = lines.joined(separator: "\n")
        try? content.write(to: billingFile, atomically: true, encoding: .utf8)
    }
    
    /// Update a single key in the billing file (in-place, preserving other content).
    func updateKey(_ key: String, value: String) {
        ensureFileExists()
        guard let content = try? String(contentsOf: billingFile, encoding: .utf8) else { return }
        var lines = content.components(separatedBy: "\n")
        var found = false
        for i in lines.indices {
            let trimmed = lines[i].trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("\(key)=") {
                lines[i] = "\(key)=\(value)"
                found = true
                break
            }
        }
        if !found {
            lines.append("\(key)=\(value)")
        }
        try? lines.joined(separator: "\n").write(to: billingFile, atomically: true, encoding: .utf8)
        
        // Update published properties
        DispatchQueue.main.async { [weak self] in
            switch key {
            case "mimo_cookie": self?.mimoCookie = value
            case "deepseek_auth_token": self?.deepseekAuthToken = value
            case "deepseek_cookie": self?.deepseekCookie = value
            case "mimo_current_plan": self?.mimoCurrentPlan = value
            case "agent_auto_approve_enabled": self?.agentAutoApproveEnabled = (value == "true")
            case "agent_auto_approve_tools":
                if let data = value.data(using: .utf8),
                   let parsed = try? JSONDecoder().decode([String].self, from: data) {
                    self?.agentAutoApproveTools = parsed
                }
            default: break
            }
        }
    }
    
    // MARK: - Parsed accessors
    
    var mimoCommonHeaders: [String: String] {
        [
            "Accept": "*/*",
            "Accept-Language": "zh",
            "Cookie": mimoCookie,
            "Origin": "https://platform.xiaomimimo.com",
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/148.0.0.0 Safari/537.36",
            "x-timezone": "Asia/Shanghai",
        ]
    }
    
    var mimoPh: String {
        let pattern = #"api-platform_ph="?([^";]+)"?"#
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: mimoCookie, range: NSRange(mimoCookie.startIndex..., in: mimoCookie)),
           let range = Range(match.range(at: 1), in: mimoCookie) {
            return String(mimoCookie[range])
        }
        return ""
    }
    
    var orderedTabs: [ReportTab] {
        let ids = tabOrder.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        let all: [String: ReportTab] = [
            "mimo-plan": ReportTab(id: "mimo-plan", label: "MiMo 套餐", icon: "📦"),
            "mimo-payg": ReportTab(id: "mimo-payg", label: "MiMo 按量", icon: "💰"),
            "deepseek":  ReportTab(id: "deepseek",  label: "DeepSeek",  icon: "🔮"),
        ]
        return ids.compactMap { all[$0] }
    }
    
    func calcMimoCredits(model: String, cacheHit: Int, cacheMiss: Int, output: Int) -> Double {
        let prices = mimoPrices[model]
        return (Double(cacheHit) * (prices?.cacheHit ?? 0.02)
             + Double(cacheMiss) * (prices?.cacheMiss ?? 1.0)
             + Double(output)  * (prices?.output ?? 2.0)) / 1_000_000
    }
    
    /// 每积分单价（元/积分），基于当前套餐
    var mimoCostPerCredit: Double {
        let planName = mimoCurrentPlan.isEmpty ? detectPlan() : mimoCurrentPlan
        guard let plan = mimoPlans.first(where: { $0.name == planName }),
              let annualCredits = mimoPlanCredits[planName] else { return 0 }
        let monthlyCost = plan.annualCost / 12
        let monthlyCredits = Double(annualCredits) / 12  // 亿积分/月
        return monthlyCredits > 0 ? monthlyCost / (monthlyCredits * 1e8) : 0
    }
    
    /// 自动判断当前套餐
    private func detectPlan() -> String {
        let sorted = mimoPlanCredits.sorted { $0.value > $1.value }
        for (name, annualCredits) in sorted {
            let monthlyCredits = Double(annualCredits) / 12
            // 这里用一个粗略判断，实际会在 ViewModel 里用 tokenUsage 来判断
            if monthlyCredits > 0 { return name }
        }
        return sorted.last?.key ?? ""
    }
    
    func calcDeepSeekCost(model: String, cacheHit: Int, cacheMiss: Int, output: Int) -> Double {
        let prices = deepseekPrices[model]
        return Double(cacheHit) / 1_000_000 * (prices?.cacheHit ?? 0.02)
             + Double(cacheMiss) / 1_000_000 * (prices?.cacheMiss ?? 1.0)
             + Double(output)  / 1_000_000 * (prices?.output ?? 2.0)
    }
    
    // MARK: - Private helpers
    
    private func ensureFileExists() {
        try? fileManager.createDirectory(at: billingDir, withIntermediateDirectories: true)
        if !fileManager.fileExists(atPath: billingFile.path) {
            try? defaultBillingText().write(to: billingFile, atomically: true, encoding: .utf8)
        }
    }
    
    private func parseFile() -> [String: String] {
        guard let content = try? String(contentsOf: billingFile, encoding: .utf8) else { return [:] }
        var result: [String: String] = [:]
        for line in content.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            if let idx = trimmed.firstIndex(of: "=") {
                let key = String(trimmed[trimmed.startIndex..<idx]).trimmingCharacters(in: .whitespaces)
                let val = String(trimmed[trimmed.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
                result[key] = val
            }
        }
        return result
    }
    
    private func stripQuotes(_ s: String) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespaces)
        if (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"")) ||
           (trimmed.hasPrefix("'") && trimmed.hasSuffix("'")) {
            return String(trimmed.dropFirst().dropLast())
        }
        return trimmed
    }
    
    private func defaultBillingText() -> String {
        """
        # ── MiMo ──
        mimo_cookie=
        
        # ── DeepSeek ──
        deepseek_auth_token=
        deepseek_cookie=
        
        # ── MiMo 套餐（元/年，除以12为月费）──
        mimo_plans=[{"name":"Lite","annual":411.84},{"name":"Standard","annual":1045.44},{"name":"Pro","annual":3474.24},{"name":"Max","annual":6959.04}]
        
        # ── MiMo 套餐积分容量（亿积分/年，除以12为月额度）──
        mimo_plan_credits={"Lite":492,"Standard":1320,"Pro":4560,"Max":9840}
        
        # ── 当前套餐名称（可选，留空则自动判断）──
        mimo_current_plan=
        
        # ── 模型价格（元/百万Token，一般无需修改）──
        mimo_prices={"mimo-v2.5":{"cacheHit":2,"cacheMiss":100,"output":200},"mimo-v2.5-pro":{"cacheHit":2.5,"cacheMiss":300,"output":600}}
        deepseek_prices={"deepseek-v4-pro":{"cacheHit":0.02,"cacheMiss":1.0,"output":2.0},"deepseek-v4-flash":{"cacheHit":0.02,"cacheMiss":1.0,"output":2.0}}
        
        # ── 功能设置 ──
        cost_alert_enabled=false
        cost_alert_threshold=10
        auto_refresh_enabled=false
        auto_refresh_interval=300
        auto_refresh_start_hour=9
        auto_refresh_end_hour=22
        
        # ── Tab 显示顺序 ──
        tab_order=mimo-plan,mimo-payg,deepseek
        
        """
    }
}

// MARK: - ModelPrices Codable

