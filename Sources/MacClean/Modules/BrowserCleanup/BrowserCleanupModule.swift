import Foundation
import MacCleanKit

public struct BrowserCleanupModule: ScanModule {
    public let id = "browser_cleanup"
    public let name = "Browser Caches"
    public let category = ModuleCategory.cleanup
    public let includedInSmartScan = true

    public enum TimeFilter: Sendable {
        case today
        case lastWeek
        case lastMonth
        case lastYear
        case allTime

        var maxAge: TimeInterval? {
            switch self {
            case .today: 24 * 3600
            case .lastWeek: 7 * 24 * 3600
            case .lastMonth: 30 * 24 * 3600
            case .lastYear: 365 * 24 * 3600
            case .allTime: nil
            }
        }
    }

    private let scanner = TargetedScanner()
    private let timeFilter: TimeFilter

    public init(timeFilter: TimeFilter = .allTime) {
        self.timeFilter = timeFilter
    }

    public func scan() async -> [ScanResult] {
        await scan(onProgress: nil)
    }

    public func scan(
        onProgress: (@Sendable (_ phase: String, _ count: Int, _ bytes: UInt64, _ fraction: Double) -> Void)?
    ) async -> [ScanResult] {
        let browserItems = await scanBrowserData(onProgress: { count, bytes in
            onProgress?(name, count, bytes, 0.5)
        })
        var results: [ScanResult] = []
        if !browserItems.isEmpty {
            results.append(ScanResult(category: .browserPrivacy, items: browserItems))
        }
        let totalCount = results.reduce(0) { $0 + $1.fileCount }
        let totalBytes = results.reduce(0) { $0 + $1.totalSize }
        onProgress?(name, totalCount, totalBytes, 1.0)
        return results.filteringUncleanable()
    }

    private func scanBrowserData(
        onProgress: (@Sendable (_ count: Int, _ bytes: UInt64) -> Void)? = nil
    ) async -> [FileItem] {
        let isFilteredByAge = timeFilter.maxAge != nil
        let maxAge = timeFilter.maxAge

        let directRoots: [URL] = [
            MCConstants.safariCache,
            MCConstants.userContainers.appending(path: "com.apple.Safari/Data/Library/Caches"),
            MCConstants.userLibrary.appending(path: "Safari/Favicon Cache"),
            MCConstants.userLibrary.appending(path: "Safari/Touch Icons Cache"),
            MCConstants.userCaches.appending(path: "company.thebrowser.Browser"),
            MCConstants.userCaches.appending(path: "Microsoft Edge"),
            MCConstants.userCaches.appending(path: "com.operasoftware.Opera"),
            MCConstants.userCaches.appending(path: "Vivaldi"),
        ]

        let profileContainerRoots: [URL] = [
            MCConstants.chromeCache,
            MCConstants.firefoxCache,
            MCConstants.userCaches.appending(path: "BraveSoftware/Brave-Browser"),
        ]

        var targets: [ScanTarget] = directRoots.map {
            ScanTarget(path: $0, recursive: isFilteredByAge, maxAge: maxAge)
        }

        for root in profileContainerRoots {
            if isFilteredByAge {
                targets.append(ScanTarget(path: root, recursive: true, maxAge: maxAge))
            } else {
                targets.append(contentsOf: Self.profileSubtargets(under: root))
            }
        }

        return await scanner.scan(targets: targets, onProgress: onProgress)
    }

    private static func profileSubtargets(under root: URL) -> [ScanTarget] {
        guard let profiles = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var targets: [ScanTarget] = []
        for profile in profiles {
            let isDir = (try? profile.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            if isDir {
                targets.append(ScanTarget(path: profile, recursive: false))
            } else {
                targets.append(ScanTarget(path: root, recursive: false))
                break
            }
        }
        return targets
    }
}
