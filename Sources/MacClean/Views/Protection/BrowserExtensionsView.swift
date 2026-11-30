import AppKit
import SwiftUI
import MacCleanKit

struct BrowserExtensionsView: View {
    @State private var controller = BrowserExtensionsController()
    @State private var pending: BrowserExtensionRecord?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Browser Extensions")
                        .font(.title.weight(.bold))
                    Text("Extensions from Chrome, Brave, Edge, Arc, Firefox, and Safari. Names that match known adware families are marked Suspicious.")
                        .font(.callout)
                        .foregroundStyle(.primary.opacity(0.6))
                }
                Spacer()
                Button {
                    Task { await controller.reload() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(controller.isLoading || controller.isWorking)
            }
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.vertical, Spacing.large)

            if !controller.isLoading && !controller.scan.safariListed {
                Label("Couldn't read the list of Safari extensions. Check Safari Settings > Extensions instead.", systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Spacing.xxLarge)
                    .padding(.bottom, Spacing.medium)
            }

            Group {
                if controller.isLoading {
                    VStack {
                        Spacer()
                        ProgressView().controlSize(.large)
                        Text("Reading extensions...")
                            .font(.body)
                            .foregroundStyle(.primary.opacity(0.6))
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if controller.scan.records.isEmpty {
                    VStack {
                        Spacer()
                        Text("No extensions found in Chrome, Brave, Edge, Arc, Firefox, or Safari")
                            .foregroundStyle(.primary.opacity(0.4))
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(controller.scan.records) { ext in
                        row(ext)
                    }
                    .listStyle(.inset)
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
        .respondsToModuleShortcuts(onScan: { Task { await controller.reload() } }, canScan: !controller.isLoading && !controller.isWorking)
        .alert(
            pending?.confirmationTitle ?? "About this extension",
            isPresented: Binding(
                get: { pending != nil },
                set: { if !$0 { pending = nil } }
            ),
            presenting: pending
        ) { ext in
            Button("Cancel", role: .cancel) { pending = nil }
            Button(actionLabel(for: ext), role: ext.origin == .user ? .destructive : nil) {
                let target = ext
                pending = nil
                Task { await controller.remove(target) }
            }
        } message: { ext in
            Text(ext.confirmationMessage)
        }
        .alert(
            "Browser Extensions",
            isPresented: Binding(
                get: { controller.message != nil },
                set: { if !$0 { controller.message = nil } }
            )
        ) {
            Button("OK", role: .cancel) { controller.message = nil }
        } message: {
            Text(controller.message ?? "")
        }
    }

    private func row(_ ext: BrowserExtensionRecord) -> some View {
        HStack(spacing: Spacing.medium) {
            VStack(alignment: .leading, spacing: Spacing.hairline) {
                HStack(spacing: Spacing.small) {
                    Text(ext.name)
                        .font(.body.weight(.medium))
                    if ext.isSuspicious {
                        tag("Suspicious", color: .red)
                            .help("The name matches a known adware family. This is a hint, not a confirmed detection.")
                    }
                    switch ext.origin {
                    case .policy: tag("Installed by policy", color: .orange)
                    case .component: tag("Built in", color: .gray)
                    case .user, .safariApp: EmptyView()
                    }
                }
                Text(detail(for: ext))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(actionLabel(for: ext)) {
                pending = ext
            }
            .buttonStyle(.bordered)
            .disabled(controller.isWorking)
        }
    }

    private func tag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption)
            .padding(.horizontal, Spacing.xSmall)
            .padding(.vertical, Spacing.hairline)
            .background(color.opacity(0.2))
            .clipShape(Capsule())
    }

    private func detail(for ext: BrowserExtensionRecord) -> String {
        let date = ext.updatedAt?.formatted(date: .abbreviated, time: .omitted)
            ?? "Unknown date"
        var parts = [ext.browser.label]
        if !ext.profile.isEmpty { parts.append(ext.profile) }
        parts.append(date)
        return parts.joined(separator: " - ")
    }

    private func actionLabel(for ext: BrowserExtensionRecord) -> String {
        switch ext.origin {
        case .safariApp: "Open in Settings"
        case .policy, .component: "Details"
        case .user: "Remove"
        }
    }
}
