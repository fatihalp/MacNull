import SwiftUI
import AppKit
import MacCleanKit

struct ModuleContainerView: View {
    let title: String
    let subtitle: String
    let theme: ModuleTheme
    let emptyMessage: String
    let results: [ScanResult]
    @Binding var selectedItems: Set<URL>
    let isScanning: Bool
    let scanProgress: Double
    let scanPhase: String
    let scanComplete: Bool

    let completion: CleanSummary?

    let cleaning: CleaningEngine.Progress?

    let permissionDenied: Bool
    let onScan: () -> Void
    let onClean: () -> Void
    let onCancelClean: (() -> Void)?
    let onReset: () -> Void

    let onGrantAccess: (() -> Void)?

    let confirmEmptyTrash: Bool

    let resultsContent: (() -> AnyView)?

    let actionLabel: String?

    init(
        title: String,
        subtitle: String,
        theme: ModuleTheme,
        emptyMessage: String = "No items found",
        results: [ScanResult],
        selectedItems: Binding<Set<URL>>,
        isScanning: Bool,
        scanProgress: Double = 0.5,
        scanPhase: String = "Scanning...",
        scanComplete: Bool = false,
        completion: CleanSummary? = nil,
        cleaning: CleaningEngine.Progress? = nil,
        permissionDenied: Bool = false,
        onScan: @escaping () -> Void,
        onClean: @escaping () -> Void,
        onCancelClean: (() -> Void)? = nil,
        onReset: @escaping () -> Void,
        onGrantAccess: (() -> Void)? = nil,
        confirmEmptyTrash: Bool = false,
        resultsContent: (() -> AnyView)? = nil,
        actionLabel: String? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.theme = theme
        self.emptyMessage = emptyMessage
        self.results = results
        self._selectedItems = selectedItems
        self.isScanning = isScanning
        self.scanProgress = scanProgress
        self.scanPhase = scanPhase
        self.scanComplete = scanComplete
        self.completion = completion
        self.cleaning = cleaning
        self.permissionDenied = permissionDenied
        self.onScan = onScan
        self.onClean = onClean
        self.onCancelClean = onCancelClean
        self.onReset = onReset
        self.onGrantAccess = onGrantAccess
        self.confirmEmptyTrash = confirmEmptyTrash
        self.resultsContent = resultsContent
        self.actionLabel = actionLabel
    }

    @State private var showLargeSelectionConfirm = false
    @State private var showEmptyTrashConfirm = false
    @State private var reviewController = ReviewController()

    private var review: ReviewSelection? { reviewController.selection }

    private var totalSelected: UInt64 {
        if resultsContent == nil, let review {
            return review.selectedSize
        }
        return results.selectedSize(selectedItems)
    }

    private var selectedCount: Int {
        if resultsContent == nil, let review {
            return review.selectedCount
        }
        return selectedItems.count
    }

    private var formattedSelectedSize: String {
        FileSizeFormatter.format(totalSelected)
    }

    private var resultsKey: String {
        results.map {
            let generation = $0.items.first?.id.uuidString ?? "empty"
            return "\($0.category.rawValue):\($0.items.count):\(generation)"
        }
        .joined(separator: ",")
    }

    var body: some View {
        Group {
            if let completion {
                CleanSummaryView(summary: completion, onDone: onReset)
            } else if let cleaning {
                CleaningProgressView(progress: cleaning, theme: theme, onCancel: onCancelClean)
            } else if isScanning {
                scanningView
            } else if !results.isEmpty {
                resultsView
            } else if scanComplete {
                if permissionDenied {
                    permissionDeniedView
                } else {
                    emptyResultsView
                }
            } else {
                idleView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .respondsToModuleShortcuts(
            onScan: onScan,
            onClean: requestClean,
            canScan: cleaning == nil && !isScanning && completion == nil,
            canClean: cleaning == nil && !isScanning && completion == nil && !results.isEmpty && selectedCount > 0 && (resultsContent != nil || review != nil)
        )
    }

    private var idleView: some View {
        ModuleIdleView(title: title, subtitle: subtitle, theme: theme, onScan: onScan)
    }

    private var scanningView: some View {
        ModuleScanningView(progress: scanProgress, phase: scanPhase, theme: theme)
    }

    private var emptyResultsView: some View {
        ModuleMessageView(symbol: "checkmark.seal.fill", symbolColor: .green, title: emptyMessage, message: "Scan complete - nothing to clean up") {
            Button("Done", action: onReset)
                .keyboardShortcut(.defaultAction)
        }
    }

    private var permissionDeniedView: some View {
        ModuleMessageView(
            symbol: "lock.fill",
            symbolColor: .secondary,
            title: "Full Disk Access needed",
            message: "macOS is blocking access to this location. Grant \(MCConstants.appName) Full Disk Access, then scan again."
        ) {
            if let onGrantAccess {
                Button("Open Settings", action: onGrantAccess)
                    .buttonStyle(.borderedProminent)
            }
            Button("Rescan", action: onScan)
            Button("Done", action: onReset)
        }
    }

    @ViewBuilder
    private var resultsView: some View {
        if let resultsContent {
            VStack(spacing: 0) {
                HStack {
                    SizeDisplay(size: totalSelected, label: "Selected")
                        .foregroundStyle(.primary)
                    Spacer()
                    Button(actionLabel ?? "Clean") {
                        requestClean()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(nsColor: .systemBlue))
                    .controlSize(.large)
                    .disabled(selectedCount == 0)
                    .opacity(selectedCount == 0 ? 0.5 : 1.0)
                }
                .padding(.horizontal, Spacing.xxLarge)
                .padding(.vertical, Spacing.large)

                resultsContent()
                    .background(Surface.content)
                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large))
                    .overlay(
                        RoundedRectangle(cornerRadius: CornerRadius.large)
                            .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                    )
                    .padding(.horizontal, Spacing.xLarge)
                    .padding(.bottom, Spacing.xLarge)
            }
            .modifier(cleanConfirmationAlerts)
        } else {
            Group {
                if let review {
                    ReviewBrowserView(
                        data: review.data,
                        selection: review,
                        doneTitle: actionLabel ?? "Clean",
                        doneDisabled: review.selectedCount == 0,
                        onDone: requestClean
                    )
                    .onChange(of: review.revision) { _, _ in
                        selectedItems = review.data.selectedURLs(flags: review.snapshot())
                    }
                } else {
                    VStack {
                        Spacer()
                        ProgressView().controlSize(.regular)
                        Spacer()
                    }
                }
            }
            .task(id: resultsKey) {
                await buildReviewSelection()
            }
            .modifier(cleanConfirmationAlerts)
        }
    }

    private func requestClean() {
        if resultsContent == nil, let review {
            selectedItems = review.data.selectedURLs(flags: review.snapshot())
        }
        if confirmEmptyTrash {
            showEmptyTrashConfirm = true
        } else if selectedCount > MCConstants.cleanConfirmationThreshold {
            showLargeSelectionConfirm = true
        } else {
            onClean()
        }
    }

    private func buildReviewSelection() async {
        await reviewController.prepare(results: results, moduleName: title, selectedItems: selectedItems)
    }

    private var cleanConfirmationAlerts: some ViewModifier {
        CleanConfirmationModifier(
            showLargeSelectionConfirm: $showLargeSelectionConfirm,
            showEmptyTrashConfirm: $showEmptyTrashConfirm,
            selectedCount: selectedCount,
            formattedSelectedSize: formattedSelectedSize,
            onClean: {
                if resultsContent == nil, let review {
                    selectedItems = review.data.selectedURLs(flags: review.snapshot())
                }
                onClean()
            }
        )
    }
}
