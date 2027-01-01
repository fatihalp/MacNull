import Foundation
import MacCleanKit

struct SpaceLensCachedTree: Sendable {
    let rootPath: String
    let tree: FileNode
    var index: [String: FileNode]
    let scannedAt: Date
}

struct SpaceLensDisplayProjection: Sendable {
    let children: [FileNode]
    let treemapNodes: [TreemapNode]
    let treemapRankByURL: [URL: Int]

    static let empty = SpaceLensDisplayProjection(
        children: [],
        treemapNodes: [],
        treemapRankByURL: [:]
    )
}

struct SpaceLensStore {
    private(set) var cachedRoots: [String: SpaceLensCachedTree] = [:]

    mutating func store(tree: FileNode, root: URL, scannedAt: Date) -> SpaceLensCachedTree {
        let rootPath = Self.normalizedPath(root)
        let index = Self.buildIndex(for: tree)
        let cached = SpaceLensCachedTree(
            rootPath: rootPath,
            tree: tree,
            index: index,
            scannedAt: scannedAt
        )
        cachedRoots[rootPath] = cached
        return cached
    }

    mutating func mergeLoaded(_ loaded: [SpaceLensCachedTree]) {
        for cached in loaded where cachedRoots[cached.rootPath] == nil {
            cachedRoots[cached.rootPath] = cached
        }
    }

    func lookup(root: URL) -> SpaceLensCachedTree? {
        let targetPath = Self.normalizedPath(root)
        if let exact = cachedRoots[targetPath] {
            return exact
        }
        let sortedCaches = cachedRoots.values.sorted { $0.scannedAt > $1.scannedAt }
        for cached in sortedCaches {
            if let subtree = cached.index[targetPath], subtree.isDirectory {
                return SpaceLensCachedTree(
                    rootPath: targetPath,
                    tree: subtree,
                    index: Self.buildIndex(for: subtree),
                    scannedAt: cached.scannedAt
                )
            }
        }
        return nil
    }

    func defaultInitialTree(home: URL = MCConstants.home) -> SpaceLensCachedTree? {
        let homePath = Self.normalizedPath(home)
        if let homeCache = cachedRoots[homePath] {
            return homeCache
        }
        return cachedRoots.values.max { $0.scannedAt < $1.scannedAt }
    }

    mutating func removeDeletedNode(
        _ node: FileNode,
        activeRoot: FileNode?,
        activeIndex: inout [String: FileNode]
    ) {
        let deletedPath = Self.normalizedPath(node.url)
        activeRoot?.removeChild(withURL: node.url)
        Self.removeSubtree(node, from: &activeIndex)

        for (rootPath, var cached) in cachedRoots {
            if rootPath == deletedPath || rootPath.hasPrefix(deletedPath + "/") {
                cachedRoots.removeValue(forKey: rootPath)
                continue
            }
            if let existing = cached.index[deletedPath] {
                cached.tree.removeChild(withURL: existing.url)
                Self.removeSubtree(existing, from: &cached.index)
                cachedRoots[rootPath] = cached
            }
        }
    }

    func cacheEntries() -> [SpaceLensCacheEntry] {
        cachedRoots.values.map {
            SpaceLensCacheEntry(rootPath: $0.rootPath, scannedAt: $0.scannedAt, tree: $0.tree)
        }
    }

    static func loadPersistedTrees() -> [SpaceLensCachedTree] {
        SpaceLensCacheStore.load().map { entry in
            SpaceLensCachedTree(
                rootPath: entry.rootPath,
                tree: entry.tree,
                index: buildIndex(for: entry.tree),
                scannedAt: entry.scannedAt
            )
        }
    }

    static func project(
        node: FileNode?,
        searchQuery: String,
        sortOrder: SpaceLensController.SortOrder
    ) -> SpaceLensDisplayProjection {
        guard let current = node else { return .empty }
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = trimmed.isEmpty
            ? current.children
            : current.children.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }

        let displayed: [FileNode]
        switch sortOrder {
        case .size:
            displayed = trimmed.isEmpty ? filtered : filtered.sorted { $0.totalSize > $1.totalSize }
        case .name:
            displayed = filtered.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .items:
            displayed = filtered.sorted { $0.itemCount > $1.itemCount }
        }

        let treemapNodes = displayed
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
        let rankByURL = Dictionary(uniqueKeysWithValues: treemapNodes.enumerated().map { ($0.element.url, $0.offset) })
        return SpaceLensDisplayProjection(
            children: displayed,
            treemapNodes: treemapNodes,
            treemapRankByURL: rankByURL
        )
    }

    static func normalizedPath(_ url: URL) -> String {
        var path = url.standardizedFileURL.path(percentEncoded: false)
        while path.count > 1 && path.hasSuffix("/") { path.removeLast() }
        return path
    }

    static func relativePath(of url: URL, under root: URL) -> String {
        let rootPath = normalizedPath(root)
        let fullPath = normalizedPath(url)
        if fullPath.hasPrefix(rootPath + "/") {
            return String(fullPath.dropFirst(rootPath.count + 1))
        }
        return fullPath
    }

    static func buildIndex(for root: FileNode) -> [String: FileNode] {
        var index: [String: FileNode] = [:]
        indexNodes(root, into: &index)
        return index
    }

    private static func indexNodes(_ node: FileNode, into index: inout [String: FileNode]) {
        index[normalizedPath(node.url)] = node
        for child in node.children {
            indexNodes(child, into: &index)
        }
    }

    private static func removeSubtree(_ node: FileNode, from index: inout [String: FileNode]) {
        index.removeValue(forKey: normalizedPath(node.url))
        for child in node.children {
            removeSubtree(child, from: &index)
        }
    }
}
