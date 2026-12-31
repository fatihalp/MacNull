import SwiftUI
import MacCleanKit

struct ModuleIdleView: View {
    let title: String
    let subtitle: String
    let theme: ModuleTheme
    let onScan: () -> Void

    var body: some View {
        VStack(spacing: Spacing.xxLarge) {
            Spacer()
            RoundedRectangle(cornerRadius: CornerRadius.large, style: .continuous)
                .fill(theme.accentColor)
                .frame(width: 60, height: 60)
                .overlay(
                    Image(systemName: theme.icon)
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(.white)
                )
                .accessibilityHidden(true)
            VStack(spacing: Spacing.small) {
                Text(title)
                    .font(.title.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            ScanButton(title: "Scan", subtitle: title, theme: theme, action: onScan)
            Spacer()
        }
    }
}

struct ModuleScanningView: View {
    let progress: Double
    let phase: String
    var detail: String?
    let theme: ModuleTheme

    var body: some View {
        VStack(spacing: Spacing.xLarge) {
            Spacer(minLength: Spacing.large)
            ScanProgressRing(progress: progress, phase: phase, detail: detail, theme: theme)
            SkeletonListView(rows: 4, showCheckbox: true)
                .frame(maxWidth: 640, maxHeight: 230)
                .surfaceCard(cornerRadius: CornerRadius.large, background: Surface.elevated)
                .opacity(0.8)
            Spacer(minLength: Spacing.large)
        }
        .padding(.horizontal, Spacing.section)
    }
}

struct ModuleMessageView<Actions: View>: View {
    let symbol: String
    var symbolColor: Color = .primary
    let title: String
    let message: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(spacing: Spacing.xLarge) {
            Spacer()
            Image(systemName: symbol)
                .font(.system(size: SymbolSize.hero))
                .foregroundStyle(symbolColor)
                .accessibilityHidden(true)
            Text(title)
                .font(.title.weight(.semibold))
                .multilineTextAlignment(.center)
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            HStack(spacing: Spacing.medium, content: actions)
                .buttonStyle(.bordered)
                .controlSize(.large)
            Spacer()
        }
        .padding(.horizontal, Spacing.page)
    }
}

struct CleaningProgressView: View {
    let progress: CleaningEngine.Progress?
    let theme: ModuleTheme
    let onCancel: (() -> Void)?

    private var phase: String {
        guard let progress, progress.totalItems > 0 else { return "Starting cleanup..." }
        return "Cleaning... \(Int((progress.fraction * 100).rounded()))%"
    }

    var body: some View {
        VStack(spacing: Spacing.xxLarge) {
            Spacer()
            ScanProgressRing(progress: progress?.fraction ?? 0, phase: phase, theme: theme)
            if let progress, progress.totalItems > 0 {
                Text("\(progress.processedItems.formatted()) of \(progress.totalItems.formatted()) items")
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            if let onCancel {
                Button("Cancel", action: onCancel)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .keyboardShortcut(.cancelAction)
            }
            Spacer()
        }
    }
}

struct CleanSummaryView: View {
    let summary: CleanSummary
    let onDone: () -> Void
    @State private var showActivityLog = false

    var body: some View {
        FitOrScroll {
            VStack(spacing: Spacing.xLarge) {
                Spacer()
                outcome
                HStack(spacing: Spacing.medium) {
                    if summary.errorCount > 0 {
                        Button {
                            showActivityLog = true
                        } label: {
                            Label("View Log", systemImage: "doc.text.magnifyingglass")
                        }
                        .help("Open the activity log to see every error and copy details for a bug report")
                    }
                    Button("Done", action: onDone)
                        .keyboardShortcut(.defaultAction)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                Spacer()
            }
        }
        .sheet(isPresented: $showActivityLog) { LogViewerView() }
    }

    @ViewBuilder
    private var outcome: some View {
        if summary.selectedCount == 0 {
            heroSymbol("checklist.unchecked", color: .secondary)
            Text("Nothing was selected")
                .font(.title.weight(.semibold))
            Text("Run the scan again, check the items you want to remove, then click Clean.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.page)
        } else if summary.removedCount == 0 {
            heroSymbol("exclamationmark.triangle.fill", color: .orange)
            Text("\(summary.selectedCount) item\(summary.selectedCount == 1 ? "" : "s") couldn't be cleaned")
                .font(.title2.weight(.semibold))
            CleanErrorDetailView(summary: summary)
        } else {
            heroSymbol("checkmark.circle.fill", color: .green)
            SizeDisplay(size: summary.freedBytes, label: summary.completionLabel)
            if summary.removedCount < summary.selectedCount {
                Text(partialResultText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if SupportAskLedger.shared.shouldAsk(for: summary) {
                SupportCard()
                    .padding(.horizontal, Spacing.page)
            }
        }
    }

    private var partialResultText: String {
        let removed = "\(summary.removedCount) of \(summary.selectedCount) items removed"
        guard summary.errorCount > 0 else { return removed }
        return "\(removed) - \(summary.errorCount) error\(summary.errorCount == 1 ? "" : "s")"
    }

    private func heroSymbol(_ name: String, color: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: SymbolSize.hero))
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

private struct CleanErrorDetailView: View {
    let summary: CleanSummary

    var body: some View {
        if summary.errorCount == 1, let message = summary.firstErrorMessage {
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.page)
                .textSelection(.enabled)
        } else if !summary.topErrorGroups.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ForEach(summary.topErrorGroups, id: \.message) { group in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                        Text("\(group.count.formatted())x")
                            .font(.system(.callout, design: .monospaced).weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 50, alignment: .trailing)
                        Text(group.message)
                            .font(.callout)
                            .lineLimit(2)
                            .textSelection(.enabled)
                    }
                }
                if summary.hiddenErrorCount > 0 {
                    Text("...and \(summary.hiddenErrorCount.formatted()) more")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, Spacing.hairline)
                }
                Text("Full log: ~/Library/Logs/MacClean/operations.log")
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .padding(.top, Spacing.xSmall)
                    .textSelection(.enabled)
            }
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.vertical, Spacing.medium)
            .background(Surface.subtle, in: RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous))
            .padding(.horizontal, Spacing.xxLarge)
        }
    }
}

struct CleanConfirmationModifier: ViewModifier {
    @Binding var showLargeSelectionConfirm: Bool
    @Binding var showEmptyTrashConfirm: Bool
    let selectedCount: Int
    let formattedSelectedSize: String
    let onClean: () -> Void

    func body(content: Content) -> some View {
        content
            .alert("Clean \(selectedCount.formatted()) items?", isPresented: $showLargeSelectionConfirm) {
                Button("Cancel", role: .cancel) { }
                Button("Continue", role: .destructive, action: onClean)
            } message: {
                Text("That's about \(formattedSelectedSize) of data and may take several minutes. You can cancel mid-cleanup.")
            }
            .alert("Empty the Trash?", isPresented: $showEmptyTrashConfirm) {
                Button("Cancel", role: .cancel) { }
                Button("Empty Trash", role: .destructive, action: onClean)
            } message: {
                Text("This moves \(selectedCount.formatted()) item\(selectedCount == 1 ? "" : "s") (\(formattedSelectedSize)) to the Trash. Items already in the Trash are deleted for good.")
            }
    }
}
