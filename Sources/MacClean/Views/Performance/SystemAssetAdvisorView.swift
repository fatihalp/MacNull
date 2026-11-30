import SwiftUI
import AppKit
import MacCleanKit

struct SystemAssetAdvisorView: View {
    @State private var controller: SystemAssetAdvisorController = SystemAssetAdvisorController()

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            if controller.isLoading && controller.report == nil {
                loadingView
            } else if let report: SystemAssetReport = controller.report {
                ScrollView {
                    VStack(spacing: Spacing.large) {
                        overviewCard(report: report)
                        safeWaysList(report: report)
                    }
                    .padding(Spacing.xLarge)
                }
            } else {
                emptyView
            }
        }
        .task {
            await controller.scan()
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                HStack(spacing: Spacing.small) {
                    Text("System Storage Advisor")
                        .font(.title.weight(.bold))
                        .foregroundStyle(.primary)

                    Text("Safe Space Reclaim")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, Spacing.small)
                        .padding(.vertical, Spacing.hairline)
                        .background(Color(nsColor: .systemBlue).opacity(0.12))
                        .foregroundStyle(Color(nsColor: .systemBlue))
                        .clipShape(Capsule())
                }

                Text("Safely reclaim storage from Apple Intelligence, Siri, and system AI models")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                Task {
                    await controller.scan()
                }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .disabled(controller.isLoading)
        }
        .padding(.horizontal, Spacing.xxLarge)
        .padding(.vertical, Spacing.large)
    }

    private var loadingView: some View {
        VStack(spacing: Spacing.medium) {
            Spacer()
            ProgressView()
                .controlSize(.large)
            Text("Scanning system AI and asset models...")
                .font(.body)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyView: some View {
        VStack(spacing: Spacing.medium) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle)
                .foregroundStyle(Color(nsColor: .systemGreen))
            Text("No large system AI models detected")
                .font(.title3.weight(.medium))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func overviewCard(report: SystemAssetReport) -> some View {
        VStack(alignment: .leading, spacing: Spacing.large) {
            HStack(spacing: Spacing.medium) {
                ZStack {
                    RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                        .fill(Color(nsColor: .systemIndigo).opacity(0.15))
                        .frame(width: 44, height: 44)
                    Image(systemName: "brain.head.profile")
                        .font(.title.weight(.semibold))
                        .foregroundStyle(Color(nsColor: .systemIndigo))
                }

                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    HStack(spacing: Spacing.small) {
                        Text("Detected System Models & Storage")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.primary)

                        if report.isSiriDisabled {
                            Text("Siri Disabled")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, Spacing.small)
                                .padding(.vertical, 1.5)
                                .background(Color.orange.opacity(0.18))
                                .foregroundStyle(Color.orange)
                                .clipShape(Capsule())
                        }
                    }

                    Text("Total \(report.totalFormattedSize) identified across models and caches.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: Spacing.hairline) {
                    Text(report.totalFormattedSize)
                        .font(.system(.title, design: .rounded).weight(.bold))
                        .foregroundStyle(.primary)

                    Text("Reclaimable Space")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            HStack(spacing: Spacing.large) {
                metricSummary(
                    title: "Purgeable System Models",
                    value: report.purgeableFormattedSize,
                    detail: "SIP protected (auto-purged via Settings)",
                    icon: "shield.lefthalf.filled",
                    tint: Color(nsColor: .systemIndigo)
                )

                metricSummary(
                    title: "Directly Cleanable",
                    value: report.directlyCleanableFormattedSize,
                    detail: "Cleanable immediately via MacClean",
                    icon: "sparkles",
                    tint: Color(nsColor: .systemBlue)
                )
            }
        }
        .padding(Spacing.large)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CornerRadius.large, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.35), lineWidth: 0.5)
        )
    }

    private func metricSummary(title: String, value: String, detail: String, icon: String, tint: Color) -> some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(tint)
                .frame(width: 26)

            VStack(alignment: .leading, spacing: Spacing.hairline) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text(value)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)

                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary.opacity(0.8))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func safeWaysList(report: SystemAssetReport) -> some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text("Safe Storage Reclamation Methods")
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)
                .padding(.leading, Spacing.hairline)

            ForEach(report.items) { item in
                itemCard(item: item)
            }
        }
    }

    private func itemCard(item: SystemAssetItem) -> some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(alignment: .center, spacing: Spacing.medium) {
                ZStack {
                    RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                        .fill(badgeColor(for: item.kind).opacity(0.14))
                        .frame(width: 36, height: 36)
                    Image(systemName: iconName(for: item.kind))
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(badgeColor(for: item.kind))
                }

                VStack(alignment: .leading, spacing: Spacing.hairline) {
                    HStack(spacing: Spacing.small) {
                        Text(item.title)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text(item.serviceStatusText)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, Spacing.small)
                            .padding(.vertical, 1.5)
                            .background(badgeColor(for: item.kind).opacity(0.12))
                            .foregroundStyle(badgeColor(for: item.kind))
                            .clipShape(Capsule())
                    }

                    Text(item.subtitle)
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(item.formattedSize)
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundStyle(.primary)
            }

            Text(item.safeReclaimExplanation)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()

                if item.settingsURL != nil {
                    Button {
                        controller.openSettings(for: item)
                    } label: {
                        HStack(spacing: Spacing.xSmall) {
                            Text(settingsButtonTitle(for: item.kind))
                            Image(systemName: "arrow.up.forward.app")
                                .font(.caption)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(nsColor: .systemBlue))
                    .controlSize(.small)
                } else if item.isDirectlyCleanable {
                    Button {
                        Task {
                            await controller.cleanUserCache()
                        }
                    } label: {
                        if controller.isCleaning {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("Clean Now")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(nsColor: .systemGreen))
                    .controlSize(.small)
                    .disabled(controller.isCleaning || item.size == 0)
                }
            }
        }
        .padding(Spacing.large)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.3), lineWidth: 0.5)
        )
    }

    private func iconName(for kind: SystemAssetKind) -> String {
        switch kind {
        case .siriAndAppleIntelligence: return "sparkles"
        case .dictation: return "waveform.and.mic"
        case .assistantCache: return "bolt.horizontal.circle.fill"
        case .coreSpotlightIndex: return "magnifyingglass.circle.fill"
        }
    }

    private func badgeColor(for kind: SystemAssetKind) -> Color {
        switch kind {
        case .siriAndAppleIntelligence: return Color(nsColor: .systemIndigo)
        case .dictation: return Color(nsColor: .systemTeal)
        case .assistantCache: return Color(nsColor: .systemGreen)
        case .coreSpotlightIndex: return Color(nsColor: .systemOrange)
        }
    }

    private func settingsButtonTitle(for kind: SystemAssetKind) -> String {
        switch kind {
        case .siriAndAppleIntelligence: return "Open Siri & AI Settings"
        case .dictation: return "Open Keyboard & Dictation Settings"
        default: return "Open Settings"
        }
    }
}
