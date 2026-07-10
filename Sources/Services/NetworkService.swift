import Foundation
import AppKit

final class NetworkService {
    static let shared = NetworkService()
    
    private let session: URLSession
    private let config = ConfigManager.shared
    
    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.httpShouldSetCookies = false
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 30
        self.session = URLSession(configuration: cfg)
    }
    
    // MARK: - MiMo APIs
    
    func fetchMimoBalance() async throws -> Double {
        let headers = mimoHeaders(referer: nil)
        let result: MimoBalanceResponse = try await mimoGet(path: "/api/v1/balance", headers: headers)
        if result.code == 0, let bal = result.data?.balance { return Double(bal) ?? 0 }
        return 0
    }
    
    func fetchMimoTokenUsage() async throws -> TokenUsage {
        let headers = mimoHeaders(referer: "https://platform.xiaomimimo.com/console/plan-manage")
        let result: MimoTokenUsageResponse = try await mimoGet(path: "/api/v1/tokenPlan/usage", headers: headers)
        if result.code == 0, let items = result.data?.usage?.items {
            let limit = items.reduce(0) { $0 + ($1.limit ?? 0) }
            let used  = items.reduce(0) { $0 + ($1.used ?? 0) }
            return TokenUsage(totalLimit: limit, totalUsed: used)
        }
        return TokenUsage(totalLimit: 0, totalUsed: 0)
    }
    
    func fetchMimoPlanData(year: Int, month: Int) async throws -> [DailyUsageRecord] {
        let ph = config.mimoPh
        let headers = mimoHeaders(referer: "https://platform.xiaomimimo.com/console/plan-manage")
        let path = "/api/v1/usage/token-plan/list?api-platform_ph=\(ph.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ph)"
        let body: [String: Any] = ["year": year, "month": month]
        let result: MimoUsageResponse = try await mimoPost(path: path, body: body, headers: headers)
        if result.code != 0 { throw APIError.serverError(result.code ?? -1, result.message ?? "Unknown") }
        return mapMimoItems(result.data ?? [])
    }
    
    func fetchMimoPaygData(year: Int, month: Int) async throws -> [DailyUsageRecord] {
        let ph = config.mimoPh
        let headers = mimoHeaders(referer: "https://platform.xiaomimimo.com/console/usage")
        let path = "/api/v1/usage/detail/list?api-platform_ph=\(ph.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ph)"
        let body: [String: Any] = ["year": year, "month": month]
        let result: MimoUsageResponse = try await mimoPost(path: path, body: body, headers: headers)
        if result.code != 0 { throw APIError.serverError(result.code ?? -1, result.message ?? "Unknown") }
        return mapMimoPaygItems(result.data ?? [])
    }
    
    // MARK: - DeepSeek APIs
    
    func fetchDeepSeekBalance() async throws -> Double {
        let headers = deepseekHeaders()
        let url = URL(string: "https://platform.deepseek.com/api/v0/users/get_user_summary")!
        let (data, http) = try await rawRequest(url: url, method: "GET", headers: headers)
        guard (200...299).contains(http.statusCode) else { return 0 }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let code = json["code"] as? Int, code == 0,
              let dataObj = json["data"] as? [String: Any],
              let bizData = dataObj["biz_data"] as? [String: Any],
              let wallets = bizData["normal_wallets"] as? [[String: Any]],
              let first = wallets.first,
              let balance = first["balance"] as? Double else { return 0 }
        return balance
    }
    
    func fetchDeepSeekData(year: Int, month: Int) async throws -> [DailyUsageRecord] {
        let headers = deepseekHeaders()
        let url = URL(string: "https://platform.deepseek.com/api/v0/usage/amount?month=\(month)&year=\(year)")!
        let (data, http) = try await rawRequest(url: url, method: "GET", headers: headers)
        guard (200...299).contains(http.statusCode) else {
            throw APIError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        return parseDeepSeekRaw(data)
    }
    
    // MARK: - Aggregation (unchanged)
    
    func aggregate(records: [DailyUsageRecord], monthStr: String) -> UsageAggregate {
        var dailyData: [String: DayAggregate] = [:]
        var modelData: [String: ModelAggregate] = [:]
        var totalCost: Double = 0
        for r in records {
            if dailyData[r.date] == nil { dailyData[r.date] = DayAggregate() }
            dailyData[r.date]!.cost += r.cost
            dailyData[r.date]!.credits += r.credits
            dailyData[r.date]!.requests += r.requests
            dailyData[r.date]!.totalTokens += r.totalTokens
            dailyData[r.date]!.cacheHit += r.cacheHit
            dailyData[r.date]!.cacheMiss += r.cacheMiss
            dailyData[r.date]!.outputTokens += r.outputTokens
            if r.date.hasPrefix(monthStr) {
                totalCost += r.cost
                if modelData[r.model] == nil { modelData[r.model] = ModelAggregate() }
                modelData[r.model]!.cacheHit += r.cacheHit
                modelData[r.model]!.cacheMiss += r.cacheMiss
                modelData[r.model]!.outputTokens += r.outputTokens
                modelData[r.model]!.requests += r.requests
                modelData[r.model]!.cost += r.cost
                modelData[r.model]!.credits += r.credits
            }
        }
        return UsageAggregate(dailyData: dailyData, modelData: modelData, totalCost: totalCost)
    }
    
    func buildChartData(dailyData: [String: DayAggregate], modelData: [String: ModelAggregate], timeRange: TimeRange = .week7) -> ChartData {
        let today = Date()
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
        let sortedDays: [(String, DayAggregate)]
        switch timeRange {
        case .thisMonth:
            let cal = Calendar.current
            let startOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: today))!
            let range = cal.range(of: .day, in: .month, for: today)!
            sortedDays = (0..<range.count).map { d in
                let key = fmt.string(from: cal.date(byAdding: .day, value: d, to: startOfMonth)!)
                return (key, dailyData[key] ?? DayAggregate())
            }
        default:
            sortedDays = stride(from: timeRange.days - 1, through: 0, by: -1).map { i in
                let key = fmt.string(from: Calendar.current.date(byAdding: .day, value: -i, to: today)!)
                return (key, dailyData[key] ?? DayAggregate())
            }
        }
        let modelEntries = modelData.sorted { $0.value.cost > $1.value.cost }
        return ChartData(sortedDays: sortedDays, modelEntries: modelEntries)
    }
    
    func detectAnomalies(dailyData: [String: DayAggregate], modelData: [String: ModelAggregate], totalCost: Double) -> [Anomaly] {
        var anomalies: [Anomaly] = []
        let dayCount = max(dailyData.count, 1)
        let dailyAvg = totalCost / Double(dayCount)
        for (date, data) in dailyData where data.cost > dailyAvg * 2 && data.cost > 0 {
            anomalies.append(Anomaly(type: "daily_spike", level: .warning,
                message: "\(date.suffix(5)) 费用 ¥\(String(format: "%.2f", data.cost))，较日均高 \(Int((data.cost / dailyAvg - 1) * 100))%"))
        }
        let totalModelCost = modelData.values.reduce(0) { $0 + $1.cost }
        if totalModelCost > 0 {
            for (model, data) in modelData {
                let pct = data.cost / totalModelCost * 100
                if pct > 70 { anomalies.append(Anomaly(type: "model_dominance", level: .info,
                    message: "\(model) 消耗占比 \(String(format: "%.1f", pct))%，建议关注")) }
            }
        }
        return anomalies
    }
    
    // MARK: - MiMo Request (direct, no cookie storage)
    
    private func mimoHeaders(referer: String?) -> [String: String] {
        var h: [String: String] = [
            "Accept": "*/*",
            "Accept-Language": "zh",
            "Content-Type": "application/json",
            "Origin": "https://platform.xiaomimimo.com",
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.3 Safari/605.1.15",
            "x-timeZone": "Asia/Shanghai",
        ]
        if let ref = referer { h["Referer"] = ref }
        h["Cookie"] = config.mimoCookie
        return h
    }
    
    private func deepseekHeaders() -> [String: String] {
        var h: [String: String] = [
            "Accept": "application/json",
            "Content-Type": "application/json",
            "authorization": "Bearer \(config.deepseekAuthToken)",
            "referer": "https://platform.deepseek.com/usage",
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.3 Safari/605.1.15",
            "x-app-version": "1.0.0",
        ]
        h["Cookie"] = config.deepseekCookie
        return h
    }
    
    /// Make a raw URLRequest with headers set directly — no cookie storage, no redirects interference.
    private func rawRequest(url: URL, method: String, headers: [String: String], body: Data? = nil) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        if let body = body { request.httpBody = body }
        
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
        
        // Debug logging removed for security
        if http.statusCode != 200 {
        }
        
        return (data, http)
    }
    
    private func mimoGet<T: Decodable>(path: String, headers: [String: String]) async throws -> T {
        let url = URL(string: "https://platform.xiaomimimo.com" + path)!
        let (data, http) = try await rawRequest(url: url, method: "GET", headers: headers)
        guard (200...299).contains(http.statusCode) else {
            throw APIError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
    
    private func mimoPost<T: Decodable>(path: String, body: [String: Any], headers: [String: String]) async throws -> T {
        let url = URL(string: "https://platform.xiaomimimo.com" + path)!
        let bodyData = try JSONSerialization.data(withJSONObject: body)
        let (data, http) = try await rawRequest(url: url, method: "POST", headers: headers, body: bodyData)
        guard (200...299).contains(http.statusCode) else {
            throw APIError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
    
    private func dsGet<T: Decodable>(path: String, headers: [String: String]) async throws -> T {
        let url = URL(string: "https://platform.deepseek.com" + path)!
        let (data, http) = try await rawRequest(url: url, method: "GET", headers: headers)
        guard (200...299).contains(http.statusCode) else {
            throw APIError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
    
    // MARK: - Mappers
    
    private func mapMimoItems(_ items: [MimoUsageItem]) -> [DailyUsageRecord] {
        items.enumerated().map { idx, item in
            let ch = item.inputHitToken ?? 0, cm = item.inputMissToken ?? 0, out = item.outputToken ?? 0
            let prices = config.mimoPrices[item.model ?? ""]
            let priceHit = prices?.cacheHit ?? 0.02
            let priceMiss = prices?.cacheMiss ?? 1.0
            let priceOut = prices?.output ?? 2.0
            // token 公式（已修正：先除以 1M 再乘价格，得到 RMB）
            let tokenCost = (Double(ch) / 1_000_000 * priceHit
                           + Double(cm) / 1_000_000 * priceMiss
                           + Double(out) / 1_000_000 * priceOut)
            // consumedAmount 有值时优先用（PayG 返回 RMB；Plan 可能为空）
            let consumedStr = item.consumedAmount ?? ""
            let consumed = Double(consumedStr) ?? 0
            let cost = consumedStr.isEmpty ? tokenCost : consumed
            // DEBUG
            if idx < 3 {
                print("[MiMo Plan #\(idx)] consumed=\(consumedStr) tokenCost=\(tokenCost) → cost=\(cost) | totalToken=\(item.totalToken ?? 0) hit=\(ch) miss=\(cm) out=\(out)")
            }
            // credits = RMB / 每积分单价
            let cpc = config.mimoCostPerCredit
            let credits = cpc > 0 ? cost / cpc : 0
            return DailyUsageRecord(date: item.date ?? "", model: item.model ?? "", totalTokens: item.totalToken ?? 0,
                cacheHit: ch, cacheMiss: cm, outputTokens: out,
                requests: item.requestCount ?? 0,
                cost: cost,
                credits: credits)
        }
    }
    
    private func mapMimoPaygItems(_ items: [MimoUsageItem]) -> [DailyUsageRecord] {
        items.enumerated().map { idx, item in
            // DEBUG: 打印前3条原始值
            if idx < 3 {
                print("[MiMo PayG #\(idx)] consumedAmount=\(item.consumedAmount ?? "nil") totalToken=\(item.totalToken ?? 0) hit=\(item.inputHitToken ?? 0) miss=\(item.inputMissToken ?? 0) out=\(item.outputToken ?? 0)")
            }
            return DailyUsageRecord(date: item.date ?? "", model: item.model ?? "", totalTokens: item.totalToken ?? 0,
                cacheHit: item.inputHitToken ?? 0, cacheMiss: item.inputMissToken ?? 0, outputTokens: item.outputToken ?? 0,
                requests: item.requestCount ?? 0, cost: Double(item.consumedAmount ?? "0") ?? 0, credits: 0)
        }
    }
    
    /// Raw JSON parser for DeepSeek — more resilient than Codable.
    private func parseDeepSeekRaw(_ data: Data) -> [DailyUsageRecord] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let code = json["code"] as? Int, code == 0,
              let dataObj = json["data"] as? [String: Any],
              let bizData = dataObj["biz_data"] else { return [] }
        
        // biz_data can be an object {days: [...]} or an array
        var days: [[String: Any]] = []
        if let bizDict = bizData as? [String: Any],
           let daysArr = bizDict["days"] as? [[String: Any]] {
            days = daysArr
        } else if let bizArr = bizData as? [[String: Any]] {
            // biz_data itself is the days array
            days = bizArr
        }
        
        var result: [DailyUsageRecord] = []
        for day in days {
            let date = day["date"] as? String ?? ""
            let models = day["data"] as? [[String: Any]] ?? []
            for m in models {
                let model = m["model"] as? String ?? ""
                guard model != "deepseek-chat & deepseek-reasoner" else { continue }
                let usage = m["usage"] as? [[String: Any]] ?? []
                var cacheHit = 0, cacheMiss = 0, output = 0, requests = 0
                for u in usage {
                    let type = u["type"] as? String ?? ""
                    let amt: Int
                    if let s = u["amount"] as? String { amt = Int(s) ?? 0 }
                    else if let n = u["amount"] as? Int { amt = n }
                    else if let n = u["amount"] as? Double { amt = Int(n) }
                    else { amt = 0 }
                    switch type {
                    case "PROMPT_CACHE_HIT_TOKEN":  cacheHit = amt
                    case "PROMPT_CACHE_MISS_TOKEN": cacheMiss = amt
                    case "RESPONSE_TOKEN":          output = amt
                    case "REQUEST":                 requests = amt
                    default: break
                    }
                }
                result.append(DailyUsageRecord(
                    date: date, model: model, totalTokens: cacheHit + cacheMiss + output,
                    cacheHit: cacheHit, cacheMiss: cacheMiss, outputTokens: output, requests: requests,
                    cost: config.calcDeepSeekCost(model: model, cacheHit: cacheHit, cacheMiss: cacheMiss, output: output),
                    credits: 0))
            }
        }
        return result
    }
    
    private func parseDeepSeekData(_ res: DeepSeekTokenResponse) -> [DailyUsageRecord] {
        guard let days = res.data?.biz_data?.days else { return [] }
        var result: [DailyUsageRecord] = []
        for day in days {
            for m in day.data ?? [] {
                let model = m.model ?? ""
                guard model != "deepseek-chat & deepseek-reasoner" else { continue }
                var cacheHit = 0, cacheMiss = 0, output = 0, requests = 0
                for u in m.usage ?? [] {
                    let amt = Int(u.amount ?? "0") ?? 0
                    switch u.type {
                    case "PROMPT_CACHE_HIT_TOKEN":  cacheHit = amt
                    case "PROMPT_CACHE_MISS_TOKEN": cacheMiss = amt
                    case "RESPONSE_TOKEN":          output = amt
                    case "REQUEST":                 requests = amt
                    default: break
                    }
                }
                result.append(DailyUsageRecord(date: day.date ?? "", model: model, totalTokens: cacheHit + cacheMiss + output,
                    cacheHit: cacheHit, cacheMiss: cacheMiss, outputTokens: output, requests: requests,
                    cost: config.calcDeepSeekCost(model: model, cacheHit: cacheHit, cacheMiss: cacheMiss, output: output),
                    credits: 0))
            }
        }
        return result
    }
}

enum APIError: LocalizedError {
    case invalidURL
    case httpError(Int, String)
    case decodeError(Error, String)
    case serverError(Int, String)
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的 URL"
        case .httpError(let code, let body): return "HTTP 错误 \(code): \(body.prefix(200))"
        case .decodeError(let err, _): return "数据解析失败: \(err.localizedDescription)"
        case .serverError(let code, let msg): return "服务端错误 \(code): \(msg)"
        }
    }
}
