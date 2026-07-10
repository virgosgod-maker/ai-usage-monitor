import Foundation
import UserNotifications

/// Manages macOS notifications for cost alerts.
final class NotificationManager {
    static let shared = NotificationManager()
    
    private let center = UNUserNotificationCenter.current()
    private let config = ConfigManager.shared
    
    /// Track last notified date to avoid repeated alerts on the same day.
    private var lastNotifiedDate: String?
    
    private init() {}
    
    // MARK: - Permission
    
    func requestPermission() {
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            if !granted {
                print("[Notification] Permission denied")
            }
        }
    }
    
    // MARK: - Cost Alert
    
    func checkCostAlert(mimoPlanTotal: Double, mimoPaygTotal: Double, deepseekTotal: Double) {
        guard config.costAlertEnabled else { return }
        
        let today = dateStr(0)
        guard lastNotifiedDate != today else { return }
        
        let totalCost = mimoPlanTotal + mimoPaygTotal + deepseekTotal
        let threshold = config.costAlertThreshold
        
        if threshold > 0 && totalCost >= threshold {
            lastNotifiedDate = today
            sendNotification(
                title: "💰 费用预警",
                body: "今日总费用已达 ¥\(String(format: "%.2f", totalCost))，超过阈值 ¥\(String(format: "%.2f", threshold))"
            )
        }
    }
    
    // MARK: - Send
    
    private func sendNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        
        let request = UNNotificationRequest(
            identifier: "cost-alert-\(UUID().uuidString)",
            content: content,
            trigger: nil  // immediate
        )
        
        center.add(request) { error in
            if let error = error {
                print("[Notification] Failed to send: \(error)")
            }
        }
    }
}
