import Foundation
import MacCleanKit
import OSLog

public actor CleaningEngine {
    public enum CleanMode: Sendable {
        case trash
        case permanent
    }

    public struct TrashedItem: Sendable, Equatable {
        public let originalURL: URL
        public let trashURL: URL
        public let bytes: UInt64
    }

    public struct CleanError: Sendable {
        public let path: String
        public let error: String
    }

    public struct CleanResult: Sendable {
        public var removedCount = 0
        public var freedBytes: UInt64 = 0
        public var removedURLs: Set<URL> = []
        public var errors: [CleanError] = []
        public var skippedCount = 0
        public var trashedItems: [TrashedItem] = []

        public static let empty = CleanResult()
    }

    public struct Progress: Sendable, Equatable {
        public let totalItems: Int
        public let processedItems: Int
        public let removedSoFar: Int
        public let freedBytesSoFar: UInt64

        public var fraction: Double {
            totalItems > 0 ? Double(processedItems) / Double(totalItems) : 0
        }

        func offset(processed: Int, removed: Int, freed: UInt64, total: Int) -> Progress {
            Progress(
                totalItems: total,
                processedItems: processed + processedItems,
                removedSoFar: removed + removedSoFar,
                freedBytesSoFar: freed + freedBytesSoFar
            )
        }
    }

    private enum RemovalOutcome {
        case removed(trashURL: URL?)
        case alreadyGone
        case failed(String)
    }

    private static let chunkSize = 50

    private let safetyGuard = SafetyGuard()
    private let logger = Logger(subsystem: MCConstants.bundleIdentifier, category: "CleaningEngine")

    public init() {}

    public func clean(
        items: [FileItem],
        mode: CleanMode,
        onProgress: (@Sendable (Progress) -> Void)? = nil
    ) async -> CleanResult {
        guard items.count <= MCConstants.maxTotalItemsPerCleanOperation else {
            let message = "Operation exceeds the limit of \(MCConstants.maxTotalItemsPerCleanOperation) items (attempted: \(items.count))."
            logger.error("\(message, privacy: .public)")
            return CleanResult(errors: [CleanError(path: "validation", error: message)], skippedCount: items.count)
        }

        var result = CleanResult()
        var processed = 0
        for chunkStart in stride(from: 0, to: items.count, by: Self.chunkSize) {
            if Task.isCancelled { break }
            let chunk = items[chunkStart..<min(chunkStart + Self.chunkSize, items.count)]
            let timestamp = Date().formatted(.iso8601)
            var logLines: [String] = []
            for item in chunk {
                if Task.isCancelled { break }
                logLines.append(process(item, mode: mode, timestamp: timestamp, into: &result))
            }
            OperationLog.append(logLines)
            processed += chunk.count
            onProgress?(Progress(
                totalItems: items.count,
                processedItems: processed,
                removedSoFar: result.removedCount,
                freedBytesSoFar: result.freedBytes
            ))
            await Task.yield()
        }

        logger.info("Cleaning complete: \(result.removedCount) removed, \(result.freedBytes) bytes freed, \(result.errors.count) errors")
        return result
    }

    private func process(_ item: FileItem, mode: CleanMode, timestamp: String, into result: inout CleanResult) -> String {
        let path = item.url.path(percentEncoded: false)
        do {
            try safetyGuard.validatePath(item.url)
        } catch {
            result.skippedCount += 1
            result.errors.append(CleanError(path: path, error: error.localizedDescription))
            return "\(timestamp) [BLOCKED] \(path) - \(error.localizedDescription)\n"
        }

        let bytes = item.size > 0 || !item.isDirectory ? item.size : DirectorySizing.allocatedSize(of: item.url)
        let movesToTrash = mode == .trash && !SafetyGuard.isInTrash(item.url)

        switch Self.remove(item.url, movingToTrash: movesToTrash) {
        case .removed(let trashURL):
            result.removedCount += 1
            result.freedBytes += bytes
            result.removedURLs.insert(item.url)
            if let trashURL {
                result.trashedItems.append(TrashedItem(originalURL: item.url, trashURL: trashURL, bytes: bytes))
            }
            return "\(timestamp) [REMOVED] \(path) (\(FileSizeFormatter.format(bytes)))\n"
        case .alreadyGone:
            result.skippedCount += 1
            return "\(timestamp) [SKIP] \(path) - already gone\n"
        case .failed(let message):
            result.errors.append(CleanError(path: path, error: message))
            return "\(timestamp) [ERROR] \(path) - \(message)\n"
        }
    }

    private static func remove(_ url: URL, movingToTrash: Bool) -> RemovalOutcome {
        do {
            if movingToTrash {
                var resultingURL: NSURL?
                try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
                return .removed(trashURL: resultingURL as URL?)
            }
            try FileManager.default.removeItem(at: url)
            return .removed(trashURL: nil)
        } catch let error as NSError where isMissingFile(error) {
            return .alreadyGone
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    private static func isMissingFile(_ error: NSError) -> Bool {
        switch (error.domain, error.code) {
        case (NSCocoaErrorDomain, NSFileNoSuchFileError), (NSCocoaErrorDomain, NSFileReadNoSuchFileError):
            true
        case (NSPOSIXErrorDomain, Int(ENOENT)):
            true
        default:
            false
        }
    }
}

enum OperationLog {
    static func append(_ lines: [String]) {
        guard !lines.isEmpty, let data = lines.joined().data(using: .utf8) else { return }
        let fileManager = FileManager.default
        let logFile = MCConstants.operationLogFile
        try? fileManager.createDirectory(at: MCConstants.operationLogDir, withIntermediateDirectories: true)
        guard fileManager.fileExists(atPath: logFile.path(percentEncoded: false)) else {
            try? data.write(to: logFile)
            return
        }
        guard let handle = try? FileHandle(forWritingTo: logFile) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
    }
}

public extension CleaningEngine.CleanResult {
    func summary(selectedCount: Int) -> CleanSummary {
        CleanSummary(
            selectedCount: selectedCount,
            removedCount: removedCount,
            freedBytes: freedBytes,
            errorMessages: errors.map(\.error),
            trashedCount: trashedItems.count,
            permanentlyDeletedCount: max(0, removedCount - trashedItems.count)
        )
    }

    func merging(_ other: Self) -> Self {
        Self(
            removedCount: removedCount + other.removedCount,
            freedBytes: freedBytes + other.freedBytes,
            removedURLs: removedURLs.union(other.removedURLs),
            errors: errors + other.errors,
            skippedCount: skippedCount + other.skippedCount,
            trashedItems: trashedItems + other.trashedItems
        )
    }
}
