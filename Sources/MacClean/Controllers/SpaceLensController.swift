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
            if oldValue != sortOrder { rebuildDisplayedCache() }
        }
    }
    var searchQuery = "" {
        didSet {
            if oldValue != searchQuery { rebuildDisplayedCache() }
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
    @ObservationIgnored private var store = SpaceLensStore()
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

    var hasScannedData: Bool { currentNode != nil }

    var rootDisplayName: String {
        let root = nav.root
        if root == MCConstants.home { return root.lastPathComponent }
        return root.lastPathComponent.isEmpty ? root.path(percentEncoded: false) : root.lastPathComponent
    }

    var currentFormattedSize: String { currentNode?.formattedTotalSize ?? "" }

    var currentItemCount: Int { currentNode?.itemCount ?? 0 }

    var shareOfRoot: Double? {
        guard let root = scannedRoot, let current = currentNode,
              SpaceLensStore.normalizedPath(root.url) != SpaceLensStore.normalizedPath(current.url),
              root.totalSize > 0 else {
            return nil
        }
        return Double(current.totalSize) / Double(root.totalSize)
    }

    var inspectedNode: FileNode? {
        if let hovered = hoveredNodeURL, let node = nodeIndex[SpaceLensStore.normalizedPath(hovered)] {
            return node
        }
        if let selected = selectedNodeURL, let node = nodeIndex[SpaceLensStore.normalizedPath(selected)] {
            return node
        }
        return nil
    }

    func treemapRects(in size: CGSize) -> [TreemapRect] {
        guard size.width > 0, size.height > 0, !treemapNodes.isEmpty else { return [] }
        if cachedTreemapSize == size && cachedTreemapRevision == layoutRevision {
            return cachedTreemapRects
        }
        let rects = SquarifiedTreemap.layout(nodes: treemapNodes, in: CGRect(origin: .zero, size: size))
        cachedTreemapSize = size
        cachedTreemapRevision = layoutRevision
        cachedTreemapRects = rects
        return rects
    }

    func node(for url: URL) -> FileNode? {
        nodeIndex[SpaceLensStore.normalizedPath(url)]
    }

    func startScan() {
        hasScannedData ? rescan() : openRoot(nav.root)
    }

    func rescan() {
        scan(root: nav.root)
    }

    func openRoot(_ root: URL) {
        if let cached = store.lookup(root: root) {
            activateTree(cached, root: cached.tree.url)
            return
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

            let cached = store.store(tree: tree, root: root, scannedAt: Date())
            activateTree(cached, root: root)
            persistCache()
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
        guard let node = nodeIndex[SpaceLensStore.normalizedPath(url)] else { return }
        drillInto(node)
    }

    func goUp() {
        guard nav.canGoUp else { return }
        nav.up()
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

    func revealInFinder(_ node: FileNode) { WorkspaceActions.revealInFinder(node.url) }
    func revealURLInFinder(_ url: URL) { WorkspaceActions.revealInFinder(url) }
    func openItem(_ node: FileNode) { WorkspaceActions.open(node.url) }
    func quickLook(_ node: FileNode) { QuickLookPresenter.shared.preview(path: node.url.path(percentEncoded: false)) }
    func copyPath(_ node: FileNode) { copyURLPath(node.url) }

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
            let outcome = await executeDeletion(item: fileItem, action: action)
            isDeleting = false

            if outcome.removed {
                handleSuccessfulDeletion(node: node, action: action)
            } else if let errorMessage = outcome.errorMessage {
                statusMessage = errorMessage
            } else {
                statusMessage = action == .trash
                    ? "Couldn't move \(node.name) to Trash"
                    : "Couldn't delete \(node.name)"
            }
        }
    }

    func relativePath(for node: FileNode) -> String {
        SpaceLensStore.relativePath(of: node.url, under: nav.root)
    }

    func fraction(of node: FileNode) -> Double {
        guard let current = currentNode, current.totalSize > 0 else { return 0 }
        return Double(node.totalSize) / Double(current.totalSize)
    }

    private func executeDeletion(
        item: FileItem,
        action: DeleteAction
    ) async -> (removed: Bool, errorMessage: String?) {
        switch action {
        case .trash:
            let result = await CleanActions.executeUserClean(
                items: [item],
                selectedItems: [item.url],
                engine: engine
            )
            return (result.removedURLs.contains(item.url), result.errors.first?.error)
        case .permanent:
            let result = await engine.clean(items: [item], mode: .permanent)
            return (result.removedCount > 0 && result.errors.isEmpty, result.errors.first?.error)
        }
    }

    private func handleSuccessfulDeletion(node: FileNode, action: DeleteAction) {
        store.removeDeletedNode(node, activeRoot: scannedRoot, activeIndex: &nodeIndex)
        if hoveredNodeURL == node.url { hoveredNodeURL = nil }
        if selectedNodeURL == node.url { selectedNodeURL = nil }

        let deletedPath = SpaceLensStore.normalizedPath(node.url)
        let currentPath = SpaceLensStore.normalizedPath(nav.current)
        if currentPath == deletedPath || currentPath.hasPrefix(deletedPath + "/") {
            let parent = node.url.deletingLastPathComponent()
            if nodeIndex[SpaceLensStore.normalizedPath(parent)] != nil {
                nav.navigate(to: parent)
            } else {
                nav.home()
            }
        }

        statusMessage = action == .trash
            ? "Moved \(node.name) (\(node.formattedTotalSize)) to Trash"
            : "Deleted \(node.name) (\(node.formattedTotalSize)) permanently"
        syncCurrentNode()
        persistCache()
    }

    private func activateTree(_ cached: SpaceLensCachedTree, root: URL) {
        scanTask?.cancel()
        isScanning = false
        nav.reset(to: root)
        nodeIndex = cached.index
        scannedRoot = cached.tree
        currentNode = cached.tree
        lastScannedAt = cached.scannedAt
        hoveredNodeURL = nil
        selectedNodeURL = nil
        searchQuery = ""
        rebuildDisplayedCache()
    }

    private func syncCurrentNode() {
        searchQuery = ""
        hoveredNodeURL = nil
        selectedNodeURL = nil
        currentNode = nodeIndex[SpaceLensStore.normalizedPath(nav.current)] ?? scannedRoot
        rebuildDisplayedCache()
    }

    private func rebuildDisplayedCache() {
        let projection = SpaceLensStore.project(
            node: currentNode,
            searchQuery: searchQuery,
            sortOrder: sortOrder
        )
        displayedChildren = projection.children
        treemapNodes = projection.treemapNodes
        treemapRankByURL = projection.treemapRankByURL
        layoutRevision &+= 1
    }

    private func loadPersistedCache() {
        cacheLoadTask = Task.detached(priority: .utility) {
            let loaded = SpaceLensStore.loadPersistedTrees()
            guard !loaded.isEmpty else { return }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.store.mergeLoaded(loaded)
                if self.currentNode == nil && !self.isScanning,
                   let initial = self.store.defaultInitialTree() {
                    self.activateTree(initial, root: initial.tree.url)
                }
            }
        }
    }

    private func persistCache() {
        let entries = store.cacheEntries()
        cacheSaveTask?.cancel()
        cacheSaveTask = Task.detached(priority: .utility) {
            SpaceLensCacheStore.save(entries)
        }
    }
}
