import SwiftUI
import AppKit
import MacCleanKit

struct ContentView: View {
    @Environment(AppState.self) private var appState
    @State private var visited: Set<SidebarItem> = []
    @State private var history: [SidebarItem] = []
    @State private var historyIndex: Int = -1

    var body: some View {
        @Bindable var state = appState

        NavigationSplitView {
            SidebarView(
                selection: Binding(
                    get: { state.selectedCategory },
                    set: { state.selectCategory($0) }
                ),
                onSelectCategory: { category in
                    state.selectCategory(category)
                }
            )
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
        } detail: {
            if state.selectedCategory == .smartScan {
                SmartScanView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .windowBackgroundColor))
            } else if state.selectedCategory == .settings {
                SettingsPageView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .windowBackgroundColor))
            } else if let activeItem = appState.selectedSidebarItem {
                VStack(spacing: 0) {
                    HStack(spacing: Spacing.small) {
                        Button {
                            appState.selectCategory(state.selectedCategory)
                        } label: {
                            HStack(spacing: Spacing.xSmall) {
                                Image(systemName: "chevron.left")
                                    .font(.subheadline.weight(.semibold))
                                Text(state.selectedCategory.title)
                                    .font(.callout.weight(.medium))
                            }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color(nsColor: .systemBlue))

                        Text("/")
                            .foregroundStyle(.tertiary)
                            .font(.subheadline)

                        Text(activeItem.title)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.primary)

                        Spacer()

                        Menu {
                            ForEach(state.selectedCategory.subItems) { item in
                                Button {
                                    appState.selectItem(item)
                                } label: {
                                    Label(item.title, systemImage: item.icon)
                                }
                            }
                        } label: {
                            HStack(spacing: Spacing.xSmall) {
                                Text("Switch")
                                    .font(.subheadline)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption)
                            }
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, Spacing.small)
                            .padding(.vertical, Spacing.xSmall)
                            .background(Color(nsColor: .controlBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous))
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                    .padding(.horizontal, Spacing.xxLarge)
                    .padding(.top, Spacing.medium)
                    .padding(.bottom, Spacing.small)

                    Divider()

                    ZStack {
                        Surface.content
                            .ignoresSafeArea()

                        ForEach(SidebarItem.allCases, id: \.self) { item in
                            if visited.contains(item) || item == activeItem {
                                let isSelected = item == activeItem
                                moduleView(for: item)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .opacity(isSelected ? 1 : 0)
                                    .allowsHitTesting(isSelected)
                                    .accessibilityHidden(!isSelected)
                                    .environment(\.moduleIsSelected, isSelected)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .background(Surface.content)
            } else {
                CategoryHubView(category: state.selectedCategory)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .windowBackgroundColor))
            }
        }
        .navigationTitle(
            state.selectedCategory == .smartScan ? MCConstants.appName :
            (appState.selectedSidebarItem?.title ?? state.selectedCategory.title)
        )
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                ControlGroup {
                    Button {
                        if historyIndex > 0 {
                            historyIndex -= 1
                            appState.selectItem(history[historyIndex])
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .disabled(historyIndex <= 0)

                    Button {
                        if historyIndex + 1 < history.count {
                            historyIndex += 1
                            appState.selectItem(history[historyIndex])
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(historyIndex >= history.count - 1)
                }
            }
        }
        .onChange(of: appState.selectedSidebarItem, initial: true) { _, newValue in
            guard let newValue else { return }
            visited.insert(newValue)
            if historyIndex >= 0 && historyIndex < history.count && history[historyIndex] == newValue {
                return
            }
            if historyIndex + 1 < history.count {
                history.removeSubrange((historyIndex + 1)...)
            }
            history.append(newValue)
            historyIndex = history.count - 1
        }
    }

    @ViewBuilder
    private func moduleView(for item: SidebarItem) -> some View {
        switch item {
        case .smartScan:
            SmartScanView()
        case .systemJunk:
            SystemJunkView()
        case .mailAttachments:
            ScanModuleView(feature: .mailAttachments)
        case .trashBins:
            ScanModuleView(feature: .trashBins)
        case .diskHogs:
            DiskHogsView()
        case .projectJunk:
            ProjectJunkView()
        case .cleanHistory:
            CleanHistoryView()
        case .malwareRemoval:
            ScanModuleView(feature: .malware)
        case .privacy:
            ScanModuleView(feature: .privacy)
        case .browserExtensions:
            BrowserExtensionsView()
        case .wifiNetworks:
            WiFiNetworksView()
        case .appPermissions:
            AppPermissionsView()
        case .optimization:
            OptimizationView()
        case .maintenance:
            MaintenanceView()
        case .uninstaller:
            UninstallerView(controller: appState.uninstallerController)
        case .unusedApps:
            UnusedAppsView(controller: appState.unusedAppsController)
        case .commandLineTools:
            CommandLineToolsView(controller: appState.commandLineToolsController)
        case .extensions:
            ExtensionsView(controller: appState.extensionsController)
        case .updater:
            UpdaterView()
        case .spaceLens:
            SpaceLensView()
        case .largeOldFiles:
            ScanModuleView(feature: .largeOldFiles)
        case .duplicates:
            DuplicatesView(controller: appState.duplicatesController)
        case .shredder:
            ShredderView()
        case .settings:
            SettingsPageView()
        }
    }
}
