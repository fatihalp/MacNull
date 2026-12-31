import Foundation
import AppKit
import MacCleanKit

public struct SystemJunkModule: ScanModule {
    public let id = "system_junk"
    public let name = "System Junk"
    public let category = ModuleCategory.cleanup

    private let scanner = TargetedScanner()

    public init() {}

    public static let allCategories: [JunkCategory] = [
        XcodeJunkCategory(),
        PackageManagerCachesCategory(),
        IDECachesCategory(),
        AIToolCachesCategory(),
        AppCachesCategory(),
        AppLeftoversCategory(),
        UserCacheCategory(),
        SystemCacheCategory(),
        UserLogCategory(),
        SystemLogCategory(),
        BrokenPreferencesCategory(),
        BrokenLoginItemsCategory(),
        DocumentVersionsCategory(),
        BrokenDownloadsCategory(),
        IncompleteDownloadsCategory(),
        IOSDeviceBackupsCategory(),
        OldUpdatesCategory(),
        UnusedDiskImagesCategory(),
        UniversalBinariesCategory(),
        DeletedUsersCategory(),
    ]

    public func scan() async -> [ScanResult] {
        await scan(onProgress: nil)
    }

    public func scan(
        onProgress: (@Sendable (_ phase: String, _ count: Int, _ bytes: UInt64, _ fraction: Double) -> Void)?
    ) async -> [ScanResult] {
        let categories = Self.allCategories
        let total = Double(categories.count)
        let maxConcurrency = min(4, max(2, ProcessInfo.processInfo.activeProcessorCount))

        var orderedResults = [ScanResult?](repeating: nil, count: categories.count)
        var completedCount = 0
        var runningCount = 0
        var runningBytes: UInt64 = 0

        await withTaskGroup(of: (index: Int, name: String, result: ScanResult?).self) { group in
            var nextIndex = 0

            func enqueueNext() {
                guard nextIndex < categories.count, !Task.isCancelled else { return }
                let index = nextIndex
                let junkCategory = categories[index]
                nextIndex += 1
                group.addTask {
                    let scanCategory = junkCategory.scanCategory
                    let items = await self.scanItems(for: junkCategory) { _, _ in }
                    let result = items.isEmpty
                        ? nil
                        : ScanResult(category: scanCategory, items: items, autoSelect: scanCategory.autoSelect)
                    return (index, scanCategory.displayName, result)
                }
            }

            for _ in 0..<min(maxConcurrency, categories.count) {
                enqueueNext()
            }

            for await outcome in group {
                completedCount += 1
                if let result = outcome.result {
                    orderedResults[outcome.index] = result
                    runningCount += result.fileCount
                    runningBytes += result.totalSize
                }
                onProgress?(outcome.name, runningCount, runningBytes, Double(completedCount) / total)
                enqueueNext()
            }
        }

        let results = orderedResults.compactMap { $0 }
        var claims = ScanPathClaims()
        return claims.claim(results)
            .filteringUncleanable()
            .sorted { $0.totalSize > $1.totalSize }
    }

    private func scanItems(
        for junkCategory: JunkCategory,
        onProgress: @escaping @Sendable (Int, UInt64) -> Void
    ) async -> [FileItem] {
        switch junkCategory.scanCategory {
        case .universalBinaries:
            return await Task.detached(priority: .userInitiated) {
                UniversalBinariesScanner.scanAllApplicationsDirectories()
            }.value
        case .appLeftovers:
            return await Task.detached(priority: .userInitiated) {
                AppLeftoversScanner.scan()
            }.value
        case .deletedUsers:
            return await Task.detached(priority: .userInitiated) {
                DeletedUsersScanner.scanForDeletedUserFolders()
            }.value
        case .packageManagerCaches:
            let cacheItems = await scanner.scan(targets: junkCategory.targets, onProgress: onProgress)
            let oldToolchainItems = await Task.detached(priority: .userInitiated) {
                OldToolchainsScanner.scan()
            }.value
            return cacheItems + oldToolchainItems
        case .aiToolCaches:
            let cacheItems = await scanner.scan(targets: junkCategory.targets, onProgress: onProgress)
            let oldClaudeCodeItems = await Task.detached(priority: .userInitiated) {
                OldToolchainsScanner.scanClaudeCodeVersions()
            }.value
            return cacheItems + oldClaudeCodeItems
        default:
            let items = await scanner.scan(targets: junkCategory.targets, onProgress: onProgress)
            return Self.filterBrokenEntries(items, for: junkCategory)
        }
    }

    private static func filterBrokenEntries(_ items: [FileItem], for junkCategory: JunkCategory) -> [FileItem] {
        let appExistsForBundleID: (String) -> Bool = {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil
        }
        if let brokenPreferences = junkCategory as? BrokenPreferencesCategory {
            return brokenPreferences.filterBroken(
                items,
                loadData: { try? Data(contentsOf: $0) },
                appExistsForBundleID: appExistsForBundleID
            )
        }
        if let brokenLoginItems = junkCategory as? BrokenLoginItemsCategory {
            return brokenLoginItems.filterBroken(
                items,
                loadData: { try? Data(contentsOf: $0) },
                fileExists: { FileManager.default.fileExists(atPath: $0) },
                appExistsForBundleID: appExistsForBundleID
            )
        }
        return items
    }
}
