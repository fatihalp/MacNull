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
    var pendingTrashNode: FileNode?

    private(set) var displayedChildren: [FileNode] = []
    private(set) var treemapNodes: [TreemapNode] = []
    private(set) var treemapRankByURL: [URL: Int] = [:]
    private(set) var layoutRevision: UInt64 = 0

    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var nodeIndex: [URL: FileNode] = [:]
    @ObservationIgnored private var cachedTreemapSize: CGSize = .zero
    @ObservationIgnored private var cachedTreemapRevision: UInt64 = 0
    @ObservationIgnored private var cachedTreemapRects: [TreemapRect] = []
    private let scanner = FileTreeScanner()
    private let engine: CleaningEngine

    init(engine: CleaningEngine = CleaningEngine()) {
        self.engine = engine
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
              root.url != current.url, root.totalSize > 0 else {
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
        if let hovered = hoveredNodeURL, let node = nodeIndex[hovered] {
            return node
        }
        if let selected = selectedNodeURL, let node = nodeIndex[selected] {
            return node
        }
        return nil
    }

    func node(for url: URL) -> FileNode? {
        nodeIndex[url]
    }

    func startScan() {
        scan(root: nav.root)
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

            var index: [URL: FileNode] = [:]
            Self.indexNodes(tree, into: &index)
            self.nodeIndex = index
            self.scannedRoot = tree
            self.currentNode = tree
            self.rebuildDisplayedCache()
            self.isScanning = false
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
        scan(root: url)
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
        guard let node = nodeIndex[url] else { return }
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

    func openItem(_ node: FileNode) {
        WorkspaceActions.open(node.url)
    }

    func quickLook(_ node: FileNode) {
        QuickLookPresenter.shared.preview(path: node.url.path(percentEncoded: false))
    }

    func copyPath(_ node: FileNode) {
        WorkspaceActions.copyToClipboard(node.url.path(percentEncoded: false))
        statusMessage = "Copied path to clipboard"
    }

    func requestMoveToTrash(_ node: FileNode) {
        pendingTrashNode = node
    }

    func confirmMoveToTrash() {
        guard let node = pendingTrashNode, !isDeleting else { return }
        pendingTrashNode = nil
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
            let result = await CleanActions.executeUserClean(
                items: [fileItem],
                selectedItems: [node.url],
                engine: engine
            )
            isDeleting = false

            if result.removedURLs.contains(node.url) {
                scannedRoot?.removeChild(withURL: node.url)
                removeSubtreeFromIndex(node)
                if hoveredNodeURL == node.url { hoveredNodeURL = nil }
                if selectedNodeURL == node.url { selectedNodeURL = nil }
                statusMessage = "Moved \(node.name) (\(node.formattedTotalSize)) to Trash"
                syncCurrentNode()
            } else if let error = result.errors.first {
                statusMessage = error.error
            } else {
                statusMessage = "Couldn't move \(node.name) to Trash"
            }
        }
    }

    func relativePath(for node: FileNode) -> String {
        let rootPath = nav.root.path(percentEncoded: false)
        let fullPath = node.url.path(percentEncoded: false)
        if fullPath.hasPrefix(rootPath + "/") {
            return String(fullPath.dropFirst(rootPath.count + 1))
        }
        return fullPath
    }

    func fraction(of node: FileNode) -> Double {
        guard let current = currentNode, current.totalSize > 0 else { return 0 }
        return Double(node.totalSize) / Double(current.totalSize)
    }

    private func syncCurrentNode() {
        searchQuery = ""
        hoveredNodeURL = nil
        selectedNodeURL = nil
        currentNode = nodeIndex[nav.current] ?? scannedRoot
        rebuildDisplayedCache()
    }

    private func removeSubtreeFromIndex(_ node: FileNode) {
        nodeIndex.removeValue(forKey: node.url)
        for child in node.children {
            removeSubtreeFromIndex(child)
        }
    }

    private static func indexNodes(_ node: FileNode, into index: inout [URL: FileNode]) {
        index[node.url] = node
        for child in node.children {
            indexNodes(child, into: &index)
        }
    }
}
