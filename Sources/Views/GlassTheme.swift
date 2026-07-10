import SwiftUI

// MARK: - Theme Colors (system-adaptive)

enum Glass {
    static let accent  = Color.accentColor
    static let green   = Color.green
    static let warm    = Color.orange
    static let purple  = Color.purple
    static let red     = Color.red
    static let text    = Color.primary
    static let textSec = Color.secondary
    static let textTer = Color(nsColor: .tertiaryLabelColor)
}

// MARK: - Hit Rate Color

func hitRateColor(_ hit: Int, _ miss: Int) -> Color {
    let total = hit + miss
    guard total > 0 else { return .secondary }
    let rate = Double(hit) / Double(total) * 100
    if rate >= 95 { return .green }
    if rate < 80 { return .red }
    return .orange
}
