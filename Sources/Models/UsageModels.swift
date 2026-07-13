import Foundation

// MARK: - Daily Usage Record

struct DailyUsageRecord: Identifiable {
    let id = UUID()
    let date: String          // "YYYY-MM-DD"
    let model: String
    let totalTokens: Int
    let cacheHit: Int
    let cacheMiss: Int
    let outputTokens: Int
    let requests: Int
    let cost: Double          // RMB
    let credits: Double       // 原始积分（MiMo Plan 专用，其他为0）
}

// MARK: - Aggregated Daily Data

struct DayAggregate {
    var cost: Double = 0       // RMB
    var credits: Double = 0    // 原始积分（MiMo Plan 专用）
    var requests: Int = 0
    var totalTokens: Int = 0
    var cacheHit: Int = 0
    var cacheMiss: Int = 0
    var outputTokens: Int = 0
    var official: Double = 0
}

// MARK: - Aggregated Model Data

struct ModelAggregate {
    var cacheHit: Int = 0
    var cacheMiss: Int = 0
    var outputTokens: Int = 0
    var requests: Int = 0
    var cost: Double = 0       // RMB
    var credits: Double = 0    // 原始积分（MiMo Plan 专用）
    var official: Double = 0
}

// MARK: - Aggregated Results

struct UsageAggregate {
    let dailyData: [String: DayAggregate]
    let modelData: [String: ModelAggregate]
    let totalCost: Double
}

// MARK: - Token Usage (for MiMo Plan)

struct TokenUsage {
    let totalLimit: Int       // raw token count
    let totalUsed: Int
    var percent: Double {
        guard totalLimit > 0 else { return 0 }
        return Double(totalUsed) / Double(totalLimit) * 100
    }
}

// MARK: - Chart Data

struct ChartData {
    let sortedDays: [(String, DayAggregate)]
    let modelEntries: [(String, ModelAggregate)]
    var chartLabels: [String] { sortedDays.map { String($0.0.suffix(5)) } }
    var chartCosts: [Double] { sortedDays.map { $0.1.cost } }
    var chartRequests: [Int] { sortedDays.map { $0.1.requests } }
    var modelNames: [String] { modelEntries.map { $0.0 } }
    var modelCosts: [Double] { modelEntries.map { $0.1.cost } }
}

// MARK: - Tab Definition

struct ReportTab: Identifiable {
    let id: String            // "mimo-plan" | "mimo-payg" | "deepseek"
    let label: String
    let icon: String
}

// MARK: - Anomaly

struct Anomaly {
    enum Level { case warning, info }
    let type: String
    let level: Level
    let message: String
}

// MARK: - Insight Data

struct InsightData {
    let weekChange: Double    // percentage
    let weekTrend: TrendDirection
    let avgCostPerRequest: Double
    let hitRate: Double
    let peakDay: String
    let peakCost: Double
}

struct TokenInsightData {
    let weekTokenChange: Double
    let weekTokenTrend: TrendDirection
    let avgRequestTokens: Double
    let hitRate: Double
    let peakDay: String
    let peakTokens: Double
}

enum TrendDirection {
    case up, down, neutral
}

// MARK: - Time Range

enum TimeRange: String, CaseIterable {
    case week7 = "7天"
    case week14 = "14天"
    case month30 = "30天"
    case thisMonth = "本月"
    
    var days: Int {
        switch self {
        case .week7: return 7
        case .week14: return 14
        case .month30: return 30
        case .thisMonth: return 0  // special: calendar month
        }
    }
}

// MARK: - Login State

enum LoginState {
    case idle
    case loading
    case success(String)
    case failure(String)
}

// MARK: - Report Load State

enum ReportLoadState: Equatable {
    case idle
    case loading
    case loaded
    case error(String)
}

// MARK: - Price Config

struct ModelPrices: Codable {
    let cacheHit: Double    // per million tokens
    let cacheMiss: Double
    let output: Double
}

struct PlanInfo: Codable {
    let name: String
    let annualCost: Double  // RMB/year
    var monthlyCost: Double { annualCost / 12 }
}

// MARK: - MiMo API Response Models

struct MimoUsageItem: Codable {
    let date: String?
    let model: String?
    let totalToken: Int?
    let inputHitToken: Int?
    let inputMissToken: Int?
    let outputToken: Int?
    let requestCount: Int?
    let consumedAmount: String?
}

struct MimoUsageResponse: Codable {
    let code: Int?
    let message: String?
    let data: [MimoUsageItem]?
}

struct MimoBalanceResponse: Codable {
    let code: Int?
    let data: MimoBalanceData?
}

struct MimoBalanceData: Codable {
    let balance: String?
}

struct MimoTokenUsageResponse: Codable {
    let code: Int?
    let data: MimoTokenUsageData?
}

struct MimoTokenUsageData: Codable {
    let usage: MimoTokenUsage?
}

struct MimoTokenUsage: Codable {
    let items: [MimoTokenUsageItem]?
}

struct MimoTokenUsageItem: Codable {
    let limit: Int?
    let used: Int?
}

// MARK: - DeepSeek API Response Models

struct DeepSeekTokenResponse: Codable {
    let code: Int?
    let data: DeepSeekTokenData?
}

struct DeepSeekTokenData: Codable {
    let biz_data: DeepSeekBizData?
}

struct DeepSeekBizData: Codable {
    let days: [DeepSeekDay]?
    let normal_wallets: [DeepSeekWallet]?
    
    // Flexible init: handle biz_data as object or other shapes
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        days = try container.decodeIfPresent([DeepSeekDay].self, forKey: .days)
        normal_wallets = try container.decodeIfPresent([DeepSeekWallet].self, forKey: .normal_wallets)
    }
    
    init(days: [DeepSeekDay]? = nil, normal_wallets: [DeepSeekWallet]? = nil) {
        self.days = days
        self.normal_wallets = normal_wallets
    }
}

struct DeepSeekDay: Codable {
    let date: String?
    let data: [DeepSeekModelUsage]?
}

struct DeepSeekModelUsage: Codable {
    let model: String?
    let usage: [DeepSeekUsageEntry]?
}

struct DeepSeekUsageEntry: Codable {
    let type: String?
    let amount: String?
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        // amount might be String or Int
        if let s = try? container.decodeIfPresent(String.self, forKey: .amount) {
            amount = s
        } else if let n = try? container.decodeIfPresent(Int.self, forKey: .amount) {
            amount = String(n)
        } else if let n = try? container.decodeIfPresent(Double.self, forKey: .amount) {
            amount = String(Int(n))
        } else {
            amount = nil
        }
    }
    
    init(type: String? = nil, amount: String? = nil) {
        self.type = type
        self.amount = amount
    }
}

struct DeepSeekWallet: Codable {
    let balance: Double?
}

struct DeepSeekSummaryResponse: Codable {
    let code: Int?
    let data: DeepSeekSummaryData?
}

struct DeepSeekSummaryData: Codable {
    let biz_data: DeepSeekBizData?
}

// MARK: - Helpers

func dateStr(_ daysAgo: Int) -> String {
    let d = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date())!
    let fmt = DateFormatter()
    fmt.dateFormat = "yyyy-MM-dd"
    return fmt.string(from: d)
}

/// 计算周环比：本周（周一到今天）vs 上周（周一到周日）
/// 返回 (thisWeekCost, lastWeekCost)
func calcWeekCost(dailyData: [String: DayAggregate]) -> (thisWeek: Double, lastWeek: Double) {
    let cal = Calendar.current
    let today = Date()

    // 找到本周一
    let weekday = cal.component(.weekday, from: today)
    // weekday: 1=周日, 2=周一, ..., 7=周六
    let daysFromMonday = weekday == 1 ? 6 : weekday - 2
    guard let thisMonday = cal.date(byAdding: .day, value: -daysFromMonday, to: today) else {
        return (0, 0)
    }

    // 找到上周一
    guard let lastMonday = cal.date(byAdding: .day, value: -7, to: thisMonday) else {
        return (0, 0)
    }

    let fmt = DateFormatter()
    fmt.dateFormat = "yyyy-MM-dd"

    // 本周累计：周一到今天
    var thisWeekCost: Double = 0
    var d = thisMonday
    while d <= today {
        if let day = dailyData[fmt.string(from: d)] {
            thisWeekCost += day.cost
        }
        guard let next = cal.date(byAdding: .day, value: 1, to: d) else { break }
        d = next
    }

    // 上周累计：周一到周日（完整一周）
    var lastWeekCost: Double = 0
    d = lastMonday
    for _ in 0..<7 {
        if let day = dailyData[fmt.string(from: d)] {
            lastWeekCost += day.cost
        }
        guard let next = cal.date(byAdding: .day, value: 1, to: d) else { break }
        d = next
    }

    return (thisWeekCost, lastWeekCost)
}

func formatTokens(_ n: Int) -> String {
    let m = Double(n) / 1_000_000
    if m >= 1000 {
        return String(format: "%.1fB", m / 1000)
    } else if m >= 1 {
        return String(format: "%.1fM", m)
    } else {
        return String(format: "%.0fK", Double(n) / 1000)
    }
}

func formatCost(_ c: Double) -> String {
    String(format: "¥%.2f", c)
}

func formatCredits(_ n: Int) -> String {
    let m = Double(n) / 1_000_000
    if m >= 1000 {
        return String(format: "%.1fB", m / 1000)
    } else if m >= 1 {
        return String(format: "%.1fM", m)
    } else {
        return String(format: "%.0fK", Double(n) / 1000)
    }
}

func hitRateColor(_ rate: Double) -> String {
    if rate >= 95 { return "#34a853" }
    if rate < 80 { return "#ea4335" }
    return "#fbbc04"
}
