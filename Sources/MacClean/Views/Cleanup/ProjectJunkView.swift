import AppKit
import SwiftUI
import MacCleanKit
import UniformTypeIdentifiers

struct ProjectJunkView: View {
    @Environment(AppState.self) private var appState
    @State private var controller = ProjectJunkController()
    @State private var showPicker = false

    private var subtitle: String {
        if let rootURL = controller.rootURL {
            let noAutoSelect = "Nothing is auto-selected."
            return "\(rootURL.path(percentEncoded: false)) - \(noAutoSelect)"
        }
        let defaults = controller.availableDefaultRootDisplayNames
        if !defaults.isEmpty {
            let names = defaults.prefix(3).joined(separator: ", ")
            return "Scans discovered project folders (\(names)) for regenerable build directories like node_modules, target, .venv, and .build, or choose a folder manually."
        }
        return "Choose a projects folder (e.g. ~/Code) to find regenerable folders like node_modules, venvs, target, and build."
    }

    private var emptyMessage: String {
        if controller.rootRefused {
            return "Choose your projects folder, not a system folder or Library."
        }
        return "No project junk found"
    }

    var body: some View {
        ModuleContainerView(
            title: "Project Junk",
            subtitle: subtitle,
            theme: .cleanup,
            emptyMessage: emptyMessage,
            results: controller.results,
            selectedItems: $controller.selectedItems,
            isScanning: controller.isScanning,
            scanProgress: controller.scanProgress,
            scanPhase: controller.scanPhase,
            scanComplete: controller.scanComplete,
            completion: controller.completion,
            cleaning: controller.cleaning,
            onScan: {
                if !controller.availableDefaultRoots.isEmpty {
                    controller.scanDefaultRoots()
                } else {
                    showPicker = true
                }
            },
            onClean: { controller.clean(engine: appState.cleaningEngine) },
            onCancelClean: { controller.cancelClean() },
            onReset: { controller.reset() },
            resultsContent: {
                AnyView(projectResultsList)
            }
        )
        .overlay(alignment: .bottom) {
            if !controller.isScanning && !controller.scanComplete && controller.completion == nil && !controller.availableDefaultRoots.isEmpty {
                Button {
                    showPicker = true
                } label: {
                    Label(
                        "Choose Custom Folder...",
                        systemImage: "folder.badge.plus"
                    )
                    .font(.callout.weight(.medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .padding(.bottom, Spacing.section)
            }
        }
        .fileImporter(
            isPresented: $showPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                controller.runScan(root: url)
            }
        }
        .onDisappear {
            if controller.isScanning { controller.reset() }
        }
    }

    private var projectResultsList: some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.medium) {
                Button("Select All", action: controller.selectAll)
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Select Clean Git Repos", action: controller.selectCleanGitRepositories)
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Select > 1 GB", action: controller.selectLargerThanOneGigabyte)
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Deselect All", action: controller.deselectAll)
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button {
                    showPicker = true
                } label: {
                    Label(
                        "Choose Folder...",
                        systemImage: "folder"
                    )
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, Spacing.large)
            .padding(.vertical, Spacing.medium)
            .background(Color(nsColor: .underPageBackgroundColor))

            Divider()

            ScrollView {
                LazyVStack(spacing: Spacing.hairline) {
                    ForEach(controller.items) { item in
                        projectRow(item)
                    }
                }
                .padding(.horizontal, Spacing.medium)
                .padding(.vertical, Spacing.small)
            }
            .background(Color(nsColor: .controlBackgroundColor))
        }
        .overlay(
            RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
        )
    }

    private func projectRow(_ item: ProjectJunkItem) -> some View {
        let itemURL = URL(filePath: item.path, directoryHint: .isDirectory)
        let isSelected = controller.selectedItems.contains(itemURL)
        let gitStatus = controller.gitStatuses[item.projectPath]
        let projectName = (item.projectPath as NSString).lastPathComponent
        let folderName = (item.path as NSString).lastPathComponent
        return HStack(spacing: Spacing.medium) {
            ReviewCheckbox(state: isSelected ? .on : .off) {
                if isSelected {
                    controller.selectedItems.remove(itemURL)
                } else {
                    controller.selectedItems.insert(itemURL)
                }
            }

            ReviewFileIcon(path: item.projectPath)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: Spacing.hairline) {
                HStack(spacing: Spacing.small) {
                    Text(projectName)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Text("> \(folderName)")
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(item.projectPath)
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            Text(item.kind.label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Spacing.small)
                .padding(.vertical, 2.5)
                .background(Color.primary.opacity(0.06), in: Capsule())

            if let gitStatus {
                gitBadge(gitStatus)
            }

            Text(FileSizeFormatter.format(item.bytes))
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 76, alignment: .trailing)
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
        .contentShape(Rectangle())
        .onTapGesture {
            if isSelected {
                controller.selectedItems.remove(itemURL)
            } else {
                controller.selectedItems.insert(itemURL)
            }
        }
        .contextMenu {
            Button("Reveal in Finder") {
                WorkspaceActions.revealInFinder(itemURL)
            }
        }
    }

    @ViewBuilder
    private func gitBadge(_ status: GitRepoStatus) -> some View {
        let isWarning = status.hasUnsavedWork
        HStack(spacing: Spacing.xSmall) {
            Image(systemName: isWarning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.caption)
            Text(gitStatusSummary(status))
                .font(.caption.weight(.medium))
                .lineLimit(1)
        }
        .foregroundStyle(isWarning ? Color.orange : Color.green)
        .padding(.horizontal, Spacing.small)
        .padding(.vertical, 2.5)
        .background((isWarning ? Color.orange : Color.green).opacity(0.12), in: Capsule())
        .help(
            isWarning
                ? "This Git repository has uncommitted or unpushed changes"
                : "Working tree clean"
        )
    }

    private func gitStatusSummary(_ status: GitRepoStatus) -> String {
        var parts: [String] = []
        if status.dirty > 0 {
            parts.append("\(status.dirty) dirty")
        }
        if status.ahead > 0 {
            parts.append("ahead \(status.ahead)")
        }
        if !status.hasUpstream {
            parts.append("unpushed")
        }
        if parts.isEmpty {
            return status.branch
        }
        return parts.joined(separator: " - ")
    }
}
