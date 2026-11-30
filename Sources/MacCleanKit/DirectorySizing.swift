import Foundation

public enum DirectorySizing {
    private static let entryKeys: [URLResourceKey] = [
        .totalFileAllocatedSizeKey,
        .fileAllocatedSizeKey,
        .fileSizeKey,
        .isRegularFileKey,
        .linkCountKey,
    ]

    private static let entryKeySet: Set<URLResourceKey> = Set(entryKeys)

    public static func allocatedSize(
        of url: URL,
        options: FileManager.DirectoryEnumerationOptions = [],
        maxEntries: Int? = nil
    ) -> UInt64 {
        let fm = FileManager.default
        if let rootValues = try? url.resourceValues(forKeys: [.isDirectoryKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey]),
           rootValues.isDirectory != true {
            return UInt64(rootValues.totalFileAllocatedSize ?? rootValues.fileAllocatedSize ?? rootValues.fileSize ?? 0)
        }

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: entryKeys,
            options: options
        ) else {
            return 0
        }

        var total: UInt64 = 0
        var hardLinks = HardLinkTracker()
        var visited = 0

        for case let fileURL as URL in enumerator {
            if Task.isCancelled { break }
            if let maxEntries {
                visited += 1
                if visited > maxEntries { break }
            }
            guard let values = try? fileURL.resourceValues(forKeys: entryKeySet),
                  values.isRegularFile == true,
                  hardLinks.shouldCount(fileURL, linkCount: values.linkCount) else {
                continue
            }
            total += UInt64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0)
        }

        return total
    }
}
