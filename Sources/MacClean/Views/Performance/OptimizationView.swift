import SwiftUI
import MacCleanKit

struct OptimizationView: View {
    @Environment(AppState.self) private var appState: AppState
    @State private var controller = OptimizationController()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Optimization")
                        .font(.title.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("See CPU and memory hogs and force-quit them")
                        .font(.callout)
                        .foregroundStyle(.primary.opacity(0.6))
                }
                Spacer()

                Button {
                    controller.refresh()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Rescan startup items")
            }
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.vertical, Spacing.large)

            Picker("Section", selection: Binding(
                get: { appState.selectedOptimizationTab },
                set: { appState.selectedOptimizationTab = $0 }
            )) {
                Text("Resource Hogs").tag(0)
                Text("Login Items").tag(1)
                Text("Launch Agents").tag(2)
                Text("Launch Daemons").tag(3)
                Text("File Associations").tag(4)
                Text("System AI & Storage").tag(5)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.bottom, Spacing.medium)

            Group {
                if appState.selectedOptimizationTab == 0 {
                    ResourceHogsView()
                } else if appState.selectedOptimizationTab == 4 {
                    FileHandlerView()
                } else if appState.selectedOptimizationTab == 5 {
                    SystemAssetAdvisorView()
                } else if controller.isLoading {
                    VStack(spacing: Spacing.medium) {
                        Spacer()
                        ProgressView()
                            .controlSize(.large)
                            .tint(.primary)
                        Text("Loading items...")
                            .font(.body)
                            .foregroundStyle(.primary.opacity(0.6))
                        Spacer()
                    }
                } else {
                    Group {
                        switch appState.selectedOptimizationTab {
                        case 1:  itemList(items: controller.loginItems)
                        case 2:  itemList(items: controller.launchAgents)
                        case 3:  itemList(items: controller.launchDaemons)
                        default: itemList(items: controller.loginItems)
                        }
                    }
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
        .alert(controller.alertMessage, isPresented: $controller.showAlert) {
            Button("OK") { controller.showAlert = false }
        }
        .task { controller.refresh() }
    }

    @ViewBuilder
    private func itemList(items: [AutoStartItem]) -> some View {
        if items.isEmpty {
            VStack(spacing: Spacing.small) {
                Spacer()
                Image(systemName: "tray")
                    .font(.largeTitle)
                    .foregroundStyle(.tertiary)
                Text("No items found")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            List {
                ForEach(items, id: \.id) { item in
                    ItemRow(item: item, onToggle: { newVal in
                        controller.toggle(item, enabled: newVal)
                    }, onOpenConfig: {
                        controller.openConfig(item)
                    })
                }
            }
            .listStyle(.inset)
        }
    }
}

private struct ItemRow: View {
    let item: AutoStartItem
    let onToggle: (Bool) -> Void
    let onOpenConfig: () -> Void

    private var icon: NSImage? {
        item.bundleIdentifier.flatMap(AppIconProvider.icon(forBundleID:))
            ?? item.programPath.flatMap(AppIconProvider.icon(forExistingPath:))
    }

    var body: some View {
        HStack(spacing: Spacing.small) {

            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 28, height: 28)
            } else {
                Image(systemName: "app.dashed")
                    .font(.title)
                    .foregroundStyle(.tertiary)
                    .frame(width: 28, height: 28)
            }

            VStack(alignment: .leading, spacing: Spacing.hairline) {
                Text(item.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)

                HStack(spacing: Spacing.small) {

                    Text(item.sourceType.displayName)
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, Spacing.xSmall)
                        .padding(.vertical, Spacing.hairline)
                        .background(sourceTypeColor.opacity(0.2))
                        .foregroundStyle(sourceTypeColor)
                        .clipShape(Capsule())

                    if item.isSystem {
                        Text("System")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, Spacing.xSmall)
                            .padding(.vertical, Spacing.hairline)
                            .background(.orange.opacity(0.2))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }
                }
            }

            Spacer(minLength: 0)

            if item.sourceType != .loginItem && item.isSystem {
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                Toggle("", isOn: Binding(
                    get: { item.isEnabled },
                    set: { onToggle($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            if item.hasConfigFile {
                Button(action: onOpenConfig) {
                    Image(systemName: "folder")
                        .font(.subheadline)
                }
                .buttonStyle(.bordered)
                .help("Show config in Finder")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.hairline)
    }

    private var sourceTypeColor: Color {
        switch item.sourceType {
        case .loginItem:    return .blue
        case .launchAgent:  return .orange
        case .launchDaemon: return .purple
        }
    }
}
