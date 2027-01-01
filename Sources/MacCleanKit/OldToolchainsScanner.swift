import Foundation

public enum OldToolchainsScanner {
    public static func scan() -> [FileItem] {
        var results: [FileItem] = []
        results.append(contentsOf: scanRustToolchains())
        results.append(contentsOf: scanHerdNodeVersions())
        results.append(contentsOf: scanNvmNodeVersions())
        return results
    }

    private static func scanRustToolchains() -> [FileItem] {
        let toolchainsDir = MCConstants.rustupToolchains
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: toolchainsDir,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let dirEntries = entries.filter { url in
            (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        }
        guard dirEntries.count > 1 else { return [] }

        let keptToolchain = determineLatestRustToolchain(from: dirEntries)
        var items: [FileItem] = []
        let hashesDir = MCConstants.rustupUpdateHashes

        for dir in dirEntries {
            if let kept = keptToolchain, dir.lastPathComponent == kept.lastPathComponent {
                continue
            }
            let size = DirectorySizing.allocatedSize(of: dir)
            items.append(FileItem(
                url: dir,
                name: dir.lastPathComponent,
                size: size,
                allocatedSize: size,
                isDirectory: true
            ))

            let hashFile = hashesDir.appending(path: dir.lastPathComponent)
            if fm.fileExists(atPath: hashFile.path(percentEncoded: false)) {
                let hashSize = (try? hashFile.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(UInt64.init) ?? 0
                items.append(FileItem(
                    url: hashFile,
                    name: hashFile.lastPathComponent,
                    size: hashSize,
                    allocatedSize: hashSize,
                    isDirectory: false
                ))
            }
        }
        return items
    }

    private static func determineLatestRustToolchain(from urls: [URL]) -> URL? {
        if let stable = urls.first(where: { $0.lastPathComponent.lowercased().hasPrefix("stable") }) {
            return stable
        }
        return urls.sorted { compareVersions($0.lastPathComponent, $1.lastPathComponent) }.last
    }

    private static func scanHerdNodeVersions() -> [FileItem] {
        olderNodeVersions(
            in: MCConstants.herdNodeVersions,
            aliasFile: MCConstants.herdDefaultNodeAlias
        )
    }

    private static func scanNvmNodeVersions() -> [FileItem] {
        olderNodeVersions(
            in: MCConstants.nvmNodeVersions,
            aliasFile: MCConstants.nvmDefaultNodeAlias
        )
    }

    private static func olderNodeVersions(in directory: URL, aliasFile: URL) -> [FileItem] {
        let defaultAlias = (try? String(contentsOf: aliasFile, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let kept = Set([defaultAlias, defaultAlias.map { "v" + $0 }].compactMap { $0 })
        return olderVersionEntries(in: directory, alsoKeeping: kept, includeFiles: false)
    }

    public static func scanClaudeCodeVersions() -> [FileItem] {
        olderVersionEntries(in: MCConstants.claudeDesktopCodeVersions, includeFiles: false)
            + olderVersionEntries(in: MCConstants.claudeLocalVersions, includeFiles: true)
    }

    private static func olderVersionEntries(
        in directory: URL,
        alsoKeeping kept: Set<String> = [],
        includeFiles: Bool
    ) -> [FileItem] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let versions = entries
            .filter { url in
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values?.isSymbolicLink != true else { return false }
                let isDir = values?.isDirectory == true
                return includeFiles || isDir
            }
            .filter { !extractNumbers(from: $0.lastPathComponent).isEmpty }
            .sorted { compareVersions($0.lastPathComponent, $1.lastPathComponent) }
        guard versions.count > 1, let newest = versions.last else { return [] }

        return versions
            .filter { $0.lastPathComponent != newest.lastPathComponent && !kept.contains($0.lastPathComponent) }
            .compactMap { entry in
                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .totalFileAllocatedSizeKey, .fileSizeKey])
                let isDir = values?.isDirectory == true
                let size = isDir
                    ? DirectorySizing.allocatedSize(of: entry)
                    : UInt64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
                guard size > 0 else { return nil }
                return FileItem(url: entry, name: entry.lastPathComponent, size: size, allocatedSize: size, isDirectory: isDir)
            }
    }

    private static func compareVersions(_ a: String, _ b: String) -> Bool {
        let aNums = extractNumbers(from: a)
        let bNums = extractNumbers(from: b)
        for i in 0..<min(aNums.count, bNums.count) {
            if aNums[i] != bNums[i] {
                return aNums[i] < bNums[i]
            }
        }
        return aNums.count < bNums.count
    }

    private static func extractNumbers(from string: String) -> [Int] {
        string.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
    }
}
