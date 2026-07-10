import SwiftUI

struct ReportView: View {
    @StateObject private var viewModel = ReportViewModel()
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
            statRow(b: viewModel.mimoPlanBalance, c: viewModel.mimoPlanTotalCost,
                    a: viewModel.mimoPlanDailyAvg, e: viewModel.mimoPlanMonthlyEstimate)
            if !viewModel.mimoPlanAnomalies.isEmpty { AnomalyView(anomalies: viewModel.mimoPlanAnomalies) }
            if let cd = viewModel.mimoPlanChartData {
                charts(cd, hasToken: true)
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
            if let cd = viewModel.mimoPaygChartData { charts(cd, hasToken: false) }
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
            if let cd = viewModel.deepseekChartData { charts(cd, hasToken: false) }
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
private func charts(_ cd: ChartData, hasToken: Bool) -> some View {
    if hasToken {
        HStack(alignment: .top, spacing: 12) {
            DailyCostChart(chartData: cd, title: "每日费用").frame(maxWidth: .infinity)
            TokenUsageChart(chartData: cd).frame(maxWidth: .infinity)
        }
        ModelCostPieChart(chartData: cd, title: "模型费用分布")
    } else {
        HStack(alignment: .top, spacing: 12) {
            DailyCostChart(chartData: cd, title: "每日费用").frame(maxWidth: .infinity)
            ModelCostPieChart(chartData: cd, title: "模型费用分布").frame(maxWidth: .infinity)
        }
    }
    DailyDetailView(chartData: cd, today: Date().toISODateString(), yesterday: dateStr(1))
    ModelDetailView(modelEntries: cd.modelEntries)
}
