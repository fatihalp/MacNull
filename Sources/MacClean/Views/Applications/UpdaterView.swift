import SwiftUI
import AppKit
import MacCleanKit

struct UpdaterView: View {
    @State private var controller = UpdaterController()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Updater")
                        .font(.title.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("Check for available app updates")
                        .font(.callout)
                        .foregroundStyle(.primary.opacity(0.6))
                }
                Spacer()
                if !controller.isChecking {
                    Button(controller.hasChecked ? "Recheck" : "Check for Updates") {
                        controller.checkUpdates()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(nsColor: .systemBlue))
                    .controlSize(.regular)
                }
            }
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.vertical, Spacing.large)

            if controller.isChecking {
                SkeletonListView(rows: 6, statusText: "Checking for app updates...", showTrailingBadge: true)
                    .surfaceCard(cornerRadius: CornerRadius.large)
                    .padding(.horizontal, Spacing.xLarge)
                    .padding(.bottom, Spacing.xLarge)
            } else if controller.hasChecked && controller.updates.isEmpty {
                Spacer()
                VStack(spacing: Spacing.large) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: SymbolSize.hero))
                        .foregroundStyle(.primary.opacity(0.8))
                    Text("All apps are up to date")
                        .font(.title2.weight(.medium))
                        .foregroundStyle(.primary.opacity(0.7))
                }
                Spacer()
            } else if !controller.updates.isEmpty {
                List {
                    ForEach(controller.updates) { update in
                        HStack {
                            Image(nsImage: AppIconProvider.icon(forPath: update.app.path.path(percentEncoded: false)))
                                .resizable()
                                .frame(width: 26, height: 26)

                            VStack(alignment: .leading, spacing: Spacing.hairline) {
                                Text(update.app.name)
                                    .font(.body.weight(.medium))
                                Text("\(update.currentVersion) -> \(update.availableVersion ?? "?")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if controller.updatingIDs.contains(update.id) {
                                ProgressView()
                                    .controlSize(.small)
                                    .frame(width: 60)
                            } else {
                                Button("Update") { controller.startUpdate(update) }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                            }
                        }
                    }
                }
                .listStyle(.inset)
                .background(Surface.content)
                .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large))
                .overlay(
                    RoundedRectangle(cornerRadius: CornerRadius.large)
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                )
                .padding(.horizontal, Spacing.xLarge)
                .padding(.bottom, Spacing.xLarge)
            } else {
                Spacer()
                VStack(spacing: Spacing.large) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: SymbolSize.hero))
                        .foregroundStyle(.primary.opacity(0.4))
                    Text("Click above to check for updates")
                        .font(.title3)
                        .foregroundStyle(.primary.opacity(0.55))
                }
                Spacer()
            }
        }
    }
}
