import Foundation

public enum CleanDisposition: Sendable, Equatable {
    case permanent
    case trash
}

public enum DeletionPolicy {
    public static func disposition(for category: ScanCategory, url: URL) -> CleanDisposition {
        if SafetyGuard.isInTrash(url) {
            return .permanent
        }

        switch category {
        case .userCaches,
             .systemCaches,
             .userLogs,
             .systemLogs,
             .packageManagerCaches,
             .ideCaches,
             .appCaches,
             .browserPrivacy,
             .brokenDownloads,
             .incompleteDownloads,
             .trashBins,
             .systemPrivacy,
             .dockerData,
             .dockerVolumes:
            return .permanent

        case .aiToolCaches:
            let path = url.path(percentEncoded: false)
            return AIConversationMatcher.isConversation(path: path) ? .trash : .permanent

        case .xcodeJunk:
            let path = SafetyGuard.canonicalizeMacOSFirmlinks(url.standardizedFileURL.path(percentEncoded: false))
            let archives = SafetyGuard.canonicalizeMacOSFirmlinks(MCConstants.xcodeArchives.standardizedFileURL.path(percentEncoded: false))
            return PathExclusion.isInside(path, root: archives) ? .trash : .permanent

        case .brokenPreferences,
             .brokenLoginItems,
             .documentVersions,
             .iosDeviceBackups,
             .oldUpdates,
             .universalBinaries,
             .deletedUsers,
             .unusedDiskImages,
             .appLeftovers,
             .mailAttachments,
             .malware,
             .largeFiles,
             .oldFiles,
             .duplicates,
             .projectJunk:
            return .trash
        }
    }

    public static func disposition(for url: URL) -> CleanDisposition {
        if SafetyGuard.isInTrash(url) {
            return .permanent
        }
        let path = SafetyGuard.canonicalizeMacOSFirmlinks(url.standardizedFileURL.path(percentEncoded: false)).lowercased()
        if permanentSystemRoots.contains(where: { PathExclusion.isInside(path, root: $0) }) {
            return .permanent
        }
        return .trash
    }

    private static let permanentSystemRoots: [String] = {
        var roots: [URL] = [
            MCConstants.userCaches,
            MCConstants.userLogs,
            MCConstants.systemCaches,
            MCConstants.osSystemCaches,
            MCConstants.systemLogs,
            MCConstants.varLog,
        ]
        if let darwinCache = MCConstants.darwinUserCacheDir {
            roots.append(darwinCache)
        }
        if let darwinTemp = MCConstants.darwinUserTempDir {
            roots.append(darwinTemp)
        }
        return roots.map {
            SafetyGuard.canonicalizeMacOSFirmlinks($0.standardizedFileURL.path(percentEncoded: false)).lowercased()
        }
    }()
}
