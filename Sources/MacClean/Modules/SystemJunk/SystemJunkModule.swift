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
        AppLeftoversCategory(),
    ]

    public func scan() async -> [ScanResult] {
        await scan(onProgress: nil)
    }

    public func scan(
        onProgress: (@Sendable (_ phase: String, _ count: Int, _ bytes: UInt64, _ fraction: Double) -> Void)?
    ) async -> [ScanResult] {
        let categories = Self.allCategories
        var results: [ScanResult] = []
        var runningCount = 0
        var runningBytes: UInt64 = 0
        let total = Double(categories.count)

        for (index, junkCategory) in categories.enumerated() {
            if Task.isCancelled { break }

            let scanCategory = junkCategory.scanCategory
            let startFraction = Double(index) / total
            let midFraction = (Double(index) + 0.5) / total
            let endFraction = Double(index + 1) / total
            let baseCount = runningCount
            let baseBytes = runningBytes
            onProgress?(scanCategory.displayName, runningCount, runningBytes, startFraction)

            let items = await scanItems(for: junkCategory) { count, bytes in
                onProgress?(scanCategory.displayName, baseCount + count, baseBytes + bytes, midFraction)
            }

            if !items.isEmpty {
                let result = ScanResult(category: scanCategory, items: items, autoSelect: scanCategory.autoSelect)
                results.append(result)
                runningCount += result.fileCount
                runningBytes += result.totalSize
            }
            onProgress?(scanCategory.displayName, runningCount, runningBytes, endFraction)
        }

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
