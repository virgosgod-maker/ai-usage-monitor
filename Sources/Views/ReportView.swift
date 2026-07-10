import SwiftUI

struct ReportView: View {
    @StateObject private var viewModel = ReportViewModel()
    @StateObject private var refreshManager = RefreshManager.shared
    @State private var selectedTab = "mimo-plan"
    private let config = ConfigManager.shared
    
    var body: some View {
        VStack(spacing: 0) {
            // Toolbar area
            HStack(spacing: 12) {
                // Tab picker
                Picker("平台", selection: $selectedTab) {
                    ForEach(config.orderedTabs) { tab in
                        Text("\(tab.icon) \(tab.label)").tag(tab.id)
                    }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .onChange(of: selectedTab) { viewModel.loadTab(selectedTab) }
                
                Divider().frame(height: 16)
                
                // Time range
                Picker("时间", selection: $viewModel.timeRange) {
                    ForEach(TimeRange.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .fixedSize()
                .onChange(of: viewModel.timeRange) { viewModel.loadTab(selectedTab) }
                
                Spacer()
                
                // Auto-refresh toggle with hour settings
                Menu {
                    Button {
                        refreshManager.toggleAutoRefresh {
                            viewModel.loadTab(selectedTab)
                        }
                    } label: {
                        Label(refreshManager.isAutoRefreshEnabled ? "关闭自动刷新" : "开启自动刷新",
                              systemImage: refreshManager.isAutoRefreshEnabled ? "stop.circle" : "arrow.clockwise.circle")
                    }
                    
                    Divider()
                    
                    Menu("刷新间隔") {
                        ForEach(RefreshManager.intervalPresets, id: \.0) { label, interval in
                            Button {
                                refreshManager.updateInterval(interval)
                                if refreshManager.isAutoRefreshEnabled {
                                    refreshManager.startAutoRefresh { viewModel.loadTab(selectedTab) }
                                }
                            } label: {
                                if refreshManager.refreshInterval == interval {
                                    Label(label, systemImage: "checkmark")
                                } else {
                                    Text(label)
                                }
                            }
                        }
                    }
                    
                    Menu("活跃时段") {
                        ForEach(Array(stride(from: 0, through: 23, by: 1)), id: \.self) { h in
                            Button {
                                refreshManager.updateActiveHours(start: h, end: refreshManager.activeEndHour)
                            } label: {
                                if refreshManager.activeStartHour == h {
                                    Label("开始 \(String(format: "%02d:00", h))", systemImage: "checkmark")
                                } else {
                                    Text("开始 \(String(format: "%02d:00", h))")
                                }
                            }
                        }
                    }
                    
                    Menu("结束时段") {
                        ForEach(Array(stride(from: 0, through: 23, by: 1)), id: \.self) { h in
                            Button {
                                refreshManager.updateActiveHours(start: refreshManager.activeStartHour, end: h)
                            } label: {
                                if refreshManager.activeEndHour == h {
                                    Label("结束 \(String(format: "%02d:00", h))", systemImage: "checkmark")
                                } else {
                                    Text("结束 \(String(format: "%02d:00", h))")
                                }
                            }
                        }
                    }
                    
                    Divider()
                    
                    Text("当前时段: \(String(format: "%02d:00", refreshManager.activeStartHour))~\(String(format: "%02d:00", refreshManager.activeEndHour))")
                        .foregroundStyle(.secondary)
                } label: {
                    Image(systemName: refreshManager.isAutoRefreshEnabled ? "arrow.clockwise.circle.fill" : "arrow.clockwise.circle")
                }
                .buttonStyle(.borderless)
                .help(refreshManager.isAutoRefreshEnabled ? "自动刷新 (点击设置)" : "开启自动刷新")
                

                // Refresh
                Button { viewModel.loadTab(selectedTab) } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("刷新")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            
            Divider()
            
            // Content
            ScrollView {
                VStack(spacing: 14) {
                    switch viewModel.loadState {
                    case .idle:
                        ContentUnavailableView("点击加载报告",
                                               systemImage: "chart.bar.doc.horizontal",
                                               description: Text("选择平台和时间范围后点击刷新"))
                            .frame(minHeight: 360)
                    case .loading:
                        ProgressView("正在加载...")
                            .frame(minHeight: 360)
                    case .loaded:
                        tabContent
                    case .error(let msg):
                        ContentUnavailableView("加载失败",
                                               systemImage: "exclamationmark.triangle",
                                               description: Text(msg))
                            .frame(minHeight: 360)
                    }
                }
                .padding(20)
            }
        }
        .frame(minWidth: 780, minHeight: 520)
        .onAppear {
            if case .idle = viewModel.loadState { viewModel.loadTab(selectedTab) }
            refreshManager.startAutoRefresh { viewModel.loadTab(selectedTab) }
            NotificationManager.shared.requestPermission()
        }
        .onDisappear {
            refreshManager.stopAutoRefresh()
        }
    }
    
@ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case "mimo-plan":   MiMoPlanTabView(viewModel: viewModel)
        case "mimo-payg":   MiMoPaygTabView(viewModel: viewModel)
        case "deepseek":    DeepSeekTabView(viewModel: viewModel)
        default:            EmptyView()
        }
    }
}

// MARK: - Tab Views

struct MiMoPlanTabView: View {
    @ObservedObject var viewModel: ReportViewModel
    var body: some View {
        VStack(spacing: 14) {
            if let tu = viewModel.mimoPlanTokenUsage {
                TokenUsageProgress(tokenUsage: tu, planName: ConfigManager.shared.mimoCurrentPlan)
            }
            if let ins = viewModel.mimoPlanInsight { InsightCardsView(insight: ins) }
            // 费用统计卡片
            HStack(spacing: 10) {
                StatCard(icon: "yensign.circle", label: "已用费用", value: formatCost(viewModel.mimoPlanUsedCost), accent: Glass.accent)
                StatCard(icon: "chart.bar", label: "日均费用", value: formatCost(viewModel.mimoPlanDailyCostRMB), accent: Glass.warm)
                StatCard(icon: "calendar", label: "预计可用", value: viewModel.mimoPlanDaysRemaining != nil ? "\(viewModel.mimoPlanDaysRemaining!) 天" : "-", accent: Glass.green)
                StatCard(icon: "arrow.up.forward.circle", label: "全月预估", value: formatCost(viewModel.mimoPlanDailyCostRMB * 22), accent: Glass.purple)
            }
            if !viewModel.mimoPlanAnomalies.isEmpty { AnomalyView(anomalies: viewModel.mimoPlanAnomalies) }
            if let cd = viewModel.mimoPlanChartData {
                charts(cd, hasToken: true, costPerCredit: viewModel.mimoPlanCostPerCredit)
            }
        }
    }
}

struct MiMoPaygTabView: View {
    @ObservedObject var viewModel: ReportViewModel
    var body: some View {
        VStack(spacing: 14) {
            if let ins = viewModel.mimoPaygInsight { InsightCardsView(insight: ins) }
            statRow(b: viewModel.mimoPaygBalance, c: viewModel.mimoPaygTotalCost,
                    a: viewModel.mimoPaygDailyAvg, e: viewModel.mimoPaygMonthlyEstimate)
            if !viewModel.mimoPaygAnomalies.isEmpty { AnomalyView(anomalies: viewModel.mimoPaygAnomalies) }
            if let cd = viewModel.mimoPaygChartData { charts(cd, hasToken: false, costPerCredit: 0) }
        }
    }
}

struct DeepSeekTabView: View {
    @ObservedObject var viewModel: ReportViewModel
    var body: some View {
        VStack(spacing: 14) {
            if let ins = viewModel.deepseekInsight { InsightCardsView(insight: ins) }
            statRow(b: viewModel.deepseekBalance, c: viewModel.deepseekTotalCost,
                    a: viewModel.deepseekDailyAvg, e: viewModel.deepseekMonthlyEstimate)
            if !viewModel.deepseekAnomalies.isEmpty { AnomalyView(anomalies: viewModel.deepseekAnomalies) }
            if let cd = viewModel.deepseekChartData { charts(cd, hasToken: false, costPerCredit: 0) }
        }
    }
}

@ViewBuilder
private func statRow(b: Double, c: Double, a: Double, e: Double) -> some View {
    HStack(spacing: 10) {
        StatCard(icon: "yensign.circle", label: "账户余额", value: formatCost(b), accent: Glass.accent)
        StatCard(icon: "yensign.circle", label: "本月费用", value: formatCost(c), accent: Glass.green)
        StatCard(icon: "chart.bar", label: "日均费用", value: formatCost(a), accent: Glass.warm)
        StatCard(icon: "arrow.up.forward.circle", label: "全月预估", value: formatCost(e), accent: Glass.purple)
    }
}

@ViewBuilder
private func charts(_ cd: ChartData, hasToken: Bool, costPerCredit: Double) -> some View {
    let cpc = costPerCredit
    if hasToken {
        HStack(alignment: .top, spacing: 12) {
            DailyCostChart(chartData: cd, title: "每日积分", costPerCredit: cpc, showCredits: true).frame(maxWidth: .infinity)
            DailyCostChart(chartData: cd, title: "每日费用", costPerCredit: cpc).frame(maxWidth: .infinity)
        }
        ModelCostPieChart(chartData: cd, title: "模型费用分布", costPerCredit: cpc)
    } else {
        HStack(alignment: .top, spacing: 12) {
            DailyCostChart(chartData: cd, title: "每日费用", costPerCredit: cpc).frame(maxWidth: .infinity)
            ModelCostPieChart(chartData: cd, title: "模型费用分布", costPerCredit: cpc).frame(maxWidth: .infinity)
        }
    }
    DailyDetailView(chartData: cd, today: Date().toISODateString(), yesterday: dateStr(1), costPerCredit: cpc, showRMBCol: hasToken)
    ModelDetailView(modelEntries: cd.modelEntries, costPerCredit: cpc)
}
