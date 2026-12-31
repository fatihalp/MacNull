import Foundation
import MacCleanKit

public enum AppLeftoversScanner {

    private static let appSearchRoots: [URL] = [
        URL(filePath: "/Applications"),
        URL(filePath: "/Applications/Utilities"),
        URL(filePath: "/System/Applications"),
        URL(filePath: "/System/Applications/Utilities"),
        MCConstants.home.appending(path: "Applications"),
    ]

    private static var safeRoots: [URL] {
        [
            MCConstants.userCaches,
            MCConstants.userLogs,
            MCConstants.userHTTPStorages,
            MCConstants.userSavedAppState,
            MCConstants.userWebKit,
        ]
    }

    public static func scan(
        roots: [URL]? = nil,
        installedBundleIDs: Set<String>? = nil
    ) -> [FileItem] {
        let installed = installedBundleIDs ?? Self.installedBundleIDs()

        guard !installed.isEmpty else { return [] }

        let installedVendors = OrphanedAppFiles.vendorPrefixes(for: installed)
        let fm = FileManager.default
        var candidates: [(url: URL, name: String, isDir: Bool)] = []
        var seenURLs: Set<URL> = []

        for root in roots ?? safeRoots {
            guard let entries = try? fm.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for entry in entries {
                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values?.isSymbolicLink != true else { continue }
                let candidate = entry.lastPathComponent
                guard OrphanedAppFiles.isOrphan(bundleID: candidate, installedVendorPrefixes: installedVendors)
                else { continue }
                guard seenURLs.insert(entry.standardizedFileURL).inserted else { continue }
                candidates.append((entry, candidate, values?.isDirectory ?? true))
            }
        }

        let items = candidates.compactMap { candidate -> FileItem? in
            let size = DirectorySizing.allocatedSize(of: candidate.url)
            guard size > 0 else { return nil }
            return FileItem(
                url: candidate.url,
                name: candidate.name,
                size: size,
                allocatedSize: size,
                isDirectory: candidate.isDir
            )
        }

        return items.sorted { $0.size > $1.size }
    }

    static func installedBundleIDs() -> Set<String> {
        installedBundleIDs(in: appSearchRoots)
    }

    static func installedBundleIDs(in roots: [URL]) -> Set<String> {
        var ids: Set<String> = []
        for root in roots {
            for app in AppDiscovery.appBundles(in: root) {
                let infoURL = app.appending(path: "Contents/Info.plist")
                guard let data = try? Data(contentsOf: infoURL),
                      let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                      let id = plist["CFBundleIdentifier"] as? String
                else { continue }
                ids.insert(id.lowercased())
            }
        }
        return ids
    }
}
