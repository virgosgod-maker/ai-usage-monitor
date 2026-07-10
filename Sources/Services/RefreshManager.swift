import Foundation
import Combine

/// Manages automatic periodic data refresh with active hours support.
@MainActor
final class RefreshManager: ObservableObject {
    static let shared = RefreshManager()
    
    @Published var isAutoRefreshEnabled: Bool = false
    @Published var refreshInterval: TimeInterval = 300  // 5 minutes default
    @Published var activeStartHour: Int = 9   // 09:00
    @Published var activeEndHour: Int = 22    // 22:00
    
    private var timer: Timer?
    private var onRefresh: (() -> Void)?
    
    private let config = ConfigManager.shared
    
    private init() {
        isAutoRefreshEnabled = config.autoRefreshEnabled
        refreshInterval = config.autoRefreshInterval
        activeStartHour = config.autoRefreshStartHour
        activeEndHour = config.autoRefreshEndHour
    }
    
    // MARK: - Control
    
    func startAutoRefresh(action: @escaping () -> Void) {
        stopAutoRefresh()
        guard isAutoRefreshEnabled, refreshInterval > 0 else { return }
        
        self.onRefresh = action
        timer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                guard self.isWithinActiveHours() else { return }
                self.onRefresh?()
            }
        }
    }
    
    func stopAutoRefresh() {
        timer?.invalidate()
        timer = nil
        onRefresh = nil
    }
    
    func toggleAutoRefresh(action: @escaping () -> Void) {
        isAutoRefreshEnabled.toggle()
        config.autoRefreshEnabled = isAutoRefreshEnabled
        
        if isAutoRefreshEnabled {
            startAutoRefresh(action: action)
        } else {
            stopAutoRefresh()
        }
    }
    
    func updateInterval(_ newInterval: TimeInterval) {
        refreshInterval = newInterval
        config.autoRefreshInterval = newInterval
        if isAutoRefreshEnabled, let action = onRefresh {
            startAutoRefresh(action: action)
        }
    }
    
    func updateActiveHours(start: Int, end: Int) {
        activeStartHour = start
        activeEndHour = end
        config.autoRefreshStartHour = start
        config.autoRefreshEndHour = end
    }
    
    // MARK: - Active Hours Check
    
    private func isWithinActiveHours() -> Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        if activeStartHour <= activeEndHour {
            // Normal range, e.g. 9~22
            return hour >= activeStartHour && hour < activeEndHour
        } else {
            // Wraps midnight, e.g. 22~6
            return hour >= activeStartHour || hour < activeEndHour
        }
    }
    
    var isActiveNow: Bool {
        isWithinActiveHours()
    }
    
    // MARK: - Presets
    
    static let intervalPresets: [(String, TimeInterval)] = [
        ("1 分钟", 60),
        ("3 分钟", 180),
        ("5 分钟", 300),
        ("10 分钟", 600),
        ("30 分钟", 1800),
    ]
    
    static var hourPresets: [Int] {
        Array(0..<24)
    }
}
