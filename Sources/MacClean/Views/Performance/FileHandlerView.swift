import SwiftUI
import AppKit
import MacCleanKit

struct FileHandlerView: View {
    @State private var controller = FileHandlerController()

    var body: some View {
        VStack(spacing: 0) {

            HStack(spacing: Spacing.small) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.callout)
                TextField("Search file type or app...",
                          text: $controller.searchText)
                    .textFieldStyle(.plain)
                    .font(.callout)
                if !controller.searchText.isEmpty {
                    Button(action: { controller.searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                }
                Spacer()
                Button(action: {
                    controller.loadBackups()
                    controller.showRestoreSheet = true
                }) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.callout)
                }
                .buttonStyle(.borderless)
                .help("Version history")
                Button(action: { controller.loadHandlers() }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.callout)
                }
                .buttonStyle(.borderless)
                .help("Refresh")
            }
            .padding(.horizontal, Spacing.medium)
            .padding(.vertical, Spacing.small)

            Divider()

            if controller.isLoading {
                Spacer()
                ProgressView()
                    .controlSize(.large)
                    .tint(.primary)
                Spacer()
            } else if controller.handlers.isEmpty {
                Spacer()
                VStack(spacing: Spacing.medium) {
                    Image(systemName: "doc.badge.gearshape")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                    Text("No custom file associations")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            } else if controller.filteredHandlers.isEmpty {
                Spacer()
                VStack(spacing: Spacing.medium) {
                    Image(systemName: "magnifyingglass")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                    Text("No matching results")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            } else {
                List {
                    ForEach(controller.filteredHandlers) { handler in
                        HandlerRowView(
                            handler: handler,
                            appInfo: controller.getAppInfo(for: handler),
                            onDelete: { controller.deleteHandler(handler) }
                        )
                    }
                }
                .listStyle(.inset)
            }
        }
        .sheet(isPresented: $controller.showRestoreSheet) {
            restoreSheet
        }
        .alert("Error", isPresented: $controller.showError) {
            Button("OK") { controller.showError = false }
        } message: {
            Text(controller.errorMessage ?? "An unknown error occurred")
        }
        .onAppear { controller.loadHandlers() }
    }

    private var restoreSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Restore Version")
                    .font(.headline)
                Spacer()
                Button(action: { controller.showRestoreSheet = false }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
            }
            .padding()

            Divider()

            if controller.backups.isEmpty {
                VStack(spacing: Spacing.medium) {
                    Spacer()
                    Image(systemName: "clock.badge.questionmark")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                    Text("No backups available")
                        .font(.body)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                List {
                    ForEach(Array(controller.backups.enumerated()), id: \.offset) { _, url in
                        BackupRowView(
                            url: url,
                            isRestoring: controller.isRestoring,
                            onRestore: { controller.restoreBackup(from: url) }
                        )
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(width: 420, height: 320)
    }
}

private struct BackupRowView: View {
    let url: URL
    let isRestoring: Bool
    let onRestore: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "doc.badge.clock")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: Spacing.hairline) {
                Text(formattedDate)
                    .font(.body.weight(.medium))
                Text(url.lastPathComponent)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Spacer()
            Button(action: onRestore) {
                Text("Restore")
                    .font(.callout)
            }
            .buttonStyle(.bordered)
            .disabled(isRestoring)
        }
        .padding(.vertical, Spacing.hairline)
    }

    private var formattedDate: String {
        LaunchServicesService.formattedBackupDate(for: url)
    }
}

private struct HandlerRowView: View {
    let handler: HandlerEntry
    let appInfo: (name: String, icon: NSImage)?
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: Spacing.small) {

            if let info = appInfo {
                Image(nsImage: info.icon)
                    .resizable()
                    .frame(width: 28, height: 28)
            } else {
                Image(systemName: "app.dashed")
                    .font(.title)
                    .foregroundStyle(.tertiary)
                    .frame(width: 28, height: 28)
            }

            VStack(alignment: .leading, spacing: Spacing.hairline) {
                Text(handler.fileTypeDescription)
                    .font(.system(.body, design: .monospaced).weight(.medium))
                    .lineLimit(1)

                if let ct = handler.contentType {
                    Text("UTI: \(ct)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                } else if handler.urlScheme != nil {
                    Text("URL Scheme")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            if let info = appInfo {
                VStack(alignment: .trailing, spacing: Spacing.hairline) {
                    Text(info.name)
                        .font(.body)
                    if let bid = handler.appBundleIdentifier {
                        Text(bid)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
            } else {
                Text("Unknown app")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.subheadline)
                    .foregroundStyle(.red)
            }
            .buttonStyle(.borderless)
            .help("Remove (auto-backup created)")
        }
        .padding(.vertical, Spacing.hairline)
    }
}
