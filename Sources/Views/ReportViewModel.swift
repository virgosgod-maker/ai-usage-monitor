import SwiftUI
import Combine

/// View model for the report view. Loads and caches report data per tab.
@MainActor
final class ReportViewModel: ObservableObject {
    @Published var loadState: ReportLoadState = .idle
    @Published var timeRange: TimeRange = .week7
    
    // MiMo Plan data
    @Published var mimoPlanTokenUsage: TokenUsage?
    @Published var mimoPlanBalance: Double = 0
    @Published var mimoPlanChartData: ChartData?
    @Published var mimoPlanTotalCost: Double = 0
    @Published var mimoPlanDailyAvg: Double = 0
    @Published var mimoPlanHitRate: Double = 0
    @Published var mimoPlanMonthlyEstimate: Double = 0
    @Published var mimoPlanUsedCost: Double = 0
    @Published var mimoPlanCostPerCredit: Double = 0
    @Published var mimoPlanTotalCostRMB: Double = 0
    @Published var mimoPlanDailyCostRMB: Double = 0
    @Published var mimoPlanDaysRemaining: Int? = nil
    @Published var mimoPlanInsight: InsightData?
    @Published var mimoPlanAnomalies: [Anomaly] = []
    
    // MiMo PayG data
    @Published var mimoPaygBalance: Double = 0
    @Published var mimoPaygChartData: ChartData?
    @Published var mimoPaygTotalCost: Double = 0
    @Published var mimoPaygDailyAvg: Double = 0
    @Published var mimoPaygHitRate: Double = 0
    @Published var mimoPaygMonthlyEstimate: Double = 0
    @Published var mimoPaygInsight: InsightData?
    @Published var mimoPaygAnomalies: [Anomaly] = []
    
    // DeepSeek data
    @Published var deepseekBalance: Double = 0
    @Published var deepseekChartData: ChartData?
    @Published var deepseekTotalCost: Double = 0
    @Published var deepseekDailyAvg: Double = 0
    @Published var deepseekHitRate: Double = 0
    @Published var deepseekMonthlyEstimate: Double = 0
    @Published var deepseekInsight: InsightData?
    @Published var deepseekAnomalies: [Anomaly] = []
    
    private let network = NetworkService.shared
    private let config = ConfigManager.shared
    

    /// Release memory for non-active tabs.
    private func clearNonActiveTab(keeping keepTab: String) {
        if keepTab != "mimo-plan" {
            mimoPlanChartData = nil; mimoPlanTokenUsage = nil
            mimoPlanInsight = nil; mimoPlanAnomalies = []
        }
        if keepTab != "mimo-payg" {
            mimoPaygChartData = nil
            mimoPaygInsight = nil; mimoPaygAnomalies = []
        }
        if keepTab != "deepseek" {
            deepseekChartData = nil
            deepseekInsight = nil; deepseekAnomalies = []
        }
    }

    func loadTab(_ tabId: String) {
        clearNonActiveTab(keeping: tabId)
        loadState = .loading
        Task {
            do {
                switch tabId {
                case "mimo-plan":
                    try await loadMimoPlan()
                case "mimo-payg":
                    try await loadMimoPayg()
                case "deepseek":
                    try await loadDeepSeek()
                default:
                    break
                }
                loadState = .loaded
                NotificationManager.shared.checkCostAlert(
                    mimoPlanTotal: mimoPlanTotalCost,
                    mimoPaygTotal: mimoPaygTotalCost,
                    deepseekTotal: deepseekTotalCost
                )
            } catch {
                loadState = .error(error.localizedDescription)
            }
        }
    }
    
    func refreshCurrentTab(_ tabId: String) {
        loadTab(tabId)
    }
    
    // MARK: - MiMo Plan
    
    private func loadMimoPlan() async throws {
        guard !config.mimoCookie.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw ConfigError.missingMimoCookie
        }
        
        let now = Date()
        let cal = Calendar.current
        let y = cal.component(.year, from: now)
        let mo = cal.component(.month, from: now)
        let monthStr = "\(y)-\(String(format: "%02d", mo))"
        
        // Fetch data in parallel
        async let balanceTask = network.fetchMimoBalance()
        async let usageTask = network.fetchMimoTokenUsage()
        async let currentDataTask = network.fetchMimoPlanData(year: y, month: mo)
        
        let (balance, tokenUsage, currentData) = try await (balanceTask, usageTask, currentDataTask)
        
        // Fetch previous month
        var allData = currentData
        let prevMo = mo == 1 ? 12 : mo - 1
        let prevY = mo == 1 ? y - 1 : y
        if let prevData = try? await network.fetchMimoPlanData(year: prevY, month: prevMo) {
            allData = prevData + allData
        }
        
        let agg = network.aggregate(records: allData, monthStr: monthStr)
        let cd = network.buildChartData(dailyData: agg.dailyData, modelData: agg.modelData, timeRange: timeRange)
        
        // Compute workdays
        let today = cal.component(.day, from: now)
        var workdays = 0
        for d in 1...today {
            let dow = cal.component(.weekday, from: cal.date(from: DateComponents(year: y, month: mo, day: d))!)
            if dow != 1 && dow != 7 { workdays += 1 }
        }
        let daysPassed = max(workdays, 1)
        let dailyAvg = agg.totalCost / Double(daysPassed)
        
        // Hit rate (from recent 7 days)
        var totalHit = 0, totalMiss = 0
        for i in 0..<7 {
            let d = dateStr(i)
            if let day = agg.dailyData[d] {
                totalHit += day.cacheHit
                totalMiss += day.cacheMiss
            }
        }
        let hitRate = (totalHit + totalMiss) > 0 ? Double(totalHit) / Double(totalHit + totalMiss) * 100 : 0
        
        // Peak day
        var peakDay = "", peakCost: Double = 0
        for i in 0..<7 {
            let d = dateStr(i)
            if let day = agg.dailyData[d], day.cost > peakCost {
                peakCost = day.cost
                peakDay = String(d.suffix(5))
            }
        }
        
        // Total requests
        let totalRequests = cd.sortedDays.reduce(0) { $0 + $1.1.requests }
        
        // 积分→费用换算
        let currentCreditsYi = Double(tokenUsage.totalUsed) / 1e8
        let currentPlanName = config.mimoCurrentPlan
        let planCredits = config.mimoPlanCredits
        let plans = config.mimoPlans
        
        var matchedPlanName = currentPlanName
        if matchedPlanName.isEmpty {
            let sorted = planCredits.sorted { $0.value > $1.value }
            for (name, annualCredits) in sorted {
                let monthlyCredits = Double(annualCredits) / 12
                if currentCreditsYi <= monthlyCredits {
                    matchedPlanName = name
                    break
                }
            }
            if matchedPlanName.isEmpty, let first = sorted.last {
                matchedPlanName = first.key
            }
        }
        
        let planInfo = plans.first { $0.name == matchedPlanName }
        let monthlyPlanCost = planInfo?.monthlyCost ?? 0
        let annualCredits = Double(planCredits[matchedPlanName] ?? 0)
        let monthlyCredits = annualCredits / 12
        // 每积分单价 → 积分换算人民币
        let costPerCredit = monthlyPlanCost > 0 && monthlyCredits > 0
            ? monthlyPlanCost / (monthlyCredits * 1e8)
            : 0
        let usedCost = Double(tokenUsage.totalUsed) * costPerCredit
        
        // 剩余积分和预计可用天数
        let dailyTokenAvg = Double(tokenUsage.totalUsed) / Double(daysPassed)
        let remainingTokens = tokenUsage.totalLimit - tokenUsage.totalUsed
        let daysRemaining = dailyTokenAvg > 0 ? remainingTokens > 0 ? Int(Double(remainingTokens) / dailyTokenAvg) : 0 : nil
        
        mimoPlanBalance = balance
        mimoPlanTokenUsage = tokenUsage
        mimoPlanChartData = cd
        mimoPlanTotalCost = agg.totalCost      // RMB（agg 已是 RMB）
        mimoPlanUsedCost = agg.totalCost       // RMB（来自 API 数据汇总）
        mimoPlanCostPerCredit = costPerCredit
        mimoPlanTotalCostRMB = agg.totalCost
        mimoPlanDailyCostRMB = dailyAvg
        mimoPlanDailyAvg = dailyAvg
        mimoPlanHitRate = hitRate
        mimoPlanMonthlyEstimate = dailyAvg * 22
        mimoPlanDaysRemaining = daysRemaining
        mimoPlanAnomalies = network.detectAnomalies(dailyData: agg.dailyData, modelData: agg.modelData, totalCost: agg.totalCost)
        
        // Insight
        var thisWeekCost: Double = 0, lastWeekCost: Double = 0
        for i in 0..<7 {
            thisWeekCost += agg.dailyData[dateStr(i)]?.cost ?? 0
            lastWeekCost += agg.dailyData[dateStr(i + 7)]?.cost ?? 0
        }
        let weekChange = lastWeekCost > 0 ? (thisWeekCost - lastWeekCost) / lastWeekCost * 100 : (thisWeekCost > 0 ? 9999 : 0)
        mimoPlanInsight = InsightData(
            weekChange: weekChange,
            weekTrend: weekChange > 5 ? .up : weekChange < -5 ? .down : .neutral,
            avgCostPerRequest: totalRequests > 0 ? agg.totalCost / Double(totalRequests) : 0,
            hitRate: hitRate,
            peakDay: peakDay,
            peakCost: peakCost
        )
    }
    
    // MARK: - MiMo PayG
    
    private func loadMimoPayg() async throws {
        guard !config.mimoCookie.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw ConfigError.missingMimoCookie
        }
        
        let now = Date()
        let cal = Calendar.current
        let y = cal.component(.year, from: now)
        let mo = cal.component(.month, from: now)
        let monthStr = "\(y)-\(String(format: "%02d", mo))"
        
        async let balanceTask = network.fetchMimoBalance()
        async let currentDataTask = network.fetchMimoPaygData(year: y, month: mo)
        
        let (balance, currentData) = try await (balanceTask, currentDataTask)
        
        var allData = currentData
        let prevMo = mo == 1 ? 12 : mo - 1
        let prevY = mo == 1 ? y - 1 : y
        if let prevData = try? await network.fetchMimoPaygData(year: prevY, month: prevMo) {
            allData = prevData + allData
        }
        
        let agg = network.aggregate(records: allData, monthStr: monthStr)
        let cd = network.buildChartData(dailyData: agg.dailyData, modelData: agg.modelData, timeRange: timeRange)
        
        let today = cal.component(.day, from: now)
        var workdays = 0
        for d in 1...today {
            let dow = cal.component(.weekday, from: cal.date(from: DateComponents(year: y, month: mo, day: d))!)
            if dow != 1 && dow != 7 { workdays += 1 }
        }
        let daysPassed = max(workdays, 1)
        let dailyAvg = agg.totalCost / Double(daysPassed)
        
        var totalHit = 0, totalMiss = 0
        for i in 0..<7 {
            if let day = agg.dailyData[dateStr(i)] {
                totalHit += day.cacheHit
                totalMiss += day.cacheMiss
            }
        }
        let hitRate = (totalHit + totalMiss) > 0 ? Double(totalHit) / Double(totalHit + totalMiss) * 100 : 0
        
        var peakDay = "", peakCost: Double = 0
        for i in 0..<7 {
            let d = dateStr(i)
            if let day = agg.dailyData[d], day.cost > peakCost {
                peakCost = day.cost
                peakDay = String(d.suffix(5))
            }
        }
        
        let totalRequests = cd.sortedDays.reduce(0) { $0 + $1.1.requests }
        
        mimoPaygBalance = balance
        mimoPaygChartData = cd
        mimoPaygTotalCost = agg.totalCost
        mimoPaygDailyAvg = dailyAvg
        mimoPaygHitRate = hitRate
        mimoPaygMonthlyEstimate = dailyAvg * 22
        mimoPaygAnomalies = network.detectAnomalies(dailyData: agg.dailyData, modelData: agg.modelData, totalCost: agg.totalCost)
        
        var thisWeekCost: Double = 0, lastWeekCost: Double = 0
        for i in 0..<7 {
            thisWeekCost += agg.dailyData[dateStr(i)]?.cost ?? 0
            lastWeekCost += agg.dailyData[dateStr(i + 7)]?.cost ?? 0
        }
        let weekChange = lastWeekCost > 0 ? (thisWeekCost - lastWeekCost) / lastWeekCost * 100 : (thisWeekCost > 0 ? 9999 : 0)
        mimoPaygInsight = InsightData(
            weekChange: weekChange,
            weekTrend: weekChange > 5 ? .up : weekChange < -5 ? .down : .neutral,
            avgCostPerRequest: totalRequests > 0 ? agg.totalCost / Double(totalRequests) : 0,
            hitRate: hitRate,
            peakDay: peakDay,
            peakCost: peakCost
        )
    }
    
    // MARK: - DeepSeek
    
    private func loadDeepSeek() async throws {
        guard !config.deepseekAuthToken.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw ConfigError.missingDeepSeekToken
        }
        
        let now = Date()
        let cal = Calendar.current
        let y = cal.component(.year, from: now)
        let mo = cal.component(.month, from: now)
        let monthStr = "\(y)-\(String(format: "%02d", mo))"
        let today = now.toISODateString()
        
        async let balanceTask = network.fetchDeepSeekBalance()
        async let currentDataTask = network.fetchDeepSeekData(year: y, month: mo)
        
        let (balance, currentData) = try await (balanceTask, currentDataTask)
        
        var allData = currentData.filter { $0.date <= today }
        let prevMo = mo == 1 ? 12 : mo - 1
        let prevY = mo == 1 ? y - 1 : y
        if let prevData = try? await network.fetchDeepSeekData(year: prevY, month: prevMo) {
            allData = prevData.filter { $0.date <= today } + allData
        }
        
        let agg = network.aggregate(records: allData, monthStr: monthStr)
        let cd = network.buildChartData(dailyData: agg.dailyData, modelData: agg.modelData, timeRange: timeRange)
        
        let dayCount = cal.component(.day, from: now)
        var workdays = 0
        for d in 1...dayCount {
            let dow = cal.component(.weekday, from: cal.date(from: DateComponents(year: y, month: mo, day: d))!)
            if dow != 1 && dow != 7 { workdays += 1 }
        }
        let daysPassed = max(workdays, 1)
        let dailyAvg = agg.totalCost / Double(daysPassed)
        
        var totalHit = 0, totalMiss = 0
        for i in 0..<7 {
            if let day = agg.dailyData[dateStr(i)] {
                totalHit += day.cacheHit
                totalMiss += day.cacheMiss
            }
        }
        let hitRate = (totalHit + totalMiss) > 0 ? Double(totalHit) / Double(totalHit + totalMiss) * 100 : 0
        
        var peakDay = "", peakCost: Double = 0
        for i in 0..<7 {
            let d = dateStr(i)
            if let day = agg.dailyData[d], day.cost > peakCost {
                peakCost = day.cost
                peakDay = String(d.suffix(5))
            }
        }
        
        let totalRequests = cd.sortedDays.reduce(0) { $0 + $1.1.requests }
        
        deepseekBalance = balance
        deepseekChartData = cd
        deepseekTotalCost = agg.totalCost
        deepseekDailyAvg = dailyAvg
        deepseekHitRate = hitRate
        deepseekMonthlyEstimate = dailyAvg * 22
        deepseekAnomalies = network.detectAnomalies(dailyData: agg.dailyData, modelData: agg.modelData, totalCost: agg.totalCost)
        
        var thisWeekCost: Double = 0, lastWeekCost: Double = 0
        for i in 0..<7 {
            thisWeekCost += agg.dailyData[dateStr(i)]?.cost ?? 0
            lastWeekCost += agg.dailyData[dateStr(i + 7)]?.cost ?? 0
        }
        let weekChange = lastWeekCost > 0 ? (thisWeekCost - lastWeekCost) / lastWeekCost * 100 : (thisWeekCost > 0 ? 9999 : 0)
        deepseekInsight = InsightData(
            weekChange: weekChange,
            weekTrend: weekChange > 5 ? .up : weekChange < -5 ? .down : .neutral,
            avgCostPerRequest: totalRequests > 0 ? agg.totalCost / Double(totalRequests) : 0,
            hitRate: hitRate,
            peakDay: peakDay,
            peakCost: peakCost
        )
    }
}

// MARK: - Errors

enum ConfigError: LocalizedError {
    case missingMimoCookie
    case missingDeepSeekToken
    
    var errorDescription: String? {
        switch self {
        case .missingMimoCookie:
            return "请先配置 MiMo Cookie\n点击菜单栏 → MiMo 登录，或在配置文件中填入"
        case .missingDeepSeekToken:
            return "请先配置 DeepSeek Auth Token\n点击菜单栏 → DeepSeek 登录，或在配置文件中填入"
        }
    }
}

// MARK: - Date helper

extension Date {
    func toISODateString() -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: self)
    }
}
