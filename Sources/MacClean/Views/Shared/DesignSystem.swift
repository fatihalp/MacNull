import SwiftUI
import AppKit

enum Spacing {
    static let hairline: CGFloat = 2
    static let xSmall: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
    static let xLarge: CGFloat = 20
    static let xxLarge: CGFloat = 24
    static let section: CGFloat = 32
    static let page: CGFloat = 40
}

enum CornerRadius {
    static let small: CGFloat = 6
    static let medium: CGFloat = 10
    static let large: CGFloat = 14
    static let xLarge: CGFloat = 20
}

enum Surface {
    static let content = Color(nsColor: .textBackgroundColor)
    static let elevated = Color(nsColor: .controlBackgroundColor)
    static let window = Color(nsColor: .windowBackgroundColor)
    static let subtle = Color.primary.opacity(0.04)
    static let selected = Color.accentColor.opacity(0.12)
    static let divider = Color(nsColor: .separatorColor)
    static let skeletonBase = Color.primary.opacity(0.07)
    static let skeletonHighlight = Color.primary.opacity(0.14)
}

enum FeedbackColor {
    static let positive = Color(nsColor: .systemGreen)
    static let warning = Color(nsColor: .systemOrange)
    static let critical = Color(nsColor: .systemRed)
    static let info = Color(nsColor: .systemBlue)
}

struct SurfaceCardModifier: ViewModifier {
    var cornerRadius: CGFloat = CornerRadius.large
    var background: Color = Surface.content

    func body(content: Content) -> some View {
        content
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Surface.divider.opacity(0.6), lineWidth: 1)
            )
    }
}

extension View {
    func surfaceCard(
        cornerRadius: CGFloat = CornerRadius.large,
        background: Color = Surface.content
    ) -> some View {
        modifier(SurfaceCardModifier(cornerRadius: cornerRadius, background: background))
    }
}

public enum ModuleTheme {
    case smartScan
    case cleanup
    case protection
    case performance
    case applications
    case files
    case settings

    public var accentColor: Color {
        switch self {
        case .smartScan: Color(nsColor: .systemIndigo)
        case .cleanup: Color(nsColor: .systemBlue)
        case .protection: Color(nsColor: .systemGreen)
        case .performance: Color(nsColor: .systemOrange)
        case .applications: Color(nsColor: .systemRed)
        case .files: Color(nsColor: .systemTeal)
        case .settings: Color(nsColor: .systemGray)
        }
    }

    public var icon: String {
        switch self {
        case .smartScan: "sparkles"
        case .cleanup: "trash.fill"
        case .protection: "shield.fill"
        case .performance: "gauge.with.dots.needle.67percent"
        case .applications: "square.stack.3d.up.fill"
        case .files: "doc.fill"
        case .settings: "gearshape.fill"
        }
    }
}

enum SymbolSize {
    static let hero: CGFloat = 48
}
