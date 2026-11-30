import SwiftUI
import AppKit
import MacCleanKit

public struct SizeDisplay: View {
    let bytes: UInt64
    let subtitle: String

    public init(size bytes: UInt64, label subtitle: String = "can be cleaned") {
        self.bytes = bytes
        self.subtitle = subtitle
    }

    public var body: some View {
        VStack(spacing: Spacing.xSmall) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) {
                let parts = formattedParts
                Text(parts.number)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
                    .animation(.default, value: bytes)
                Text(parts.unit)
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }

    private var formattedParts: (number: String, unit: String) {
        let formatted = FileSizeFormatter.format(bytes)
        let components = formatted.split(separator: " ", maxSplits: 1)
        if components.count == 2 {
            return (String(components[0]), String(components[1]))
        }
        return (formatted, "")
    }
}

public struct ScanProgressRing: View {
    let progress: Double
    let phase: String
    let detail: String?
    let theme: ModuleTheme

    public init(progress: Double, phase: String, detail: String? = nil, theme: ModuleTheme = .smartScan) {
        self.progress = min(max(progress, 0), 1)
        self.phase = phase
        self.detail = detail
        self.theme = theme
    }

    public var body: some View {
        VStack(spacing: Spacing.large) {
            ProgressView(value: progress)
                .progressViewStyle(.linear)
                .tint(theme.accentColor)
                .frame(width: 260)

            VStack(spacing: Spacing.xSmall) {
                Text("\(Int(progress * 100))% - \(phase)")
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(width: 340)

                if let detail {
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
            }
        }
    }
}
