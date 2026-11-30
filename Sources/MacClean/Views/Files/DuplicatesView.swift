import SwiftUI
import MacCleanKit

struct DuplicatesView: View {
    @Bindable var controller: DuplicatesController

    @State private var expandedGroups: Set<UUID> = []

    @State private var actionMode: DuplicatesActionMode = .remove
    @State private var consolidateConfirm = false

    @State private var consolidateEstimate: UInt64 = 0

    var body: some View {
        Group {
            if controller.isScanning {
                scanningView
            } else if controller.scanComplete && controller.results.isEmpty {
                ModuleContainerView(
                    title: "Duplicates",
                    subtitle: "",
                    theme: .files,
                    emptyMessage: "No duplicates found",
                    results: controller.results,
                    selectedItems: $controller.selectedItems,
                    isScanning: false,
                    scanComplete: true,
                    completion: nil,
                    cleaning: controller.cleaning,
                    onScan: controller.scan, onClean: controller.clean,
                    onCancelClean: { controller.cancelCleaning() },
                    onReset: reset
                )
            } else if !controller.results.isEmpty {
                ModuleContainerView(
                    title: "Duplicates",
                    subtitle: "",
                    theme: .files,
                    results: controller.results,
                    selectedItems: $controller.selectedItems,
                    isScanning: false,
                    completion: controller.completion,
                    cleaning: controller.cleaning,
                    onScan: controller.scan,
                    onClean: {
                        if actionMode == .consolidate {

                            consolidateEstimate = DuplicatesConsolidation.estimatedReclaim(
                                from: controller.displayGroups, selection: controller.selectedItems)
                            consolidateConfirm = true
                        } else {
                            controller.clean()
                        }
                    },
                    onCancelClean: { controller.cancelCleaning() },
                    onReset: reset,
                    resultsContent: {
                        AnyView(
                            VStack(spacing: Spacing.medium) {
                                Picker("", selection: $actionMode) {
                                    Text("Remove duplicates")
                                        .tag(DuplicatesActionMode.remove)
                                    Text("Consolidate")
                                        .tag(DuplicatesActionMode.consolidate)
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                                .padding(.horizontal, Spacing.xLarge)

                                Text(actionMode == .consolidate
                                    ? "Selected copies stay in place as clones. Only the wasted duplicate space is freed, nothing is deleted."
                                    : "Selected copies move to the Trash, one original is kept per group.")
                                    .font(.callout)
                                    .foregroundStyle(.primary.opacity(0.6))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, Spacing.xLarge)

                                DuplicateGroupsList(
                                    groups: controller.displayGroups,
                                    selectedItems: $controller.selectedItems,
                                    expanded: $expandedGroups
                                )
                            }
                        )
                    },
                    actionLabel: actionMode == .consolidate
                        ? "Consolidate"
                        : nil
                )
            } else if controller.completion != nil {
                ModuleContainerView(
                    title: "Duplicates",
                    subtitle: "",
                    theme: .files,
                    results: [],
                    selectedItems: $controller.selectedItems,
                    isScanning: false,
                    completion: controller.completion,
                    cleaning: controller.cleaning,
                    onScan: controller.scan, onClean: controller.clean,
                    onCancelClean: { controller.cancelCleaning() },
                    onReset: reset
                )
            } else {
                idleView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)

        .respondsToModuleShortcuts(
            onScan: controller.scan,
            canScan: !controller.isScanning && controller.cleaning == nil && controller.completion == nil && controller.results.isEmpty && !controller.scanComplete,
            canClean: false
        )
        .confirmationDialog(
            "Consolidate selected copies?",
            isPresented: $consolidateConfirm, titleVisibility: .visible
        ) {
            Button("Consolidate") { controller.consolidate() }
            Button("Cancel", role: .cancel) {}
        } message: {

            Text("Keeps every copy, frees about \(FileSizeFormatter.format(consolidateEstimate))")
        }
    }

    private var idleView: some View {
        VStack(spacing: Spacing.xxLarge) {
            Spacer()

            VStack(spacing: Spacing.medium) {
                Text("Duplicates")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.primary)
                Text("Find duplicate files using progressive\nSHA-256 hash detection")
                    .font(.title3)
                    .foregroundStyle(.primary.opacity(0.65))
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: Spacing.medium) {
                Image(systemName: "clock.fill")
                    .foregroundStyle(.yellow)
                    .font(.body)
                Text("This scan may take several minutes on large home folders")
                    .font(.callout)
                    .foregroundStyle(.primary.opacity(0.8))
            }
            .padding(.horizontal, Spacing.large)
            .padding(.vertical, Spacing.medium)
            .background(.primary.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium))

            ScanButton(title: "Scan", subtitle: "Duplicates", theme: .files, action: controller.scan)

            Spacer()
        }
    }

    private var scanningView: some View {
        VStack(spacing: Spacing.xxLarge) {
            Spacer()

            ProgressView()
                .controlSize(.large)
                .tint(.primary)
                .scaleEffect(1.4)

            VStack(spacing: Spacing.small) {
                Text(controller.scanPhase)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .contentTransition(.interpolate)
                    .animation(.easeInOut(duration: 0.2), value: controller.scanPhase)

                Text("Elapsed: \(formatElapsed(controller.elapsedSeconds))")
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.primary.opacity(0.6))
            }

            Text("Duplicate detection hashes every candidate file with SHA-256.\nLarge home folders can take 5-15 minutes.")
                .font(.callout)
                .foregroundStyle(.primary.opacity(0.55))
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.page)

            Button("Cancel") { controller.cancelScan() }
                .buttonStyle(.bordered)
                .tint(.primary)
                .controlSize(.large)

            Spacer()
        }
    }

    private func formatElapsed(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }

    private func reset() {
        expandedGroups = []
        consolidateEstimate = 0
        actionMode = .remove
        controller.reset()
    }
}
