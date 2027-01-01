import Foundation
import Darwin
import UniformTypeIdentifiers
import MacCleanKit

final class ProgressAccumulator: @unchecked Sendable {
    private static let reportInterval: UInt64 = 50_000_000

    private let lock = NSLock()
    private var count = 0
    private var bytes: UInt64 = 0
    private var lastReportUptime: UInt64 = 0
    private let onProgress: (@Sendable (Int, UInt64) -> Void)?

    init(onProgress: (@Sendable (Int, UInt64) -> Void)?) {
        self.onProgress = onProgress
    }

    func add(bytes addedBytes: UInt64) {
        guard let onProgress else { return }
        lock.lock()
        count += 1
        bytes += addedBytes
        let now = DispatchTime.now().uptimeNanoseconds
        guard now - lastReportUptime > Self.reportInterval else {
            lock.unlock()
            return
        }
        lastReportUptime = now
        let snapshot = (count, bytes)
        lock.unlock()
        onProgress(snapshot.0, snapshot.1)
    }

    func flush() {
        guard let onProgress else { return }
        lock.lock()
        let snapshot = (count, bytes)
        lock.unlock()
        onProgress(snapshot.0, snapshot.1)
    }
}

public struct TargetedScanner: Sendable {
    private static let resourceKeys: [URLResourceKey] = [
        .fileSizeKey, .fileAllocatedSizeKey,
        .totalFileSizeKey, .totalFileAllocatedSizeKey,
        .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey,
        .contentModificationDateKey, .creationDateKey,
        .contentTypeKey, .nameKey,
    ]
    private static let resourceKeySet = Set(resourceKeys)

    public init() {}

    public func scan(
        targets: [ScanTarget],
        onProgress: (@Sendable (_ itemsFound: Int, _ bytesFound: UInt64) -> Void)? = nil
    ) async -> [FileItem] {
        await scanReportingPermissions(targets: targets, onProgress: onProgress).items
    }

    public func scanReportingPermissions(
        targets: [ScanTarget],
        onProgress: (@Sendable (_ itemsFound: Int, _ bytesFound: UInt64) -> Void)? = nil
    ) async -> ScanOutcome {
        let accumulator = ProgressAccumulator(onProgress: onProgress)
        return await withTaskGroup(of: (items: [FileItem], deniedPath: URL?).self) { group in
            for target in targets {
                group.addTask { await Self.scanTarget(target, accumulator: accumulator) }
            }

            var allItems: [FileItem] = []
            var seenURLs = Set<URL>()
            var deniedPaths: [URL] = []
            for await result in group {
                allItems.append(contentsOf: result.items.filter { seenURLs.insert($0.url).inserted })
                if let denied = result.deniedPath {
                    deniedPaths.append(denied)
                }
            }
            accumulator.flush()
            return ScanOutcome(items: allItems, permissionDeniedPaths: deniedPaths)
        }
    }

    private static func isPermissionDenied(_ url: URL) -> Bool {
        guard access(url.path(percentEncoded: false), R_OK) != 0 else { return false }
        return errno == EPERM || errno == EACCES
    }

    private static func activeAntigravityConversation(for target: ScanTarget) -> String? {
        guard let conversation = ProcessInfo.processInfo.environment["ANTIGRAVITY_CONVERSATION_ID"],
              !conversation.isEmpty,
              target.path.path(percentEncoded: false).contains(".gemini")
        else { return nil }
        return conversation
    }

    private static func scanTarget(
        _ target: ScanTarget,
        accumulator: ProgressAccumulator
    ) async -> (items: [FileItem], deniedPath: URL?) {
        guard FileManager.default.fileExists(atPath: target.path.path(percentEncoded: false)) else {
            return ([], nil)
        }
        if isPermissionDenied(target.path) {
            return ([], target.path)
        }
        let items = target.recursive
            ? scanRecursively(target, accumulator: accumulator)
            : await scanTopLevel(target, accumulator: accumulator)
        return (items, nil)
    }

    private struct DirectoryEntrySnapshot: Sendable {
        let url: URL
        let name: String
        let isSymlink: Bool
        let isPackage: Bool
        let contentType: UTType?
        let creationDate: Date?
        let modificationDate: Date?
    }

    private static func scanTopLevel(
        _ target: ScanTarget,
        accumulator: ProgressAccumulator
    ) async -> [FileItem] {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: target.path,
            includingPropertiesForKeys: resourceKeys
        ) else { return [] }

        let activeConversation = activeAntigravityConversation(for: target)
        var fileItems: [FileItem] = []
        var directoryEntries: [DirectoryEntrySnapshot] = []

        for url in contents {
            if Task.isCancelled { break }
            if let activeConversation, url.path(percentEncoded: false).contains(activeConversation) {
                continue
            }
            guard !target.isExcludedPath(url),
                  let values = try? url.resourceValues(forKeys: resourceKeySet),
                  values.isSymbolicLink != true,
                  matches(url, values: values, target: target)
            else { continue }

            if values.isDirectory == true {
                directoryEntries.append(DirectoryEntrySnapshot(
                    url: url,
                    name: values.name ?? url.lastPathComponent,
                    isSymlink: values.isSymbolicLink ?? false,
                    isPackage: values.isPackage ?? false,
                    contentType: values.contentType,
                    creationDate: values.creationDate,
                    modificationDate: values.contentModificationDate
                ))
            } else {
                let item = makeFileItem(url, values: values)
                fileItems.append(item)
                accumulator.add(bytes: item.size)
            }
        }

        guard !directoryEntries.isEmpty else { return fileItems }

        let maxConcurrency = min(6, max(2, ProcessInfo.processInfo.activeProcessorCount))
        let minSize = target.minSize
        let sizedDirectories: [FileItem] = await withTaskGroup(of: FileItem?.self) { group in
            var results: [FileItem] = []
            results.reserveCapacity(directoryEntries.count)
            var nextIndex = 0

            func enqueueNext() {
                guard nextIndex < directoryEntries.count, !Task.isCancelled else { return }
                let entry = directoryEntries[nextIndex]
                nextIndex += 1
                group.addTask {
                    let directorySize = DirectorySizing.allocatedSize(of: entry.url)
                    if let minSize, directorySize < minSize { return nil }
                    let item = FileItem(
                        url: entry.url,
                        name: entry.name,
                        size: directorySize,
                        allocatedSize: directorySize,
                        isDirectory: true,
                        isSymlink: entry.isSymlink,
                        isPackage: entry.isPackage,
                        contentType: entry.contentType,
                        creationDate: entry.creationDate,
                        modificationDate: entry.modificationDate
                    )
                    accumulator.add(bytes: item.size)
                    return item
                }
            }

            for _ in 0..<min(maxConcurrency, directoryEntries.count) {
                enqueueNext()
            }

            for await item in group {
                if let item { results.append(item) }
                enqueueNext()
            }
            return results
        }

        return fileItems + sizedDirectories
    }

    private static func scanRecursively(_ target: ScanTarget, accumulator: ProgressAccumulator) -> [FileItem] {
        guard let enumerator = FileManager.default.enumerator(
            at: target.path,
            includingPropertiesForKeys: resourceKeys,
            options: [.skipsPackageDescendants]
        ) else { return [] }

        let activeConversation = activeAntigravityConversation(for: target)
        var results: [FileItem] = []
        while let url = enumerator.nextObject() as? URL {
            if Task.isCancelled { break }
            guard let values = try? url.resourceValues(forKeys: resourceKeySet) else { continue }
            if values.isSymbolicLink == true {
                if values.isDirectory == true { enumerator.skipDescendants() }
                continue
            }
            let isDirectory = values.isDirectory == true
            let isPlainDirectory = isDirectory && values.isPackage != true

            let shouldPrune = (target.maxDepth.map { enumerator.level > $0 } ?? false)
                || (target.skipHiddenDirectories && ScanTarget.isHiddenEntry(url))
                || target.isExcludedPath(url)
                || activeConversation.map { url.path(percentEncoded: false).contains($0) } == true
                || matchesExcludePattern(url, target: target)
            if shouldPrune {
                if isDirectory { enumerator.skipDescendants() }
                continue
            }

            guard !isPlainDirectory, matches(url, values: values, target: target) else { continue }
            let item = makeFileItem(url, values: values)
            if let minSize = target.minSize, item.size < minSize { continue }
            results.append(item)
            accumulator.add(bytes: item.size)
        }
        return results
    }

    private static func matchesExcludePattern(_ url: URL, target: ScanTarget) -> Bool {
        let name = url.lastPathComponent
        return target.excludePatterns.contains { name.localizedCaseInsensitiveContains($0) }
    }

    private static func matches(_ url: URL, values: URLResourceValues, target: ScanTarget) -> Bool {
        if matchesExcludePattern(url, target: target) {
            return false
        }
        if let extensions = target.fileExtensions, !extensions.isEmpty,
           !extensions.contains(url.pathExtension.lowercased()) {
            return false
        }
        if values.isDirectory != true,
           let minSize = target.minSize,
           UInt64(values.totalFileSize ?? values.fileSize ?? 0) < minSize {
            return false
        }
        if let modified = values.contentModificationDate {
            let age = Date().timeIntervalSince(modified)
            if let minAge = target.minAge, age < minAge { return false }
            if let maxAge = target.maxAge, age > maxAge { return false }
        }
        return true
    }

    private static func makeFileItem(_ url: URL, values: URLResourceValues) -> FileItem {
        let isDirectory = values.isDirectory ?? false
        var size = UInt64(values.totalFileSize ?? values.fileSize ?? 0)
        var allocated = UInt64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        if isDirectory {
            let directorySize = DirectorySizing.allocatedSize(of: url)
            if directorySize > 0 {
                size = directorySize
                allocated = directorySize
            }
        }
        return FileItem(
            url: url,
            name: values.name ?? url.lastPathComponent,
            size: size,
            allocatedSize: allocated,
            isDirectory: isDirectory,
            isSymlink: values.isSymbolicLink ?? false,
            isPackage: values.isPackage ?? false,
            contentType: values.contentType,
            creationDate: values.creationDate,
            modificationDate: values.contentModificationDate
        )
    }
}
