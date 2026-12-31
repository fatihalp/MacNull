import Foundation
import MacCleanKit

struct SpaceLensCacheEntry: Sendable {
    let rootPath: String
    let scannedAt: Date
    let tree: FileNode
}

enum SpaceLensCacheStore {
    private struct PersistedStore: Codable {
        let version: Int
        let entries: [PersistedEntry]
    }

    private struct PersistedEntry: Codable {
        let rootPath: String
        let scannedAt: Date
        let root: PersistedNode
    }

    private struct PersistedNode: Codable {
        let name: String
        let size: UInt64
        let isDirectory: Bool
        let isPackage: Bool
        let fileExtension: String
        let itemCount: Int
        let children: [PersistedNode]
    }

    private static let currentVersion = 1
    private static let maxCachedRoots = 6

    private static var cacheDirectoryURL: URL {
        MCConstants.userCaches
            .appending(path: MCConstants.bundleIdentifier, directoryHint: .isDirectory)
    }

    private static var cacheFileURL: URL {
        cacheDirectoryURL.appending(path: "spacelens-cache.lzfse")
    }

    private static var legacyCacheFileURL: URL {
        cacheDirectoryURL.appending(path: "spacelens-cache.plist")
    }

    static func load() -> [SpaceLensCacheEntry] {
        let rawData: Data
        if let compressed = try? Data(contentsOf: cacheFileURL),
           let decompressed = try? (compressed as NSData).decompressed(using: .lzfse) as Data {
            rawData = decompressed
        } else if let legacy = try? Data(contentsOf: legacyCacheFileURL) {
            rawData = legacy
        } else {
            return []
        }

        let decoder = PropertyListDecoder()
        guard let store = try? decoder.decode(PersistedStore.self, from: rawData),
              store.version == currentVersion else {
            return []
        }
        return store.entries.map { entry in
            let rootURL = URL(filePath: entry.rootPath, directoryHint: .isDirectory)
            let tree = rebuildNode(from: entry.root, url: rootURL)
            return SpaceLensCacheEntry(
                rootPath: entry.rootPath,
                scannedAt: entry.scannedAt,
                tree: tree
            )
        }
    }

    static func save(_ entries: [SpaceLensCacheEntry]) {
        let trimmed = entries
            .sorted { $0.scannedAt > $1.scannedAt }
            .prefix(maxCachedRoots)
            .map { entry in
                PersistedEntry(
                    rootPath: entry.rootPath,
                    scannedAt: entry.scannedAt,
                    root: encodeNode(entry.tree)
                )
            }
        let store = PersistedStore(version: currentVersion, entries: trimmed)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let encoded = try? encoder.encode(store),
              let compressed = try? (encoded as NSData).compressed(using: .lzfse) as Data else {
            return
        }
        try? FileManager.default.createDirectory(at: cacheDirectoryURL, withIntermediateDirectories: true)
        try? compressed.write(to: cacheFileURL, options: .atomic)
        try? FileManager.default.removeItem(at: legacyCacheFileURL)
    }

    private static func encodeNode(_ node: FileNode) -> PersistedNode {
        PersistedNode(
            name: node.name,
            size: node.children.isEmpty ? node.totalSize : node.size,
            isDirectory: node.isDirectory,
            isPackage: node.isPackage,
            fileExtension: node.fileExtension,
            itemCount: node.itemCount,
            children: node.children.map(encodeNode)
        )
    }

    private static func rebuildNode(from persisted: PersistedNode, url: URL) -> FileNode {
        let children = persisted.children.map { child in
            let childURL = url.appending(
                path: child.name,
                directoryHint: child.isDirectory ? .isDirectory : .notDirectory
            )
            return rebuildNode(from: child, url: childURL)
        }
        let node = FileNode(
            url: url,
            name: persisted.name,
            size: persisted.size,
            isDirectory: persisted.isDirectory,
            isPackage: persisted.isPackage,
            fileExtension: persisted.fileExtension,
            itemCount: persisted.itemCount,
            children: children
        )
        node.computeTotalSize()
        return node
    }
}
