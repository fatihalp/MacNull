import Foundation
import Darwin
import MacCleanKit

private final class TreeScanProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var items = 0
    private var bytes: UInt64 = 0
    private var lastReportUptime: UInt64 = 0
    private let onProgress: (@Sendable (Int, UInt64) -> Void)?

    init(onProgress: (@Sendable (Int, UInt64) -> Void)?) {
        self.onProgress = onProgress
    }

    func add(items: Int, bytes: UInt64) {
        guard let onProgress else { return }
        lock.lock()
        self.items += items
        self.bytes += bytes
        let now = DispatchTime.now().uptimeNanoseconds
        if now - lastReportUptime > 60_000_000 {
            lastReportUptime = now
            let currentItems = self.items
            let currentBytes = self.bytes
            lock.unlock()
            onProgress(currentItems, currentBytes)
        } else {
            lock.unlock()
        }
    }

    func flush() {
        guard let onProgress else { return }
        lock.lock()
        let currentItems = self.items
        let currentBytes = self.bytes
        lock.unlock()
        onProgress(currentItems, currentBytes)
    }
}

public actor FileTreeScanner {
    private let resourceKeys: Set<URLResourceKey> = [
        .fileSizeKey, .fileAllocatedSizeKey,
        .totalFileSizeKey, .totalFileAllocatedSizeKey,
        .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey,
        .contentModificationDateKey, .creationDateKey,
        .contentTypeKey, .nameKey, .isHiddenKey,
    ]

    public init() {}

    public nonisolated func scan(root: URL, skipHidden: Bool = false) -> AsyncStream<FileItem> {
        let keys = resourceKeys

        return AsyncStream { continuation in
            let options: FileManager.DirectoryEnumerationOptions = skipHidden
                ? [.skipsHiddenFiles, .skipsPackageDescendants]
                : [.skipsPackageDescendants]

            guard let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: Array(keys),
                options: options
            ) else {
                continuation.finish()
                return
            }

            while let obj = enumerator.nextObject() {
                if Task.isCancelled { break }
                guard let fileURL = obj as? URL else { continue }
                guard let item = Self.makeFileItem(from: fileURL, keys: keys) else { continue }
                continuation.yield(item)
            }

            continuation.finish()
        }
    }

    public func scanTree(
        root: URL,
        onProgress: (@Sendable (_ itemsScanned: Int, _ bytesScanned: UInt64) -> Void)? = nil
    ) async -> FileNode {
        let fm = FileManager.default
        let entryKeys: [URLResourceKey] = [
            .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey,
            .nameKey, .fileAllocatedSizeKey, .fileSizeKey, .linkCountKey,
        ]
        let topEntries = (try? fm.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: entryKeys,
            options: []
        )) ?? []

        let progress = TreeScanProgress(onProgress: onProgress)
        let maxConcurrency = max(2, min(8, ProcessInfo.processInfo.activeProcessorCount))

        let children: [FileNode] = await withTaskGroup(of: FileNode?.self) { group in
            var results: [FileNode] = []
            results.reserveCapacity(topEntries.count)
            var nextIndex = 0

            func enqueueNext() {
                guard nextIndex < topEntries.count, !Task.isCancelled else { return }
                let entryURL = topEntries[nextIndex]
                nextIndex += 1
                group.addTask {
                    Self.buildNode(at: entryURL, depth: 1, progress: progress)
                }
            }

            for _ in 0..<min(maxConcurrency, topEntries.count) {
                enqueueNext()
            }

            for await node in group {
                if let node {
                    results.append(node)
                }
                enqueueNext()
            }

            return results
        }

        progress.flush()

        let sortedChildren = children.sorted { $0.totalSize > $1.totalSize }
        let rootNode = FileNode(
            url: root,
            name: root.lastPathComponent.isEmpty ? root.path(percentEncoded: false) : root.lastPathComponent,
            size: 0,
            isDirectory: true,
            isPackage: false,
            children: sortedChildren
        )
        rootNode.computeTotalSize()
        return rootNode
    }

    private static let fastKeys: [URLResourceKey] = [
        .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey,
        .nameKey, .fileAllocatedSizeKey, .fileSizeKey, .linkCountKey,
    ]

    private static let maxTreeDepth = 16

    private static func buildNode(
        at url: URL,
        depth: Int,
        progress: TreeScanProgress
    ) -> FileNode? {
        if Task.isCancelled { return nil }

        let values = try? url.resourceValues(forKeys: Set(fastKeys))
        let isSymlink = values?.isSymbolicLink ?? false
        let isDir = (values?.isDirectory ?? false) && !isSymlink
        let isPackage = values?.isPackage ?? false
        let name = values?.name ?? url.lastPathComponent
        let ext = (name as NSString).pathExtension.lowercased()

        if !isDir {
            let fileSize = UInt64(values?.fileAllocatedSize ?? values?.fileSize ?? 0)
            progress.add(items: 1, bytes: fileSize)
            return FileNode(
                url: url,
                name: name,
                size: fileSize,
                isDirectory: false,
                isPackage: isPackage,
                fileExtension: ext,
                itemCount: 1
            )
        }

        if isPackage || depth >= maxTreeDepth {
            let (totalBytes, count) = measureFlatSubtree(at: url, progress: progress)
            return FileNode(
                url: url,
                name: name,
                size: totalBytes,
                isDirectory: !isPackage,
                isPackage: isPackage,
                fileExtension: ext,
                itemCount: max(count, 1)
            )
        }

        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: fastKeys,
            options: []
        ) else {
            return FileNode(
                url: url,
                name: name,
                size: 0,
                isDirectory: true,
                isPackage: false,
                fileExtension: ext,
                itemCount: 0
            )
        }

        var childNodes: [FileNode] = []
        childNodes.reserveCapacity(entries.count)
        var hardLinks = HardLinkTracker()

        for entry in entries {
            if Task.isCancelled { break }
            let entryValues = try? entry.resourceValues(forKeys: Set(fastKeys))
            let entryIsSymlink = entryValues?.isSymbolicLink ?? false
            let entryIsDir = (entryValues?.isDirectory ?? false) && !entryIsSymlink

            if !entryIsDir {
                if !hardLinks.shouldCount(entry, linkCount: entryValues?.linkCount) {
                    continue
                }
                let entrySize = UInt64(entryValues?.fileAllocatedSize ?? entryValues?.fileSize ?? 0)
                let entryName = entryValues?.name ?? entry.lastPathComponent
                let entryExt = (entryName as NSString).pathExtension.lowercased()
                progress.add(items: 1, bytes: entrySize)
                childNodes.append(FileNode(
                    url: entry,
                    name: entryName,
                    size: entrySize,
                    isDirectory: false,
                    isPackage: entryValues?.isPackage ?? false,
                    fileExtension: entryExt,
                    itemCount: 1
                ))
            } else if let childNode = buildNode(at: entry, depth: depth + 1, progress: progress) {
                childNodes.append(childNode)
            }
        }

        childNodes.sort { $0.totalSize > $1.totalSize }
        let node = FileNode(
            url: url,
            name: name,
            size: 0,
            isDirectory: true,
            isPackage: false,
            fileExtension: ext,
            children: childNodes
        )
        node.computeTotalSize()
        return node
    }

    private static func measureFlatSubtree(
        at url: URL,
        progress: TreeScanProgress
    ) -> (bytes: UInt64, count: Int) {
        let keys: [URLResourceKey] = [.fileAllocatedSizeKey, .fileSizeKey, .isRegularFileKey, .linkCountKey]
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: []
        ) else {
            return (0, 0)
        }

        var totalBytes: UInt64 = 0
        var batchBytes: UInt64 = 0
        var totalCount = 0
        var batchCount = 0
        var hardLinks = HardLinkTracker()

        for case let fileURL as URL in enumerator {
            if Task.isCancelled { break }
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true,
                  hardLinks.shouldCount(fileURL, linkCount: values.linkCount) else {
                continue
            }
            let sz = UInt64(values.fileAllocatedSize ?? values.fileSize ?? 0)
            totalBytes += sz
            batchBytes += sz
            totalCount += 1
            batchCount += 1
            if batchCount >= 512 {
                progress.add(items: batchCount, bytes: batchBytes)
                batchCount = 0
                batchBytes = 0
            }
        }

        if batchCount > 0 {
            progress.add(items: batchCount, bytes: batchBytes)
        }

        return (totalBytes, totalCount)
    }

    private static func makeFileItem(from url: URL, keys: Set<URLResourceKey>) -> FileItem? {
        guard let values = try? url.resourceValues(forKeys: keys) else { return nil }

        return FileItem(
            url: url,
            name: values.name ?? url.lastPathComponent,
            size: UInt64(values.totalFileSize ?? values.fileSize ?? 0),
            allocatedSize: UInt64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0),
            isDirectory: values.isDirectory ?? false,
            isSymlink: values.isSymbolicLink ?? false,
            isPackage: values.isPackage ?? false,
            contentType: values.contentType,
            creationDate: values.creationDate,
            modificationDate: values.contentModificationDate
        )
    }
}

public final class FileNode: Identifiable, @unchecked Sendable {
    public let id: URL
    public let url: URL
    public let name: String
    public private(set) var size: UInt64
    public let isDirectory: Bool
    public let isPackage: Bool
    public let fileExtension: String
    public private(set) var children: [FileNode]
    public private(set) var totalSize: UInt64
    public private(set) var itemCount: Int

    public init(
        url: URL,
        name: String,
        size: UInt64 = 0,
        isDirectory: Bool = true,
        isPackage: Bool = false,
        fileExtension: String = "",
        itemCount: Int = 0,
        children: [FileNode] = []
    ) {
        self.id = url
        self.url = url
        self.name = name
        self.size = size
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.fileExtension = fileExtension
        self.children = children
        self.totalSize = size
        self.itemCount = itemCount
    }

    @discardableResult
    public func computeTotalSize() -> UInt64 {
        if children.isEmpty {
            totalSize = size
        } else {
            var sumSize = size
            var sumItems = 0
            for child in children {
                sumSize += child.totalSize
                sumItems += max(child.itemCount, 1)
            }
            totalSize = sumSize
            itemCount = sumItems
        }
        return totalSize
    }

    @discardableResult
    public func removeChild(withURL targetURL: URL) -> (removedBytes: UInt64, removedItems: Int)? {
        if let index = children.firstIndex(where: { $0.url == targetURL }) {
            let removed = children.remove(at: index)
            let bytes = removed.totalSize
            let items = max(removed.itemCount, 1)
            totalSize = totalSize >= bytes ? totalSize - bytes : 0
            itemCount = max(0, itemCount - items)
            return (bytes, items)
        }
        for child in children where child.isDirectory {
            if let delta = child.removeChild(withURL: targetURL) {
                totalSize = totalSize >= delta.removedBytes ? totalSize - delta.removedBytes : 0
                itemCount = max(0, itemCount - delta.removedItems)
                children.sort { $0.totalSize > $1.totalSize }
                return delta
            }
        }
        return nil
    }

    public var formattedTotalSize: String {
        FileSizeFormatter.format(totalSize)
    }

    public var fileTypeCategory: FileTypeCategory {
        FileTypeCategory.category(forFileExtension: fileExtension, isDirectory: isDirectory)
    }
}
