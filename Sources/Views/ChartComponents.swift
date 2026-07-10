import SwiftUI
import Charts

// MARK: - Stat Card

struct StatCard: View {
    let icon: String
    let label: String
    let value: String
    let accent: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(label, systemImage: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.title2, design: .rounded, weight: .semibold))
                .foregroundStyle(accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator.opacity(0.5), lineWidth: 0.5))
    }
}

// MARK: - Token Usage Progress

struct TokenUsageProgress: View {
    let tokenUsage: TokenUsage
    let planName: String
    private var percent: Double { tokenUsage.percent }
    private var remaining: Int { tokenUsage.totalLimit - tokenUsage.totalUsed }
    
    var body: some View {
        GroupBox {
            HStack(spacing: 20) {
                ZStack {
                    Circle()
                        .stroke(.tertiary, lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: min(percent / 100, 1.0))
                        .stroke(.blue.gradient, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 2) {
                        Text(String(format: "%.1f%%", percent))
                            .font(.system(.title, design: .rounded, weight: .bold))
                        Text("已使用")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 90, height: 90)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("已用 \(formatCredits(tokenUsage.totalUsed))")
                        .font(.headline)
                    Text("总量 \(formatCredits(tokenUsage.totalLimit))\(planName.isEmpty ? "" : " · \(planName)")")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text("剩余 \(formatCredits(remaining))")
                        .font(.callout)
                        .foregroundStyle(remaining < tokenUsage.totalLimit / 10 ? .red : .secondary)
                    
                    ProgressView(value: min(percent / 100, 1.0))
                        .tint(percent > 90 ? .red : .blue)
                }
                Spacer()
            }
        } label: {
            Label("积分用量", systemImage: "gauge.with.dots.needle.67percent")
        }
    }
}

// MARK: - Anomaly View

struct AnomalyView: View {
    let anomalies: [Anomaly]
    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(anomalies.enumerated()), id: \.offset) { _, a in
                    HStack(spacing: 8) {
                        Image(systemName: a.level == .warning ? "exclamationmark.triangle.fill" : "info.circle.fill")
                            .foregroundStyle(a.level == .warning ? .orange : .blue)
                            .font(.caption)
                        Text(a.message)
                            .font(.callout)
                        Spacer()
                    }
                }
            }
        } label: {
            Label("异常检测", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
        }
    }
}

// MARK: - Insight Cards

struct InsightCardsView: View {
    let insight: InsightData
    var body: some View {
        HStack(spacing: 10) {
            InsightCard(label: "周环比", value: String(format: "%.1f%%", abs(insight.weekChange)),
                       detail: insight.weekChange > 5 ? "↑ 上升" : insight.weekChange < -5 ? "↓ 下降" : "→ 持平",
                       color: insight.weekChange > 5 ? .red : insight.weekChange < -5 ? .green : .secondary)
            InsightCard(label: "均请求成本", value: formatCost(insight.avgCostPerRequest),
                       detail: "每次请求", color: .secondary)
            InsightCard(label: "缓存命中率", value: String(format: "%.1f%%", insight.hitRate),
                       detail: insight.hitRate >= 95 ? "优秀" : insight.hitRate < 80 ? "需优化" : "正常",
                       color: insight.hitRate >= 95 ? .green : insight.hitRate < 80 ? .red : .orange)
            InsightCard(label: "峰值日", value: insight.peakDay.isEmpty ? "-" : insight.peakDay,
                       detail: insight.peakCost > 0 ? formatCost(insight.peakCost) : "-", color: .secondary)
        }
    }
}

private struct InsightCard: View {
    let label: String; let value: String; let detail: String; let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(.title3, design: .rounded, weight: .semibold))
            Text(detail).font(.caption).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator.opacity(0.5), lineWidth: 0.5))
    }
}

// MARK: - Charts

struct DailyCostChart: View {
    let chartData: ChartData; let title: String; let costPerCredit: Double; var showCredits: Bool = false
    var body: some View {
        GroupBox(title) {
            Chart {
                ForEach(Array(chartData.sortedDays.enumerated()), id: \.offset) { _, e in
                    let value = showCredits ? e.1.credits : e.1.cost
                    BarMark(x: .value("日期", String(e.0.suffix(5))), y: .value(showCredits ? "积分" : "费用", value))
                        .foregroundStyle(.blue.gradient)
                        .cornerRadius(3)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { v in
                    AxisGridLine(); AxisValueLabel { Text("\(v.as(Double.self)?.formatted(.number.precision(.fractionLength(0))) ?? "0")") }
                }
            }
            .frame(height: 180)
            .padding(.top, 6)
        }
    }
}

struct TokenUsageChart: View {
    let chartData: ChartData
    var body: some View {
        GroupBox("每日Token消耗") {
            Chart {
                ForEach(Array(chartData.sortedDays.enumerated()), id: \.offset) { _, e in
                    let m = Double(e.1.totalTokens) / 1_000_000
                    BarMark(x: .value("日期", String(e.0.suffix(5))), y: .value("M", m))
                        .foregroundStyle(.purple.gradient)
                        .cornerRadius(3)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { v in
                    AxisGridLine(); AxisValueLabel { Text("\(v.as(Double.self)?.formatted(.number.precision(.fractionLength(0))) ?? "0")") }
                }
            }
            .frame(height: 180)
            .padding(.top, 6)
        }
    }
}

struct ModelCostPieChart: View {
    let chartData: ChartData; let title: String; let costPerCredit: Double
    private let colors: [Color] = [.blue, .green, .orange, .red, .purple, .cyan, .pink, .yellow]
    
    var body: some View {
        GroupBox(title) {
            if chartData.modelEntries.isEmpty {
                Text("暂无数据").foregroundStyle(.tertiary).frame(maxWidth: .infinity, minHeight: 140)
            } else {
                let total = chartData.modelCosts.reduce(0, +)
                HStack(spacing: 16) {
                    Chart {
                        ForEach(Array(chartData.modelEntries.enumerated()), id: \.offset) { i, e in
                            SectorMark(angle: .value("费用", e.1.cost), innerRadius: .ratio(0.5), angularInset: 1.5)
                                .foregroundStyle(colors[i % colors.count])
                        }
                    }
                    .frame(width: 160, height: 160)
                    
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(chartData.modelEntries.enumerated()), id: \.offset) { i, e in
                            HStack(spacing: 8) {
                                Circle().fill(colors[i % colors.count]).frame(width: 8, height: 8)
                                Text(e.0).font(.caption).lineLimit(1)
                                Spacer()
                                let pct = total > 0 ? e.1.cost / total * 100 : 0
                                Text(formatCost(e.1.cost)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                Text("\(String(format: "%.0f", pct))%").font(.caption.monospacedDigit()).foregroundStyle(.tertiary).frame(width: 36, alignment: .trailing)
                            }
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
    }
}

// MARK: - Daily Detail

struct DailyDetailView: View {
    let chartData: ChartData; let today: String; let yesterday: String; let costPerCredit: Double; var showRMBCol: Bool = false
    private var rows: [(String, DayAggregate)] { Array(chartData.sortedDays.reversed()) }
    
    var body: some View {
        GroupBox("每日明细") {
            VStack(spacing: 0) {
                HStack {
                    Text("日期").frame(width: 56, alignment: .leading)
                    if showRMBCol { Text("积分").frame(maxWidth: .infinity, alignment: .trailing) }
                    ForEach(["费用", "请求", "Hit", "Miss", "命中率", "输出", "总计"], id: \.self) { h in
                        Text(h).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                .padding(.horizontal, 8).padding(.vertical, 5)
                
                Divider()
                
                ForEach(0..<rows.count, id: \.self) { i in
                    let (day, data) = rows[i]
                    HStack {
                        Text(lbl(day)).frame(width: 56, alignment: .leading)
                            .foregroundStyle(day == today || day == yesterday ? .blue : .primary)
                        if showRMBCol {
                            Text(formatCredits(Int(data.credits))).frame(maxWidth: .infinity, alignment: .trailing)
                                .foregroundStyle(data.credits > 0 ? .primary : .tertiary)
                        }
                        Text(formatCost(data.cost)).frame(maxWidth: .infinity, alignment: .trailing)
                            .foregroundStyle(data.cost > 0 ? .primary : .tertiary)
                        Text("\(data.requests)").frame(maxWidth: .infinity, alignment: .trailing)
                        Text(formatTokens(data.cacheHit)).frame(maxWidth: .infinity, alignment: .trailing)
                        Text(formatTokens(data.cacheMiss)).frame(maxWidth: .infinity, alignment: .trailing)
                        let hitTotal = data.cacheHit + data.cacheMiss
                        Text(hitTotal > 0 ? String(format: "%.0f%%", Double(data.cacheHit) / Double(hitTotal) * 100) : "-")
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .foregroundStyle(hitTotal > 0 ? hitRateColor(data.cacheHit, data.cacheMiss) : Color.secondary)
                        Text(formatTokens(data.outputTokens)).frame(maxWidth: .infinity, alignment: .trailing)
                        Text(formatTokens(data.totalTokens)).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .font(.caption.monospacedDigit())
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    if i < rows.count - 1 { Divider() }
                }
            }
        }
    }
    private func lbl(_ d: String) -> String {
        if d == today { return "今天" }; if d == yesterday { return "昨天" }; return String(d.suffix(5))
    }
}

// MARK: - Model Detail

struct ModelDetailView: View {
    let modelEntries: [(String, ModelAggregate)]; let costPerCredit: Double
    var body: some View {
        GroupBox("模型详情") {
            VStack(spacing: 8) {
                ForEach(Array(modelEntries.enumerated()), id: \.offset) { _, e in
                    ModelCard(name: e.0, data: e.1, costPerCredit: costPerCredit)
                }
                if modelEntries.isEmpty {
                    Text("暂无模型数据").foregroundStyle(.tertiary).frame(maxWidth: .infinity).padding(16)
                }
            }.padding(.top, 4)
        }
    }
}

private struct ModelCard: View {
    let name: String; let data: ModelAggregate; let costPerCredit: Double
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label(name, systemImage: "cpu").font(.callout.weight(.medium))
                Spacer()
                Text(formatCost(data.cost)).font(.callout.weight(.semibold).monospacedDigit()).foregroundStyle(.red)
            }
            HStack(spacing: 6) {
                stat("Cache Hit", formatTokens(data.cacheHit))
                stat("Cache Miss", formatTokens(data.cacheMiss))
                let mHit = data.cacheHit + data.cacheMiss
                stat("命中率", mHit > 0 ? String(format: "%.1f%%", Double(data.cacheHit) / Double(mHit) * 100) : "-")
                stat("输出", formatTokens(data.outputTokens))
                stat("请求", "\(data.requests)")
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator.opacity(0.5), lineWidth: 0.5))
    }
    private func stat(_ l: String, _ v: String) -> some View {
        VStack(spacing: 2) {
            Text(l).font(.caption2).foregroundStyle(.tertiary)
            Text(v).font(.caption.monospacedDigit())
        }
        .frame(maxWidth: .infinity).padding(.vertical, 5)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 4))
    }
}
