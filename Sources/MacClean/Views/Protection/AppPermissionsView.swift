import AppKit
import SwiftUI
import UniformTypeIdentifiers
import MacCleanKit

struct AppPermissionsView: View {
    @State private var controller = AppPermissionsController()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Permissions")
                        .font(.title.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("See which privacy grants each app holds. This list is read-only - buttons open System Settings. MacNull cannot turn a permission off.")
                    .font(.callout)
                    .foregroundStyle(.primary.opacity(0.6))
                }
                Spacer()
                Button {
                    Task { await controller.reload() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(controller.isLoading)
                .help("Reload the permission list")
            }
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.vertical, Spacing.large)

            Group {
                if controller.isLoading {
                    VStack(spacing: Spacing.medium) {
                        Spacer()
                        ProgressView()
                            .controlSize(.large)
                            .tint(.primary)
                        Text("Reading permissions...")
                            .font(.body)
                            .foregroundStyle(.primary.opacity(0.6))
                        Spacer()
                    }
                } else {
                    list
                }
            }
            .background(Surface.content)
            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large))
            .overlay(
                RoundedRectangle(cornerRadius: CornerRadius.large)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            )
            .padding(.horizontal, Spacing.xLarge)
            .padding(.bottom, Spacing.xLarge)
        }
        .task { await controller.reload() }
        .respondsToModuleShortcuts(onScan: { Task { await controller.reload() } }, canScan: !controller.isLoading)
    }

    private var list: some View {
        List {
            if controller.snapshot.listing != .loaded {
                listingBanner
            }

            if controller.snapshot.listing == .loaded {
                if controller.apps.isEmpty {
                    Text("No apps listed.")
                    .font(.body)
                    .foregroundStyle(.primary.opacity(0.4))
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(controller.apps) { app in
                        appSection(app)
                    }
                }
            }

            settingsJumpSection
        }
        .listStyle(.inset)
    }

    private func appSection(_ app: AppPermissionApp) -> some View {
        Section {
            ForEach(app.grants) { grant in
                grantRow(grant)
            }
        } header: {
            HStack(spacing: Spacing.small) {
                Image(nsImage: icon(for: app))
                    .resizable()
                    .frame(width: 18, height: 18)
                Text(displayName(for: app))
                    .font(.body.weight(.semibold))
                Spacer()
                Text(grantCountLabel(app.grants.count))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func grantRow(_ grant: AppPermissionGrant) -> some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: permissionIcon(grant.permission))
                .foregroundStyle(.secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: Spacing.hairline) {
                HStack(spacing: Spacing.small) {
                    Text(permissionTitle(grant.permission))
                        .font(.body.weight(.medium))
                    if grant.isLimited {
                        Text("Limited")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                if let target = grant.indirectObjectIdentifier, !target.isEmpty {
                    Text("Controls \(target)")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer()
            Button("Open in System Settings") {
                controller.client.openSettings(for: grant.permission)
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, Spacing.hairline)
    }

    private var settingsJumpSection: some View {
        Section {
            ForEach(PrivacyPermission.allCases) { permission in
                Button {
                    controller.client.openSettings(for: permission)
                } label: {
                    HStack {
                        Label(permissionTitle(permission), systemImage: permissionIcon(permission))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("Open in System Settings")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("Open a category in System Settings")
                .font(.body.weight(.semibold))
        } footer: {
            Text("Changing a grant can only be done in System Settings.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
    }

    private var listingBanner: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(
                controller.snapshot.listing == .needsFullDiskAccess
                    ? "Full Disk Access needed to list apps"
                    : "Couldn't read the permission database"
            )
            .font(.body.weight(.semibold))
            Text(
                controller.snapshot.listing == .needsFullDiskAccess
                    ? "macOS is blocking the by-app overview. Grant \(MCConstants.appName) Full Disk Access, then refresh. The buttons below still open System Settings."
                    : "This app can't list which apps hold which grants. You can still open System Settings with the buttons below."
            )
            .font(.callout)
            .foregroundStyle(.primary.opacity(0.7))
            if controller.snapshot.listing == .needsFullDiskAccess {
                Button("Open in System Settings") {
                    controller.client.openFullDiskAccessSettings()
                }
                .buttonStyle(.borderedProminent)
                .tint(.primary)
                .controlSize(.small)
            }
        }
        .padding(.vertical, Spacing.small)
    }

    private func grantCountLabel(_ count: Int) -> String {
        count == 1 ? "1 grant" : "\(count) grants"
    }

    private func permissionTitle(_ permission: PrivacyPermission) -> String {
        switch permission {
        case .camera: "Camera"
        case .microphone: "Microphone"
        case .fullDiskAccess: "Full Disk Access"
        case .screenRecording: "Screen Recording"
        case .automation: "Automation"
        }
    }

    private func permissionIcon(_ permission: PrivacyPermission) -> String {
        switch permission {
        case .camera: "web.camera"
        case .microphone: "mic"
        case .fullDiskAccess: "externaldrive"
        case .screenRecording: "rectangle.dashed.badge.record"
        case .automation: "gearshape.2"
        }
    }

    private func displayName(for app: AppPermissionApp) -> String {
        if app.clientIsPath {
            return URL(filePath: app.client).deletingPathExtension().lastPathComponent
        }
        return AppIconProvider.displayName(forBundleID: app.client) ?? app.client
    }

    private func icon(for app: AppPermissionApp) -> NSImage {
        if app.clientIsPath {
            return AppIconProvider.icon(forPath: app.client)
        }
        return AppIconProvider.icon(forBundleID: app.client) ?? AppIconProvider.genericApplicationIcon
    }
}
