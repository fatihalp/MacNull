import SwiftUI
import AppKit
import MacCleanKit

struct ReviewBrowserView: View {
    let data: ReviewData
    let selection: ReviewSelection
    var doneTitle: String = "Done"
    var doneDisabled: Bool = false
    let onDone: () -> Void
    var onReset: (() -> Void)? = nil
    var onClean: (() -> Void)? = nil

    @State private var controller: ReviewBrowserController

    private static let maxRows = 1_000

    init(
        data: ReviewData,
        selection: ReviewSelection,
        initialSectionID: String? = nil,
        doneTitle: String = "Done",
        doneDisabled: Bool = false,
        onDone: @escaping () -> Void,
        onReset: (() -> Void)? = nil,
        onClean: (() -> Void)? = nil
    ) {
        self.data = data
        self.selection = selection
        self.doneTitle = doneTitle
        self.doneDisabled = doneDisabled
        self.onDone = onDone
        self.onReset = onReset
        self.onClean = onClean
        _controller = State(initialValue: ReviewBrowserController(data: data, initialSectionID: initialSectionID))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                categoriesMasterList
                    .frame(width: 320)
                    .background(Surface.subtle)

                Divider()

                detailPane
                    .frame(minWidth: 400, maxWidth: .infinity, maxHeight: .infinity)
                    .background(Surface.content)
            }

            Divider()

            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Surface.content)
    }

    private var categoriesMasterList: some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.small) {
                Text("Categories")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                HStack(spacing: Spacing.xSmall) {
                    Button("All") {
                        selection.applyToAll(.all)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button("Smart") {
                        selection.applyToAll(.smart)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button("None") {
                        selection.applyToAll(.none)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
            .padding(.horizontal, Spacing.large)
            .padding(.vertical, Spacing.medium)

            Divider()

            ScrollView {
                let nonEmptySections = controller.nonEmptySections
                if nonEmptySections.count > 1 {
                    LazyVStack(alignment: .leading, spacing: Spacing.large) {
                        ForEach(nonEmptySections) { section in
                            sectionGroup(section)
                        }
                    }
                    .padding(.vertical, Spacing.small)
                } else if let singleSection = nonEmptySections.first {
                    LazyVStack(spacing: Spacing.hairline) {
                        ForEach(controller.nonEmptyCategoryIDs(in: singleSection), id: \.self) { id in
                            categoryRow(data.categories[id])
                        }
                    }
                    .padding(.horizontal, Spacing.small)
                    .padding(.vertical, Spacing.small)
                } else {
                    LazyVStack(spacing: Spacing.hairline) {
                        ForEach(controller.nonEmptyCategoriesBySize) { category in
                            categoryRow(category)
                        }
                    }
                    .padding(.horizontal, Spacing.small)
                    .padding(.vertical, Spacing.small)
                }
            }
        }
    }

    @ViewBuilder
    private func sectionGroup(_ section: ReviewSection) -> some View {
        let sectionSize = selection.selectedSize(ofSection: section)
        let nonEmptyCatIDs = controller.nonEmptyCategoryIDs(in: section)
        if !nonEmptyCatIDs.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                HStack(spacing: Spacing.small) {
                    Image(systemName: ReviewSectionInfo.icon(for: section.id))
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Color(nsColor: .systemBlue))

                    Text(section.name)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

                    Spacer()

                    if sectionSize > 0 {
                        Text(FileSizeFormatter.format(sectionSize))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color(nsColor: .systemBlue))
                    }

                    ReviewCheckbox(state: selection.state(ofSection: section)) {
                        selection.toggleSection(section)
                    }
                }
                .padding(.horizontal, Spacing.large)
                .padding(.top, Spacing.xSmall)
                .padding(.bottom, Spacing.hairline)

                VStack(spacing: Spacing.hairline) {
                    ForEach(nonEmptyCatIDs, id: \.self) { id in
                        categoryRow(data.categories[id])
                    }
                }
                .padding(.horizontal, Spacing.small)
            }
        }
    }

    private func categoryRow(_ category: ReviewCategory) -> some View {
        let isSelected = category.id == controller.categoryID
        let selectedSize = selection.selectedSize(ofCategory: category.id)
        let isEmpty = category.size == 0
        return HStack(spacing: Spacing.small) {
            ReviewCheckbox(state: selection.state(ofCategory: category.id)) {
                selection.toggleCategory(category.id)
            }
            .disabled(isEmpty)
            .opacity(isEmpty ? 0.35 : 1)

            Button {
                controller.select(category)
            } label: {
                HStack(spacing: Spacing.small) {
                    ReviewCategoryIcon(category: category.category, isEmpty: isEmpty)

                    VStack(alignment: .leading, spacing: Spacing.hairline) {
                        Text(category.category.displayName)
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isEmpty ? Color.secondary : Color.primary)
                            .lineLimit(1)

                        HStack(spacing: Spacing.small) {
                            Text(FileSizeFormatter.format(category.size))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if !isEmpty {
                                SafetyBadge(level: category.category.safetyLevel)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    if selectedSize > 0 {
                        Text(FileSizeFormatter.format(selectedSize))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(nsColor: .systemBlue))
                            .padding(.horizontal, Spacing.small)
                            .padding(.vertical, Spacing.hairline)
                            .background(Color(nsColor: .systemBlue).opacity(0.12), in: Capsule())
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, Spacing.small)
        .padding(.vertical, Spacing.small)
        .background(
            isSelected ? Color(nsColor: .systemBlue).opacity(0.12) : Color.clear,
            in: RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
        )
        .help(category.category.tooltip)
    }

    @ViewBuilder
    private var detailPane: some View {
        if let category = controller.currentCategory {
            VStack(alignment: .leading, spacing: 0) {
                detailHeader(category)

                Divider()

                if controller.isDrilled {
                    breadcrumb(category)
                    Divider()
                }

                nodeList(category)
            }
        } else {
            VStack {
                Spacer()
                Text("Select a category to view details")
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func detailHeader(_ category: ReviewCategory) -> some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    HStack(spacing: Spacing.small) {
                        Text(category.category.displayName)
                            .font(.title2.weight(.bold))

                        Text(FileSizeFormatter.format(category.size))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.secondary)

                        SafetyBadge(level: category.category.safetyLevel)
                    }

                    Text(ReviewCategoryInfo.description(for: category.category))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()
            }

            HStack(spacing: Spacing.small) {
                HStack(spacing: Spacing.small) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.subheadline)

                    TextField("Search items...", text: $controller.searchText)
                        .textFieldStyle(.plain)
                        .font(.callout)

                    if !controller.searchText.isEmpty {
                        Button {
                            controller.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .font(.subheadline)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Spacing.small)
                .padding(.vertical, Spacing.xSmall)
                .background(Surface.subtle, in: RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5)
                )
                .frame(maxWidth: 220)

                Spacer()

                if !category.groups.isEmpty {
                    HStack(spacing: Spacing.small) {
                        Button("Select All") {
                            selection.apply(.all, toCategory: category.id)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .keyboardShortcut("a", modifiers: .command)

                        Button("Smart") {
                            selection.apply(.smart, toCategory: category.id)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        if category.category == .projectJunk {
                            Button("Select > 1 GB") {
                                selection.selectOver1GB(inCategory: category.id)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        Button("Deselect") {
                            selection.apply(.none, toCategory: category.id)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Toggle(isOn: $controller.onlyLargeFiles) {
                            Text(controller.largeFileFilterLabel(for: category))
                                .font(.subheadline.weight(.medium))
                        }
                        .toggleStyle(.button)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(.horizontal, Spacing.xLarge)
        .padding(.vertical, Spacing.medium)
    }

    private func breadcrumb(_ category: ReviewCategory) -> some View {
        HStack(spacing: Spacing.small) {
            Button {
                controller.goBack()
            } label: {
                HStack(spacing: Spacing.xSmall) {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                    Text(controller.drillPath.count > 1 ? controller.drillPath[controller.drillPath.count - 2].name : category.category.displayName)
                        .font(.callout.weight(.medium))
                }
                .foregroundStyle(Color(nsColor: .systemBlue))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Text(">")
                .foregroundStyle(.tertiary)

            Text(controller.drillPath.last?.name ?? "")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.primary)

            Spacer()
        }
        .padding(.horizontal, Spacing.xLarge)
        .padding(.vertical, Spacing.small)
        .background(Surface.subtle)
    }

    @ViewBuilder
    private func nodeList(_ category: ReviewCategory) -> some View {
        let baseNodes = controller.baseNodes(in: category)
        let filteredNodes = controller.filteredNodes(in: category)

        if category.groups.isEmpty {
            VStack(spacing: Spacing.small) {
                Spacer()
                Image(systemName: "checkmark.circle")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("Nothing to clean in this category")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if controller.isLoadingChildren {
            VStack {
                Spacer()
                ProgressView().controlSize(.small)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if baseNodes.isEmpty {
            VStack(spacing: Spacing.small) {
                Spacer()
                Image(systemName: "folder")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("This folder is empty")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if filteredNodes.isEmpty {
            VStack(spacing: Spacing.small) {
                Spacer()
                Image(systemName: "magnifyingglass")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("No items match your filter")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filteredNodes.prefix(Self.maxRows)) { node in
                        nodeRow(node, category: category)
                        Divider()
                            .padding(.leading, 44)
                    }
                    if filteredNodes.count > Self.maxRows {
                        Text("Showing the largest \(Self.maxRows) of \(filteredNodes.count) items")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, Spacing.medium)
                    }
                }
                .padding(.horizontal, Spacing.large)
                .padding(.vertical, Spacing.xSmall)
            }
            .id(controller.drillPath.last?.id ?? "category-\(category.id)")
        }
    }

    private func nodeRow(_ node: ReviewNode, category: ReviewCategory) -> some View {
        let state = selection.state(of: node.range)
        let showChevron = !node.isLeaf && category.category != .systemLogs && category.category != .userLogs || controller.isDrilled && !node.isLeaf
        return HStack(spacing: Spacing.medium) {
            ReviewCheckbox(state: state) {
                selection.toggle(node, category: category.id)
            }
            ReviewFileIcon(path: node.iconPath)
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: Spacing.hairline) {
                if category.category == .projectJunk {
                    let info = projectJunkInfo(for: node)
                    HStack(alignment: .center, spacing: Spacing.small) {
                        Text(info.junkName)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if !info.projectName.isEmpty {
                            Text(info.projectName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color(nsColor: .systemBlue))
                                .padding(.horizontal, Spacing.small)
                                .padding(.vertical, 1.5)
                                .background(Color(nsColor: .systemBlue).opacity(0.12), in: Capsule())
                                .lineLimit(1)
                        }
                    }
                } else {
                    Text(node.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if !node.basePath.isEmpty && node.basePath != node.name {
                        Text((node.basePath as NSString).abbreviatingWithTildeInPath)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                if node.appIsRunning || node.isSensitive || node.isAIConversation || node.isOldVersion {
                    HStack(spacing: Spacing.small) {
                        if node.appIsRunning {
                            Label(
                                "App is open",
                                systemImage: "lock.fill"
                            )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.orange)
                        }
                        if node.isSensitive {
                            Label(
                                "Sensitive path",
                                systemImage: "exclamationmark.shield.fill"
                            )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.red)
                        }
                        if node.isAIConversation {
                            Label(
                                "AI History",
                                systemImage: "bubble.left.and.bubble.right.fill"
                            )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.purple)
                        }
                        if node.isOldVersion {
                            Label(
                                "Old Version",
                                systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90"
                            )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Spacer(minLength: 8)
            Text(FileSizeFormatter.format(node.size))
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 76, alignment: .trailing)
            if showChevron {
                Button {
                    controller.drill(into: node)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Color.clear
                    .frame(width: 20)
            }
        }
        .padding(.horizontal, Spacing.small)
        .padding(.vertical, Spacing.small)
        .contentShape(Rectangle())
        .onTapGesture {
            selection.toggle(node, category: category.id)
        }
        .help(node.basePath)
        .contextMenu {
            Button("Quick Look") {
                QuickLookPresenter.shared.preview(path: node.basePath)
            }
            Button("Reveal in Finder") {
                WorkspaceActions.revealInFinder(URL(filePath: node.basePath))
            }
            if !node.isLeaf {
                Button("Show Contents") { controller.drill(into: node) }
            }
        }
    }

    private func projectJunkInfo(for node: ReviewNode) -> (junkName: String, projectName: String) {
        if let openParen = node.name.range(of: " (", options: .backwards),
           node.name.hasSuffix(")") {
            let junk = String(node.name[..<openParen.lowerBound])
            let project = String(node.name[openParen.upperBound..<node.name.index(before: node.name.endIndex)])
            if !project.isEmpty {
                return (junkName: junk, projectName: project)
            }
        }
        let junkName = (node.basePath as NSString).lastPathComponent
        let parentDir = (node.basePath as NSString).deletingLastPathComponent
        let projectName = (parentDir as NSString).lastPathComponent
        return (junkName: junkName.isEmpty ? node.name : junkName,
                projectName: projectName.isEmpty ? "" : projectName)
    }

    private var bottomBar: some View {
        HStack(spacing: Spacing.medium) {
            if let locked = selection.lockedSummary {
                HStack(spacing: Spacing.xSmall) {
                    Image(systemName: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Text("\(locked.appCount) open app\(locked.appCount == 1 ? "" : "s") skipped (\(FileSizeFormatter.format(locked.bytes)))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, Spacing.large)
            } else {
                Spacer()
                    .frame(width: 16)
            }

            Spacer()

            HStack(spacing: Spacing.small) {
                Text("\(selection.selectedCount.formatted()) Items Selected")
                    .font(.callout.weight(.medium))
                Text("-")
                    .foregroundStyle(.tertiary)
                Text(FileSizeFormatter.format(selection.selectedSize))
                    .font(.callout.weight(.bold))
                    .foregroundStyle(Color(nsColor: .systemBlue))
                    .monospacedDigit()
            }

            HStack(spacing: Spacing.small) {
                if let onReset {
                    Button {
                        onReset()
                    } label: {
                        HStack(spacing: Spacing.xSmall) {
                            Image(systemName: "house.fill")
                                .font(.subheadline)
                            Text("Dashboard")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .help("Return to Home Dashboard")
                }

                if let onClean {
                    Button("Back", action: onDone)
                        .buttonStyle(.bordered)
                        .controlSize(.regular)

                    Button("Clean (\(FileSizeFormatter.format(selection.selectedSize)))", action: onClean)
                        .buttonStyle(.borderedProminent)
                        .tint(Color(nsColor: .systemBlue))
                        .controlSize(.regular)
                        .disabled(selection.selectedCount == 0)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button(doneTitle, action: onDone)
                        .buttonStyle(.borderedProminent)
                        .tint(Color(nsColor: .systemBlue))
                        .controlSize(.regular)
                        .disabled(doneDisabled)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.trailing, Spacing.large)
        }
        .frame(height: 50)
        .background(Surface.content)
    }
}
