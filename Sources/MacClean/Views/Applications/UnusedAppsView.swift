import AppKit
import SwiftUI
import MacCleanKit

struct UnusedAppsView: View {
    @Environment(AppState.self) private var appState
    @Bindable var controller: UnusedAppsController
    @State private var showBatchConfirm = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Unused Apps")
                        .font(.title.weight(.semibold))
                    Text("Apps you have not opened recently, sorted by how much space they use. One click hands them to the Uninstaller.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !controller.isLoading && !controller.apps.isEmpty {
                    Button("Select All") {
                        controller.selectedPaths = Set(controller.apps.map(\.path))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .keyboardShortcut("a", modifiers: .command)

                    Button("Deselect All") {
                        controller.selectedPaths.removeAll()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(controller.selectedPaths.isEmpty)
                    .keyboardShortcut("a", modifiers: [.command, .option])
                }
                Picker("Horizon", selection: $controller.horizon) {
                    ForEach(UnusedAppHorizon.allCases) { h in
                        Text(h.label).tag(h)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
                Button {
                    Task { await controller.reload() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(controller.isLoading)
            }
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.vertical, Spacing.large)

            VStack(spacing: 0) {
                if controller.isLoading || controller.isUninstalling {
                    VStack(spacing: Spacing.medium) {
                        Spacer()
                        ProgressView().controlSize(.large)
                        Text(controller.isUninstalling ? "Uninstalling..." : "Looking for unused apps...")
                            .font(.body)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if UnusedApps.usageDataUnavailable(in: controller.records) {
                    VStack(spacing: Spacing.small) {
                        Spacer()
                        Text("Spotlight has no usage history for your apps")
                            .font(.body.weight(.medium))
                        Text("MacNull can't tell which apps are unused. Check that Spotlight indexing is turned on.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if controller.apps.isEmpty {
                    VStack {
                        Spacer()
                        Text("No unused apps in this window")
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(controller.apps) { app in
                        HStack(spacing: Spacing.medium) {
                            Toggle("", isOn: Binding(
                                get: { controller.selectedPaths.contains(app.path) },
                                set: { on in
                                    if on { controller.selectedPaths.insert(app.path) }
                                    else { controller.selectedPaths.remove(app.path) }
                                }
                            ))
                            .toggleStyle(.checkbox)
                            .labelsHidden()

                            Image(nsImage: AppIconProvider.icon(forPath: app.path))
                                .resizable()
                                .frame(width: 28, height: 28)
                            VStack(alignment: .leading, spacing: Spacing.hairline) {
                                HStack(spacing: Spacing.small) {
                                    Text(app.name)
                                        .font(.body.weight(.medium))
                                    if app.runsInBackground {
                                        Text("Background")
                                            .font(.caption)
                                            .padding(.horizontal, Spacing.xSmall)
                                            .padding(.vertical, Spacing.hairline)
                                            .background(Color.secondary.opacity(0.12))
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(subtitle(for: app))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(FileSizeFormatter.format(app.totalBytes))
                                .font(.callout.weight(.medium))
                                .foregroundStyle(.secondary)
                            Button("Uninstall...") {
                                appState.openUninstaller(forAppPath: app.path)
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.vertical, Spacing.hairline)
                    }
                    .listStyle(.inset)
                }

                if !controller.selectedApps.isEmpty && !controller.isLoading && !controller.isUninstalling {
                    Divider()
                    HStack(spacing: Spacing.medium) {
                        Text("\(controller.selectedApps.count) app\(controller.selectedApps.count == 1 ? "" : "s") selected - \(FileSizeFormatter.format(controller.selectedTotalBytes))")
                            .font(.callout.weight(.medium))
                        Spacer()
                        Button("Deselect All") {
                            controller.selectedPaths.removeAll()
                        }
                        .buttonStyle(.bordered)

                        Button("Move to Trash (\(controller.selectedApps.count))") {
                            showBatchConfirm = true
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    }
                    .padding(.horizontal, Spacing.large)
                    .frame(height: 48)
                    .background(Surface.subtle)
                }
            }
            .background(Surface.content)
            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            )
            .padding(.horizontal, Spacing.xLarge)
            .padding(.bottom, Spacing.xLarge)
        }
        .background(Surface.content)
        .task { await controller.reload() }
        .respondsToModuleShortcuts(
            onScan: { Task { await controller.reload() } },
            onClean: { showBatchConfirm = true },
            canScan: !controller.isLoading && !controller.isUninstalling,
            canClean: !controller.selectedApps.isEmpty
        )
        .alert("Move \(controller.selectedApps.count) app\(controller.selectedApps.count == 1 ? "" : "s") to the Trash?",
               isPresented: $showBatchConfirm) {
            Button("Cancel", role: .cancel) { }
            Button("Move to Trash", role: .destructive) {
                controller.uninstallSelectedApps()
            }
        } message: {
            Text("Selected unused applications and their associated support files will be moved to the Trash.")
        }
    }

    private func subtitle(for app: UnusedAppRecord) -> String {
        let last: String
        if let date = app.lastUsed {
            last = date.formatted(date: .abbreviated, time: .omitted)
        } else {
            last = "Unknown"
        }
        let support = FileSizeFormatter.format(app.supportBytes)
        let lastLabel = "Last opened"
        let supportLabel = "Support files"
        return "\(lastLabel) \(last) - \(supportLabel) \(support)"
    }
}
