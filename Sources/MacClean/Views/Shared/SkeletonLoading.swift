import SwiftUI

struct SkeletonShimmerModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { geometry in
                        let width = max(geometry.size.width, 1)
                        LinearGradient(
                            colors: [.clear, Surface.skeletonHighlight, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: width * 0.65)
                        .offset(x: phase * width * 1.4)
                    }
                    .clipped()
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.35).repeatForever(autoreverses: false)) {
                    phase = 1.2
                }
            }
    }
}

struct SkeletonBlock: View {
    var width: CGFloat? = nil
    var height: CGFloat = 12
    var cornerRadius: CGFloat = CornerRadius.small

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Surface.skeletonBase)
            .frame(width: width, height: height)
            .modifier(SkeletonShimmerModifier())
            .accessibilityHidden(true)
    }
}

struct SkeletonRowView: View {
    var showCheckbox: Bool = false
    var showTrailingBadge: Bool = false
    var titleWidth: CGFloat = 180
    var subtitleWidth: CGFloat = 240

    var body: some View {
        HStack(spacing: Spacing.medium) {
            if showCheckbox {
                SkeletonBlock(width: 16, height: 16, cornerRadius: 4)
            }

            SkeletonBlock(width: 28, height: 28, cornerRadius: CornerRadius.small)

            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                SkeletonBlock(width: titleWidth, height: 13)
                SkeletonBlock(width: subtitleWidth, height: 10)
            }

            Spacer(minLength: Spacing.large)

            if showTrailingBadge {
                SkeletonBlock(width: 64, height: 20, cornerRadius: CornerRadius.medium)
            }

            SkeletonBlock(width: 56, height: 12)
        }
        .padding(.horizontal, Spacing.large)
        .padding(.vertical, Spacing.medium)
    }
}

struct SkeletonListView: View {
    var rows: Int = 7
    var statusText: String? = nil
    var showCheckbox: Bool = false
    var showTrailingBadge: Bool = false

    private static let titleWidths: [CGFloat] = [170, 220, 145, 200, 160, 235, 155, 190]
    private static let subtitleWidths: [CGFloat] = [240, 195, 260, 210, 230, 180, 250, 205]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let statusText {
                HStack(spacing: Spacing.small) {
                    SkeletonBlock(width: 12, height: 12, cornerRadius: 6)
                    Text(statusText)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, Spacing.large)
                .padding(.vertical, Spacing.medium)
                Divider()
            }

            ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<rows, id: \.self) { index in
                        SkeletonRowView(
                            showCheckbox: showCheckbox,
                            showTrailingBadge: showTrailingBadge,
                            titleWidth: Self.titleWidths[index % Self.titleWidths.count],
                            subtitleWidth: Self.subtitleWidths[index % Self.subtitleWidths.count]
                        )
                        if index < rows - 1 {
                            Divider()
                                .padding(.leading, showCheckbox ? 76 : 56)
                        }
                    }
                }
                .padding(.vertical, Spacing.xSmall)
            }
            .disabled(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(statusText ?? "Loading")
    }
}

struct SkeletonSplitView: View {
    var rows: Int = 7
    var statusText: String = "Loading..."

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SkeletonBlock(width: 96, height: 14)
                    Spacer()
                    SkeletonBlock(width: 72, height: 18, cornerRadius: CornerRadius.small)
                }
                .padding(.horizontal, Spacing.large)
                .padding(.vertical, Spacing.medium)

                Divider()

                VStack(spacing: Spacing.xSmall) {
                    ForEach(0..<min(rows, 8), id: \.self) { index in
                        HStack(spacing: Spacing.small) {
                            SkeletonBlock(width: 22, height: 22, cornerRadius: CornerRadius.small)
                            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                SkeletonBlock(width: CGFloat(100 + (index % 3) * 32), height: 12)
                                SkeletonBlock(width: 68, height: 10)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, Spacing.medium)
                        .padding(.vertical, Spacing.small)
                    }
                }
                .padding(.vertical, Spacing.small)
                Spacer()
            }
            .frame(width: 300)
            .background(Surface.subtle)

            Divider()

            SkeletonListView(rows: rows, statusText: statusText, showCheckbox: true)
                .background(Surface.content)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(statusText)
    }
}

struct SkeletonCardsView: View {
    var cards: Int = 3
    var statusText: String = "Loading..."

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.large) {
            HStack(spacing: Spacing.small) {
                SkeletonBlock(width: 12, height: 12, cornerRadius: 6)
                Text(statusText)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            ForEach(0..<cards, id: \.self) { index in
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    HStack(spacing: Spacing.medium) {
                        SkeletonBlock(width: 36, height: 36, cornerRadius: CornerRadius.medium)
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            SkeletonBlock(width: CGFloat(150 + (index % 2) * 50), height: 14)
                            SkeletonBlock(width: 260, height: 11)
                        }
                        Spacer()
                        SkeletonBlock(width: 72, height: 22, cornerRadius: CornerRadius.medium)
                    }
                    SkeletonBlock(height: 8, cornerRadius: 4)
                    HStack(spacing: Spacing.large) {
                        SkeletonBlock(width: 100, height: 11)
                        SkeletonBlock(width: 120, height: 11)
                        Spacer()
                    }
                }
                .padding(Spacing.large)
                .surfaceCard(cornerRadius: CornerRadius.large, background: Surface.elevated)
            }
            Spacer()
        }
        .padding(Spacing.xxLarge)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(statusText)
    }
}
