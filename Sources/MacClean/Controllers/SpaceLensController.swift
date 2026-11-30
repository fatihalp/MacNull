import Foundation
import Observation
import AppKit
import MacCleanKit

@MainActor @Observable
final class SpaceLensController {
    enum LayoutMode: String, CaseIterable, Identifiable {
        case split = "Split"
        case map = "Map"
        case list = "List"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .split: "rectangle.split.2x1"
            case .map: "square.grid.2x2"
            case .list: "list.bullet"
            }
        }
    }

    enum SortOrder: String, CaseIterable, Identifiable {
        case size = "Size"
        case name = "Name"
        case items = "Items"

        var id: String { rawValue }
    }

    enum DeleteAction: Equatable {
        case trash
        case permanent
    }

    struct PendingDeletion: Equatable {
        let node: FileNode
        let action: DeleteAction

        static func == (lhs: PendingDeletion, rhs: PendingDeletion) -> Bool {
            lhs.node.url == rhs.node.url && lhs.action == rhs.action
        }
    }

    struct QuickLocation: Identifiable {
        let id: String
        let name: String
        let icon: String
        let url: URL
    }

    static var quickLocations: [QuickLocation] {
        [
            QuickLocation(id: "home", name: "Home", icon: "house", url: MCConstants.home),
            QuickLocation(id: "downloads", name: "Downloads", icon: "arrow.down.circle", url: MCConstants.downloads),
            QuickLocation(id: "documents", name: "Documents", icon: "doc.text", url: MCConstants.home.appending(path: "Documents")),
            QuickLocation(id: "desktop", name: "Desktop", icon: "menubar.dock.rectangle", url: MCConstants.home.appending(path: "Desktop")),
            QuickLocation(id: "applications", name: "Applications", icon: "square.grid.2x2", url: URL(filePath: "/Applications")),
        ]
    }

    private struct CachedTree {
        let rootPath: String
        let tree: FileNode
        var index: [String: FileNode]
        let scannedAt: Date
    }

    private(set) var scannedRoot: FileNode?
    private(set) var currentNode: FileNode?
    private(set) var lastScannedAt: Date?
    private(set) var isScanning = false
    private(set) var itemsScanned = 0
    private(set) var bytesScanned: UInt64 = 0
    private(set) var isDeleting = false
    var statusMessage: String?

    var nav = SpaceLensNavigation(root: MCConstants.home)
    var layoutMode: LayoutMode = .split
    var sortOrder: SortOrder = .size {
        didSet {
            if oldValue != sortOrder {
                rebuildDisplayedCache()
            }
        }
    }
    var searchQuery = "" {
        didSet {
            if oldValue != searchQuery {
                rebuildDisplayedCache()
            }
        }
    }
    var hoveredNodeURL: URL?
    var selectedNodeURL: URL?
    var pendingDeletion: PendingDeletion?

    private(set) var displayedChildren: [FileNode] = []
    private(set) var treemapNodes: [TreemapNode] = []
    private(set) var treemapRankByURL: [URL: Int] = [:]
    private(set) var layoutRevision: UInt64 = 0

    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var cacheLoadTask: Task<Void, Never>?
    @ObservationIgnored private var cacheSaveTask: Task<Void, Never>?
    @ObservationIgnored private var cachedRoots: [String: CachedTree] = [:]
    @ObservationIgnored private var nodeIndex: [String: FileNode] = [:]
    @ObservationIgnored private var cachedTreemapSize: CGSize = .zero
    @ObservationIgnored private var cachedTreemapRevision: UInt64 = 0
    @ObservationIgnored private var cachedTreemapRects: [TreemapRect] = []
    private let scanner = FileTreeScanner()
    private let engine: CleaningEngine

    init(engine: CleaningEngine = CleaningEngine()) {
        self.engine = engine
        loadPersistedCache()
    }

    var hasScannedData: Bool {
        currentNode != nil
    }

    var rootDisplayName: String {
        let root = nav.root
        if root == MCConstants.home {
            return root.lastPathComponent
        }
        return root.lastPathComponent.isEmpty ? root.path(percentEncoded: false) : root.lastPathComponent
    }

    var currentFormattedSize: String {
        currentNode?.formattedTotalSize ?? ""
    }

    var currentItemCount: Int {
        currentNode?.itemCount ?? 0
    }

    var shareOfRoot: Double? {
        guard let root = scannedRoot, let current = currentNode,
              Self.normalizedPath(root.url) != Self.normalizedPath(current.url),
              root.totalSize > 0 else {
            return nil
        }
        return Double(current.totalSize) / Double(root.totalSize)
    }

    func treemapRects(in size: CGSize) -> [TreemapRect] {
        guard size.width > 0, size.height > 0, !treemapNodes.isEmpty else { return [] }
        if cachedTreemapSize == size && cachedTreemapRevision == layoutRevision {
            return cachedTreemapRects
        }
        let rects = SquarifiedTreemap.layout(
            nodes: treemapNodes,
            in: CGRect(origin: .zero, size: size)
        )
        cachedTreemapSize = size
        cachedTreemapRevision = layoutRevision
        cachedTreemapRects = rects
        return rects
    }

    private func rebuildDisplayedCache() {
        guard let current = currentNode else {
            displayedChildren = []
            treemapNodes = []
            treemapRankByURL = [:]
            layoutRevision &+= 1
            return
        }
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered: [FileNode]
        if trimmed.isEmpty {
            filtered = current.children
        } else {
            filtered = current.children.filter {
                $0.name.localizedCaseInsensitiveContains(trimmed)
            }
        }
        switch sortOrder {
        case .size:
            displayedChildren = trimmed.isEmpty ? filtered : filtered.sorted { $0.totalSize > $1.totalSize }
        case .name:
            displayedChildren = filtered.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .items:
            displayedChildren = filtered.sorted { $0.itemCount > $1.itemCount }
        }
        let nodes = displayedChildren
            .filter { $0.totalSize > 0 }
            .prefix(48)
            .map { child in
                TreemapNode(
                    name: child.name,
                    size: child.totalSize,
                    url: child.url,
                    isDirectory: child.isDirectory,
                    fileExtension: child.fileExtension
                )
            }
        treemapNodes = nodes
        treemapRankByURL = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { ($0.element.url, $0.offset) })
        layoutRevision &+= 1
    }

    var inspectedNode: FileNode? {
        if let hovered = hoveredNodeURL, let node = nodeIndex[Self.normalizedPath(hovered)] {
            return node
        }
        if let selected = selectedNodeURL, let node = nodeIndex[Self.normalizedPath(selected)] {
            return node
        }
        return nil
    }

    func node(for url: URL) -> FileNode? {
        nodeIndex[Self.normalizedPath(url)]
    }

    func startScan() {
        if hasScannedData {
            rescan()
        } else {
            openRoot(nav.root)
        }
    }

    func rescan() {
        scan(root: nav.root)
    }

    func openRoot(_ root: URL) {
        let targetPath = Self.normalizedPath(root)
        if let cached = cachedRoots[targetPath] {
            activateTree(cached.tree, index: cached.index, scannedAt: cached.scannedAt, root: root)
            return
        }
        let sortedCaches = cachedRoots.values.sorted { $0.scannedAt > $1.scannedAt }
        for cached in sortedCaches {
            if let subtree = cached.index[targetPath], subtree.isDirectory {
                var subIndex: [String: FileNode] = [:]
                Self.indexNodes(subtree, into: &subIndex)
                activateTree(subtree, index: subIndex, scannedAt: cached.scannedAt, root: subtree.url)
                return
            }
        }
        scan(root: root)
    }

    func scan(root: URL) {
        scanTask?.cancel()
        nav.reset(to: root)
        isScanning = true
        itemsScanned = 0
        bytesScanned = 0
        hoveredNodeURL = nil
        selectedNodeURL = nil
        statusMessage = nil
        searchQuery = ""

        scanTask = Task {
            let tree = await scanner.scanTree(root: root) { items, bytes in
                Task { @MainActor in
                    self.itemsScanned = items
                    self.bytesScanned = bytes
                }
            }
            guard !Task.isCancelled else { return }

            let scannedAt = Date()
            var index: [String: FileNode] = [:]
            Self.indexNodes(tree, into: &index)
            let rootPath = Self.normalizedPath(root)
            self.cachedRoots[rootPath] = CachedTree(
                rootPath: rootPath,
                tree: tree,
                index: index,
                scannedAt: scannedAt
            )
            self.nodeIndex = index
            self.scannedRoot = tree
            self.currentNode = tree
            self.lastScannedAt = scannedAt
            self.rebuildDisplayedCache()
            self.isScanning = false
            self.persistCache()
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
    }

    func chooseFolderAndScan() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Scan Folder"
        panel.message = "Choose a folder to analyze disk usage."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openRoot(url)
    }

    func drillInto(_ node: FileNode) {
        guard node.isDirectory else {
            selectedNodeURL = node.url
            return
        }
        nav.drillInto(node.url)
        syncCurrentNode()
    }

    func drillInto(url: URL) {
        guard let node = nodeIndex[Self.normalizedPath(url)] else { return }
        drillInto(node)
    }

    func goUp() {
        guard nav.canGoUp else { return }
        nav.up()
        syncCurrentNode()
    }

    func goHome() {
        guard nav.canGoUp else { return }
        nav.home()
        syncCurrentNode()
    }

    func navigate(to url: URL) {
        nav.navigate(to: url)
        syncCurrentNode()
    }

    func goBack() {
        guard nav.canGoBack else { return }
        nav.goBack()
        syncCurrentNode()
    }

    func goForward() {
        guard nav.canGoForward else { return }
        nav.goForward()
        syncCurrentNode()
    }

    func revealInFinder(_ node: FileNode) {
        WorkspaceActions.revealInFinder(node.url)
    }

    func revealURLInFinder(_ url: URL) {
        WorkspaceActions.revealInFinder(url)
    }

    func openItem(_ node: FileNode) {
        WorkspaceActions.open(node.url)
    }

    func quickLook(_ node: FileNode) {
        QuickLookPresenter.shared.preview(path: node.url.path(percentEncoded: false))
    }

    func copyPath(_ node: FileNode) {
        copyURLPath(node.url)
    }

    func copyURLPath(_ url: URL) {
        WorkspaceActions.copyToClipboard(url.path(percentEncoded: false))
        statusMessage = "Copied path to clipboard"
    }

    func requestMoveToTrash(_ node: FileNode) {
        pendingDeletion = PendingDeletion(node: node, action: .trash)
    }

    func requestPermanentDelete(_ node: FileNode) {
        pendingDeletion = PendingDeletion(node: node, action: .permanent)
    }

    func confirmDeletion() {
        guard let pending = pendingDeletion, !isDeleting else { return }
        let node = pending.node
        let action = pending.action
        pendingDeletion = nil
        isDeleting = true
        statusMessage = nil

        let fileItem = FileItem(
            url: node.url,
            name: node.name,
            size: node.totalSize,
            allocatedSize: node.totalSize,
            isDirectory: node.isDirectory,
            isSymlink: false,
            isPackage: node.isPackage
        )

        Task {
            let removed: Bool
            let errorMessage: String?

            switch action {
            case .trash:
                let result = await CleanActions.executeUserClean(
                    items: [fileItem],
                    selectedItems: [node.url],
                    engine: engine
                )
                removed = result.removedURLs.contains(node.url)
                errorMessage = result.errors.first?.error
            case .permanent:
                let result = await engine.clean(items: [fileItem], mode: .permanent)
                removed = result.removedCount > 0 && result.errors.isEmpty
                errorMessage = result.errors.first?.error
            }

            isDeleting = false

            if removed {
                removeDeletedNodeFromAllCaches(node)
                if hoveredNodeURL == node.url { hoveredNodeURL = nil }
                if selectedNodeURL == node.url { selectedNodeURL = nil }

                let deletedPath = Self.normalizedPath(node.url)
                let currentPath = Self.normalizedPath(nav.current)
                if currentPath == deletedPath || currentPath.hasPrefix(deletedPath + "/") {
                    let parent = node.url.deletingLastPathComponent()
                    if nodeIndex[Self.normalizedPath(parent)] != nil {
                        nav.navigate(to: parent)
                    } else {
                        nav.home()
                    }
                }

                switch action {
                case .trash:
                    statusMessage = "Moved \(node.name) (\(node.formattedTotalSize)) to Trash"
                case .permanent:
                    statusMessage = "Deleted \(node.name) (\(node.formattedTotalSize)) permanently"
                }
                syncCurrentNode()
                persistCache()
            } else if let errorMessage {
                statusMessage = errorMessage
            } else {
                statusMessage = action == .trash
                    ? "Couldn't move \(node.name) to Trash"
                    : "Couldn't delete \(node.name)"
            }
        }
    }

    func relativePath(for node: FileNode) -> String {
        let rootPath = Self.normalizedPath(nav.root)
        let fullPath = Self.normalizedPath(node.url)
        if fullPath.hasPrefix(rootPath + "/") {
            return String(fullPath.dropFirst(rootPath.count + 1))
        }
        return fullPath
    }

    func fraction(of node: FileNode) -> Double {
        guard let current = currentNode, current.totalSize > 0 else { return 0 }
        return Double(node.totalSize) / Double(current.totalSize)
    }

    private func activateTree(
        _ tree: FileNode,
        index: [String: FileNode],
        scannedAt: Date,
        root: URL
    ) {
        scanTask?.cancel()
        isScanning = false
        nav.reset(to: root)
        nodeIndex = index
        scannedRoot = tree
        currentNode = tree
        lastScannedAt = scannedAt
        hoveredNodeURL = nil
        selectedNodeURL = nil
        searchQuery = ""
        rebuildDisplayedCache()
    }

    private func syncCurrentNode() {
        searchQuery = ""
        hoveredNodeURL = nil
        selectedNodeURL = nil
        currentNode = nodeIndex[Self.normalizedPath(nav.current)] ?? scannedRoot
        rebuildDisplayedCache()
    }

    private func removeDeletedNodeFromAllCaches(_ node: FileNode) {
        let deletedPath = Self.normalizedPath(node.url)
        scannedRoot?.removeChild(withURL: node.url)
        removeSubtreeFromIndex(node, in: &nodeIndex)

        for (rootPath, var cached) in cachedRoots {
            if rootPath == deletedPath || rootPath.hasPrefix(deletedPath + "/") {
                cachedRoots.removeValue(forKey: rootPath)
                continue
            }
            if let existing = cached.index[deletedPath] {
                cached.tree.removeChild(withURL: existing.url)
                removeSubtreeFromIndex(existing, in: &cached.index)
                cachedRoots[rootPath] = cached
            }
        }
    }

    private func removeSubtreeFromIndex(_ node: FileNode, in index: inout [String: FileNode]) {
        index.removeValue(forKey: Self.normalizedPath(node.url))
        for child in node.children {
            removeSubtreeFromIndex(child, in: &index)
        }
    }

    private func loadPersistedCache() {
        cacheLoadTask = Task.detached(priority: .utility) {
            let entries = SpaceLensCacheStore.load()
            guard !entries.isEmpty else { return }
            var loaded: [(String, FileNode, [String: FileNode], Date)] = []
            for entry in entries {
                var index: [String: FileNode] = [:]
                Self.indexNodes(entry.tree, into: &index)
                loaded.append((entry.rootPath, entry.tree, index, entry.scannedAt))
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                for (rootPath, tree, index, scannedAt) in loaded {
                    if self.cachedRoots[rootPath] == nil {
                        self.cachedRoots[rootPath] = CachedTree(
                            rootPath: rootPath,
                            tree: tree,
                            index: index,
                            scannedAt: scannedAt
                        )
                    }
                }
                if self.currentNode == nil && !self.isScanning {
                    let homePath = Self.normalizedPath(MCConstants.home)
                    if let homeCache = self.cachedRoots[homePath] {
                        self.activateTree(
                            homeCache.tree,
                            index: homeCache.index,
                            scannedAt: homeCache.scannedAt,
                            root: MCConstants.home
                        )
                    } else if let latest = self.cachedRoots.values.max(by: { $0.scannedAt < $1.scannedAt }) {
                        self.activateTree(
                            latest.tree,
                            index: latest.index,
                            scannedAt: latest.scannedAt,
                            root: latest.tree.url
                        )
                    }
                }
            }
        }
    }

    private func persistCache() {
        let entries = cachedRoots.values.map {
            SpaceLensCacheEntry(rootPath: $0.rootPath, scannedAt: $0.scannedAt, tree: $0.tree)
        }
        cacheSaveTask?.cancel()
        cacheSaveTask = Task.detached(priority: .utility) {
            SpaceLensCacheStore.save(entries)
        }
    }

    private nonisolated static func normalizedPath(_ url: URL) -> String {
        var path = url.standardizedFileURL.path(percentEncoded: false)
        while path.count > 1 && path.hasSuffix("/") { path.removeLast() }
        return path
    }

    private nonisolated static func indexNodes(_ node: FileNode, into index: inout [String: FileNode]) {
        index[normalizedPath(node.url)] = node
        for child in node.children {
            indexNodes(child, into: &index)
        }
    }
}
