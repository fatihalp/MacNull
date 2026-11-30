import SwiftUI
import MacCleanKit

struct SafetyBadge: View {
    let level: SafetyLevel

    var body: some View {
        Text(level.label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.hairline)
            .background(color.opacity(0.12), in: Capsule())
    }

    private var color: Color {
        switch level {
        case .safe: Color(nsColor: .systemGreen)
        case .checkFirst: Color(nsColor: .systemOrange)
        }
    }
}
