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

        return HStack(spacing: Spacing.medium) {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                HStack(spacing: Spacing.small) {
                    Text("Space Lens")
                        .font(.title.weight(.bold))
                        .foregroundStyle(.primary)

                    rootLocationMenu
                }

                if controller.hasScannedData {
                    HStack(spacing: Spacing.small) {
                        Text(controller.currentFormattedSize)
                            .font(.callout.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.primary.opacity(0.85))
                        Text("-")
                            .foregroundStyle(.secondary)
                        Text("\(controller.currentItemCount.formatted()) items")
                            .font(.callout)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        if let share = controller.shareOfRoot {
                            Text("-")
                                .foregroundStyle(.secondary)
                            Text(String(format: "%.1f%% of %@", share * 100, controller.rootDisplayName))
                                .font(.callout)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        if let scannedAt = controller.lastScannedAt {
                            Text("-")
                                .foregroundStyle(.secondary)
                            Text("Cached \(scannedAt, style: .relative) ago")
                                .font(.subheadline)
                                .foregroundStyle(.tertiary)
                        }
                    }
                } else {
                    Text("Instant disk usage explorer and storage map")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 12)

            if controller.hasScannedData && !controller.isScanning {
                HStack(spacing: Spacing.small) {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    TextField("Filter current folder", text: $bindableController.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.callout)
                        .frame(width: 150)
                    if !controller.searchQuery.isEmpty {
                        Button {
                            controller.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Spacing.small)
                .padding(.vertical, Spacing.xSmall)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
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
        .padding(.horizontal, Spacing.xLarge)
        .padding(.vertical, Spacing.large)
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
            HStack(spacing: Spacing.xSmall) {
                Image(systemName: controller.nav.root == MCConstants.home ? "house.fill" : "folder.fill")
                    .font(.subheadline)
                Text(controller.rootDisplayName)
                    .font(.callout.weight(.medium))
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.xSmall)
            .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(controller.isScanning)
    }

    private func navigationBar(controller: SpaceLensController) -> some View {
        @Bindable var bindableController = controller

        return HStack(spacing: Spacing.medium) {
            HStack(spacing: Spacing.hairline) {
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
            .padding(Spacing.hairline)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.xSmall) {
                    ForEach(Array(controller.nav.breadcrumbs.enumerated()), id: \.element) { index, url in
                        let isLast = index == controller.nav.breadcrumbs.count - 1
                        Button {
                            if !isLast {
                                controller.navigate(to: url)
                            }
                        } label: {
                            HStack(spacing: Spacing.xSmall) {
                                if index == 0 {
                                    Image(systemName: url == MCConstants.home ? "house.fill" : "folder.fill")
                                        .font(.caption)
                                }
                                Text(url.lastPathComponent.isEmpty ? url.path(percentEncoded: false) : url.lastPathComponent)
                                    .font(.system(size: 12, weight: isLast ? .semibold : .regular))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isLast ? .primary : .secondary)
                            .padding(.horizontal, Spacing.small)
                            .padding(.vertical, Spacing.xSmall)
                            .background(
                                isLast ? Color.accentColor.opacity(0.12) : Color.clear,
                                in: RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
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
                                .font(.caption.weight(.semibold))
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
                HStack(spacing: Spacing.xSmall) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.caption)
                    Text(controller.sortOrder.rawValue)
                        .font(.callout.weight(.medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, Spacing.small)
                .padding(.vertical, Spacing.xSmall)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, Spacing.xLarge)
        .padding(.vertical, Spacing.small)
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
                .font(.subheadline.weight(.semibold))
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
            VStack(spacing: Spacing.medium) {
                Spacer()
                Image(systemName: controller.searchQuery.isEmpty ? "folder" : "magnifyingglass")
                    .font(.largeTitle)
                    .foregroundStyle(.tertiary)
                Text(controller.searchQuery.isEmpty ? "This folder is empty" : "No matching items")
                    .font(.title3.weight(.semibold))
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
            LazyVStack(spacing: Spacing.hairline) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, node in
                    let rank = sizeRank[node.url] ?? index
                    itemRow(node: node, rank: rank)
                }
            }
            .padding(.horizontal, Spacing.medium)
            .padding(.vertical, Spacing.small)
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.35))
    }

    private func itemRow(node: FileNode, rank: Int) -> some View {
        let share = controller.fraction(of: node)
        let accent = SpaceLensPalette.color(for: node, rankIndex: rank)
        let isHovered = controller.hoveredNodeURL == node.url
        let isSelected = controller.selectedNodeURL == node.url

        return HStack(spacing: Spacing.medium) {
            Image(nsImage: AppIconProvider.icon(forPath: node.url.path(percentEncoded: false)))
                .resizable()
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                HStack(spacing: Spacing.small) {
                    Text(node.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 4)

                    Text(node.formattedTotalSize)
                        .font(.callout.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)

                    Text(share >= 0.001 ? String(format: "%.1f%%", share * 100) : "<0.1%")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }

                HStack(spacing: Spacing.small) {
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
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                        .fixedSize()
                }
            }

            if isHovered {
                HStack(spacing: Spacing.xSmall) {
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
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 14)
            } else {
                Spacer().frame(width: 14)
            }
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                .fill(
                    isHovered
                        ? accent.opacity(0.14)
                        : (isSelected ? Color.accentColor.opacity(0.10) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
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
                .font(.subheadline.weight(.medium))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func inspectorBar(controller: SpaceLensController) -> some View {
        HStack(spacing: Spacing.medium) {
            if let inspected = controller.inspectedNode {
                Image(nsImage: AppIconProvider.icon(forPath: inspected.url.path(percentEncoded: false)))
                    .resizable()
                    .frame(width: 18, height: 18)

                Text(controller.relativePath(for: inspected))
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(inspected.formattedTotalSize)
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                if inspected.isDirectory {
                    Text("- \(inspected.itemCount.formatted()) items")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                }

                Spacer(minLength: 8)

                HStack(spacing: Spacing.small) {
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
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Dismiss") {
                    controller.statusMessage = nil
                }
                .buttonStyle(.plain)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            } else {
                storageDistributionStrip
            }
        }
        .padding(.horizontal, Spacing.xLarge)
        .padding(.vertical, Spacing.medium)
        .frame(height: 44)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.85))
    }

    private var storageDistributionStrip: some View {
        let topNodes = Array(controller.treemapNodes.prefix(6))
        let total = controller.currentNode?.totalSize ?? 0

        return HStack(spacing: Spacing.medium) {
            if total > 0 && !topNodes.isEmpty {
                GeometryReader { geo in
                    HStack(spacing: Spacing.hairline) {
                        ForEach(Array(topNodes.enumerated()), id: \.element.url) { idx, node in
                            let ratio = CGFloat(Double(node.size) / Double(total))
                            RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
                                .fill(SpaceLensPalette.color(for: node, rankIndex: idx))
                                .frame(width: max(4, geo.size.width * ratio))
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(width: 180, height: 8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.medium) {
                        ForEach(Array(topNodes.prefix(4).enumerated()), id: \.element.url) { idx, node in
                            HStack(spacing: Spacing.xSmall) {
                                Circle()
                                    .fill(SpaceLensPalette.color(for: node, rankIndex: idx))
                                    .frame(width: 7, height: 7)
                                Text(node.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary.opacity(0.8))
                                    .lineLimit(1)
                                Text(node.formattedSize)
                                    .font(.subheadline)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else {
                Text("Click any folder to dive in instantly. Right-click items for Finder, Quick Look, or Trash.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
    }

    private var scanningState: some View {
        VStack(spacing: Spacing.xLarge) {
            Spacer()
            ProgressView()
                .controlSize(.large)
            VStack(spacing: Spacing.small) {
                Text("Mapping \(controller.rootDisplayName)...")
                    .font(.title2.weight(.semibold))
                Text("Building full folder index once for instant navigation")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if controller.itemsScanned > 0 {
                HStack(spacing: Spacing.medium) {
                    Label("\(controller.itemsScanned.formatted()) items", systemImage: "doc.on.doc")
                    Text("-")
                        .foregroundStyle(.tertiary)
                    Label(FileSizeFormatter.format(controller.bytesScanned), systemImage: "internaldrive")
                }
                .font(.body.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, Spacing.large)
                .padding(.vertical, Spacing.small)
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
        VStack(spacing: Spacing.xxLarge) {
            Spacer()

            ZStack {
                RoundedRectangle(cornerRadius: CornerRadius.xLarge, style: .continuous)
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
                    .font(.largeTitle)
                    .foregroundStyle(Color(nsColor: .systemBlue))
            }

            VStack(spacing: Spacing.small) {
                Text("Explore What Takes Up Space")
                    .font(.title.weight(.bold))
                Text("Scans your folder tree in parallel once, then lets you dive into any subfolder instantly.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            HStack(spacing: Spacing.medium) {
                Button {
                    controller.openRoot(MCConstants.home)
                } label: {
                    Label("Scan Home Folder", systemImage: "house.fill")
                        .padding(.horizontal, Spacing.small)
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

            VStack(spacing: Spacing.small) {
                Text("Quick Locations")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.tertiary)
                HStack(spacing: Spacing.small) {
                    ForEach(SpaceLensController.quickLocations.dropFirst()) { location in
                        Button {
                            controller.openRoot(location.url)
                        } label: {
                            Label(location.name, systemImage: location.icon)
                                .font(.callout.weight(.medium))
                                .padding(.horizontal, Spacing.medium)
                                .padding(.vertical, Spacing.small)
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
        .padding(Spacing.xxLarge)
    }
}
