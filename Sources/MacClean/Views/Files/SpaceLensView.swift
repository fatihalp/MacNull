import SwiftUI
import MacCleanKit

struct SpaceLensView: View {
    @Environment(AppState.self) private var appState

    private var controller: SpaceLensController {
        appState.spaceLensController
    }

    var body: some View {
        @Bindable var controller = appState.spaceLensController

        VStack(spacing: 0) {
            topToolbar(controller: controller)
            Divider()

            if controller.isScanning {
                scanningState
            } else if controller.hasScannedData {
                navigationBar(controller: controller)
                Divider()
                workspaceContent(controller: controller)
                Divider()
                inspectorBar(controller: controller)
            } else {
                emptyState
            }
        }
        .respondsToModuleShortcuts(
            onScan: controller.startScan,
            canScan: !controller.isScanning
        )
        .alert(
            deletionAlertTitle,
            isPresented: Binding(
                get: { controller.pendingDeletion != nil },
                set: { if !$0 { controller.pendingDeletion = nil } }
            )
        ) {
            Button("Cancel", role: .cancel) {
                controller.pendingDeletion = nil
            }
            Button(
                controller.pendingDeletion?.action == .permanent ? "Delete Permanently" : "Move to Trash",
                role: .destructive
            ) {
                controller.confirmDeletion()
            }
        } message: {
            if let pending = controller.pendingDeletion {
                if pending.action == .permanent {
                    Text("This will permanently delete \(pending.node.name) (\(pending.node.formattedTotalSize)). This action cannot be undone.")
                } else {
                    Text("This will move \(pending.node.name) (\(pending.node.formattedTotalSize)) to the Trash. You can restore it from the Trash if needed.")
                }
            }
        }
    }

    private var deletionAlertTitle: String {
        guard let pending = controller.pendingDeletion else { return "" }
        if pending.action == .permanent {
            return "Permanently delete \"\(pending.node.name)\"?"
        }
        return "Move \"\(pending.node.name)\" to Trash?"
    }

    private func topToolbar(controller: SpaceLensController) -> some View {
        @Bindable var bindableController = controller

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("Space Lens")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.primary)

                    rootLocationMenu
                }

                if controller.hasScannedData {
                    HStack(spacing: 6) {
                        Text(controller.currentFormattedSize)
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.primary.opacity(0.85))
                        Text("-")
                            .foregroundStyle(.secondary)
                        Text("\(controller.currentItemCount.formatted()) items")
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        if let share = controller.shareOfRoot {
                            Text("-")
                                .foregroundStyle(.secondary)
                            Text(String(format: "%.1f%% of %@", share * 100, controller.rootDisplayName))
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        if let scannedAt = controller.lastScannedAt {
                            Text("-")
                                .foregroundStyle(.secondary)
                            Text("Cached \(scannedAt, style: .relative) ago")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                    }
                } else {
                    Text("Instant disk usage explorer and storage map")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 12)

            if controller.hasScannedData && !controller.isScanning {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField("Filter current folder", text: $bindableController.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .frame(width: 150)
                    if !controller.searchQuery.isEmpty {
                        Button {
                            controller.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                )

                Picker("View", selection: $bindableController.layoutMode) {
                    ForEach(SpaceLensController.LayoutMode.allCases) { mode in
                        Label(mode.rawValue, systemImage: mode.icon).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
            }

            if !controller.isScanning {
                Button {
                    controller.startScan()
                } label: {
                    Label(controller.hasScannedData ? "Rescan" : "Scan", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(nsColor: .systemBlue))
                .controlSize(.regular)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var rootLocationMenu: some View {
        Menu {
            ForEach(SpaceLensController.quickLocations) { location in
                Button {
                    controller.openRoot(location.url)
                } label: {
                    Label(location.name, systemImage: location.icon)
                }
            }
            Divider()
            Button {
                controller.chooseFolderAndScan()
            } label: {
                Label("Choose Folder...", systemImage: "folder.badge.plus")
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: controller.nav.root == MCConstants.home ? "house.fill" : "folder.fill")
                    .font(.system(size: 11))
                Text(controller.rootDisplayName)
                    .font(.system(size: 12, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(controller.isScanning)
    }

    private func navigationBar(controller: SpaceLensController) -> some View {
        @Bindable var bindableController = controller

        return HStack(spacing: 10) {
            HStack(spacing: 2) {
                navIconButton("chevron.left", disabled: !controller.nav.canGoBack, help: "Back") {
                    controller.goBack()
                }
                navIconButton("chevron.right", disabled: !controller.nav.canGoForward, help: "Forward") {
                    controller.goForward()
                }
                navIconButton("chevron.up", disabled: !controller.nav.canGoUp, help: "Parent folder") {
                    controller.goUp()
                }
            }
            .padding(2)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(controller.nav.breadcrumbs.enumerated()), id: \.element) { index, url in
                        let isLast = index == controller.nav.breadcrumbs.count - 1
                        Button {
                            if !isLast {
                                controller.navigate(to: url)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                if index == 0 {
                                    Image(systemName: url == MCConstants.home ? "house.fill" : "folder.fill")
                                        .font(.system(size: 10))
                                }
                                Text(url.lastPathComponent.isEmpty ? url.path(percentEncoded: false) : url.lastPathComponent)
                                    .font(.system(size: 12, weight: isLast ? .semibold : .regular))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isLast ? .primary : .secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(
                                isLast ? Color.accentColor.opacity(0.12) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Reveal in Finder") {
                                controller.revealURLInFinder(url)
                            }
                            Button("Copy Path") {
                                controller.copyURLPath(url)
                            }
                            if index > 0, let breadcrumbNode = controller.node(for: url) {
                                Divider()
                                Button("Move to Trash", role: .destructive) {
                                    controller.requestMoveToTrash(breadcrumbNode)
                                }
                                Button("Delete Permanently...", role: .destructive) {
                                    controller.requestPermanentDelete(breadcrumbNode)
                                }
                            }
                        }

                        if !isLast {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }

            Spacer(minLength: 8)

            Menu {
                Picker("Sort By", selection: $bindableController.sortOrder) {
                    ForEach(SpaceLensController.SortOrder.allCases) { order in
                        Text("Sort by \(order.rawValue)").tag(order)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 10))
                    Text(controller.sortOrder.rawValue)
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.6))
    }

    private func navIconButton(
        _ systemImage: String,
        disabled: Bool,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(disabled ? .quaternary : .primary)
        .disabled(disabled)
        .help(help)
    }

    @ViewBuilder
    private func workspaceContent(controller: SpaceLensController) -> some View {
        let items = controller.displayedChildren

        if items.isEmpty {
            VStack(spacing: 10) {
                Spacer()
                Image(systemName: controller.searchQuery.isEmpty ? "folder" : "magnifyingglass")
                    .font(.system(size: 36))
                    .foregroundStyle(.tertiary)
                Text(controller.searchQuery.isEmpty ? "This folder is empty" : "No matching items")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                if !controller.searchQuery.isEmpty {
                    Button("Clear Filter") {
                        controller.searchQuery = ""
                    }
                    .buttonStyle(.bordered)
                } else if controller.nav.canGoUp {
                    Button("Go Up") {
                        controller.goUp()
                    }
                    .buttonStyle(.bordered)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            switch controller.layoutMode {
            case .split:
                GeometryReader { geo in
                    let listWidth = min(max(geo.size.width * 0.40, 310), 460)
                    HStack(spacing: 0) {
                        rankedListView(items: items)
                            .frame(width: listWidth)
                        Divider()
                        SpaceLensTreemapView(controller: controller)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            case .map:
                SpaceLensTreemapView(controller: controller)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .list:
                rankedListView(items: items)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func rankedListView(items: [FileNode]) -> some View {
        let sizeRank = controller.treemapRankByURL

        return ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, node in
                    let rank = sizeRank[node.url] ?? index
                    itemRow(node: node, rank: rank)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.35))
    }

    private func itemRow(node: FileNode, rank: Int) -> some View {
        let share = controller.fraction(of: node)
        let accent = SpaceLensPalette.color(for: node, rankIndex: rank)
        let isHovered = controller.hoveredNodeURL == node.url
        let isSelected = controller.selectedNodeURL == node.url

        return HStack(spacing: 10) {
            Image(nsImage: AppIconProvider.icon(forPath: node.url.path(percentEncoded: false)))
                .resizable()
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(node.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 4)

                    Text(node.formattedTotalSize)
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)

                    Text(share >= 0.001 ? String(format: "%.1f%%", share * 100) : "<0.1%")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }

                HStack(spacing: 8) {
                    GeometryReader { barGeo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(0.08))
                            Capsule()
                                .fill(accent)
                                .frame(width: max(3, barGeo.size.width * CGFloat(min(max(share, 0), 1))))
                        }
                    }
                    .frame(height: 4)

                    Text(node.isDirectory ? "\(node.itemCount.formatted()) items" : node.fileTypeCategory.label)
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                        .fixedSize()
                }
            }

            if isHovered {
                HStack(spacing: 4) {
                    rowActionButton("eye", help: "Quick Look") {
                        controller.quickLook(node)
                    }
                    rowActionButton("folder", help: "Reveal in Finder") {
                        controller.revealInFinder(node)
                    }
                    rowActionButton("trash", tint: .red, help: "Move to Trash") {
                        controller.requestMoveToTrash(node)
                    }
                }
            } else if node.isDirectory {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 14)
            } else {
                Spacer().frame(width: 14)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    isHovered
                        ? accent.opacity(0.14)
                        : (isSelected ? Color.accentColor.opacity(0.10) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isHovered ? accent.opacity(0.45) : Color.clear,
                    lineWidth: 1
                )
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                controller.hoveredNodeURL = node.url
            } else if controller.hoveredNodeURL == node.url {
                controller.hoveredNodeURL = nil
            }
        }
        .onTapGesture(count: 2) {
            if !node.isDirectory {
                controller.quickLook(node)
            }
        }
        .simultaneousGesture(
            TapGesture(count: 1).onEnded {
                if node.isDirectory {
                    controller.drillInto(node)
                } else {
                    controller.selectedNodeURL = node.url
                }
            }
        )
        .contextMenu {
            if node.isDirectory {
                Button("Open Folder") {
                    controller.drillInto(node)
                }
            } else {
                Button("Quick Look") {
                    controller.quickLook(node)
                }
                Button("Open") {
                    controller.openItem(node)
                }
            }
            Button("Reveal in Finder") {
                controller.revealInFinder(node)
            }
            Button("Copy Path") {
                controller.copyPath(node)
            }
            Divider()
            Button("Move to Trash", role: .destructive) {
                controller.requestMoveToTrash(node)
            }
            Button("Delete Permanently...", role: .destructive) {
                controller.requestPermanentDelete(node)
            }
        }
    }

    private func rowActionButton(
        _ systemImage: String,
        tint: Color = .secondary,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func inspectorBar(controller: SpaceLensController) -> some View {
        HStack(spacing: 12) {
            if let inspected = controller.inspectedNode {
                Image(nsImage: AppIconProvider.icon(forPath: inspected.url.path(percentEncoded: false)))
                    .resizable()
                    .frame(width: 18, height: 18)

                Text(controller.relativePath(for: inspected))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(inspected.formattedTotalSize)
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                if inspected.isDirectory {
                    Text("- \(inspected.itemCount.formatted()) items")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                }

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    if !inspected.isDirectory {
                        Button("Quick Look") {
                            controller.quickLook(inspected)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    Button("Finder") {
                        controller.revealInFinder(inspected)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Button("Trash", role: .destructive) {
                        controller.requestMoveToTrash(inspected)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(controller.isDeleting)
                }
            } else if let status = controller.statusMessage {
                Image(systemName: "info.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text(status)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Dismiss") {
                    controller.statusMessage = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            } else {
                storageDistributionStrip
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(height: 44)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.85))
    }

    private var storageDistributionStrip: some View {
        let topNodes = Array(controller.treemapNodes.prefix(6))
        let total = controller.currentNode?.totalSize ?? 0

        return HStack(spacing: 12) {
            if total > 0 && !topNodes.isEmpty {
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        ForEach(Array(topNodes.enumerated()), id: \.element.url) { idx, node in
                            let ratio = CGFloat(Double(node.size) / Double(total))
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(SpaceLensPalette.color(for: node, rankIndex: idx))
                                .frame(width: max(4, geo.size.width * ratio))
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(width: 180, height: 8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(topNodes.prefix(4).enumerated()), id: \.element.url) { idx, node in
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(SpaceLensPalette.color(for: node, rankIndex: idx))
                                    .frame(width: 7, height: 7)
                                Text(node.name)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.primary.opacity(0.8))
                                    .lineLimit(1)
                                Text(node.formattedSize)
                                    .font(.system(size: 11))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else {
                Text("Click any folder to dive in instantly. Right-click items for Finder, Quick Look, or Trash.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
    }

    private var scanningState: some View {
        VStack(spacing: 18) {
            Spacer()
            ProgressView()
                .controlSize(.large)
            VStack(spacing: 6) {
                Text("Mapping \(controller.rootDisplayName)...")
                    .font(.system(size: 17, weight: .semibold))
                Text("Building full folder index once for instant navigation")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            if controller.itemsScanned > 0 {
                HStack(spacing: 12) {
                    Label("\(controller.itemsScanned.formatted()) items", systemImage: "doc.on.doc")
                    Text("-")
                        .foregroundStyle(.tertiary)
                    Label(FileSizeFormatter.format(controller.bytesScanned), systemImage: "internaldrive")
                }
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
            }
            Button("Cancel") {
                controller.cancelScan()
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.22, green: 0.52, blue: 0.96).opacity(0.18),
                                Color(red: 0.56, green: 0.42, blue: 0.90).opacity(0.12),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 76, height: 76)
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(Color(nsColor: .systemBlue))
            }

            VStack(spacing: 8) {
                Text("Explore What Takes Up Space")
                    .font(.system(size: 20, weight: .bold))
                Text("Scans your folder tree in parallel once, then lets you dive into any subfolder instantly.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            HStack(spacing: 10) {
                Button {
                    controller.openRoot(MCConstants.home)
                } label: {
                    Label("Scan Home Folder", systemImage: "house.fill")
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(nsColor: .systemBlue))
                .controlSize(.large)

                Button {
                    controller.chooseFolderAndScan()
                } label: {
                    Label("Choose Folder...", systemImage: "folder.badge.plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }

            VStack(spacing: 8) {
                Text("Quick Locations")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.tertiary)
                HStack(spacing: 8) {
                    ForEach(SpaceLensController.quickLocations.dropFirst()) { location in
                        Button {
                            controller.openRoot(location.url)
                        } label: {
                            Label(location.name, systemImage: location.icon)
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
