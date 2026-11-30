import SwiftUI
import MacCleanKit

struct SystemJunkView: View {
    @Environment(AppState.self) private var appState
    private var controller: SystemJunkController { appState.systemJunkController }
    @State private var showLargeSelectionConfirm = false

    var body: some View {
        Group {
            switch controller.state {
            case .idle:
                ModuleIdleView(
                    title: "System Junk",
                    subtitle: "Find and remove system caches, logs, and other junk",
                    theme: .cleanup,
                    onScan: controller.startScan
                )
            case .scanning(let progress):
                ModuleScanningView(
                    progress: progress,
                    phase: controller.scanPhase,
                    detail: "\(controller.filesFound.formatted()) files found",
                    theme: .cleanup
                )
            case .results:
                resultsView
            case .empty:
                ModuleMessageView(symbol: "checkmark.seal.fill", symbolColor: .green, title: "No junk found", message: "Your Mac is clean.") {
                    Button("Done", action: controller.reset)
                        .keyboardShortcut(.defaultAction)
                }
            case .cleaning(let progress):
                CleaningProgressView(progress: progress, theme: .cleanup, onCancel: controller.cancelCleaning)
            case .done(let summary):
                CleanSummaryView(summary: summary, onDone: controller.reset)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .respondsToModuleShortcuts(
            onScan: { controller.startScan() },
            onClean: requestClean,
            canScan: {
                switch controller.state {
                case .idle, .empty, .done, .results: true
                case .scanning, .cleaning: false
                }
            }(),
            canClean: {
                if case .results = controller.state { return controller.selectedCount > 0 }
                return false
            }()
        )
    }

    @ViewBuilder
    private var resultsView: some View {
        if let review = controller.review {
            ReviewBrowserView(
                data: review.data,
                selection: review,
                doneTitle: "Clean",
                doneDisabled: controller.selectedCount == 0,
                onDone: requestClean
            )
            .alert(
                "Clean \(controller.selectedCount.formatted()) items?",
                isPresented: $showLargeSelectionConfirm
            ) {
                Button("Cancel", role: .cancel) { }
                Button("Continue", role: .destructive) {
                    controller.startCleaning(engine: appState.cleaningEngine)
                }
            } message: {
                Text("That's about \(FileSizeFormatter.format(controller.currentSelectedSize)) of data and may take several minutes. You can cancel mid-cleanup.")
            }
        }
    }

    private func requestClean() {
        guard controller.selectedCount > 0 else { return }
        if controller.selectedCount > MCConstants.cleanConfirmationThreshold {
            showLargeSelectionConfirm = true
        } else {
            controller.startCleaning(engine: appState.cleaningEngine)
        }
    }

}
