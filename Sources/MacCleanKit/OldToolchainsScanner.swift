import Foundation

public enum OldToolchainsScanner {
    public static func scan() -> [FileItem] {
        var results: [FileItem] = []
        results.append(contentsOf: scanRustToolchains())
        results.append(contentsOf: scanGradleWrappers())
        results.append(contentsOf: scanHerdNodeVersions())
        return results
    }

    private static func scanRustToolchains() -> [FileItem] {
        let toolchainsDir: URL = MCConstants.home.appending(path: ".rustup/toolchains")
        let fm: FileManager = FileManager.default
        guard let entries: [URL] = try? fm.contentsOfDirectory(
            at: toolchainsDir,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let dirEntries: [URL] = entries.filter { url in
            (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        }
        guard dirEntries.count > 1 else { return [] }

        let keptToolchain: URL? = determineLatestRustToolchain(from: dirEntries)
        var items: [FileItem] = []
        let hashesDir: URL = MCConstants.home.appending(path: ".rustup/update-hashes")

        for dir: URL in dirEntries {
            if let kept: URL = keptToolchain, dir.lastPathComponent == kept.lastPathComponent {
                continue
            }
            let size: UInt64 = DirectorySizing.allocatedSize(of: dir)
            items.append(FileItem(
                url: dir,
                name: dir.lastPathComponent,
                size: size,
                allocatedSize: size,
                isDirectory: true
            ))

            let hashFile: URL = hashesDir.appending(path: dir.lastPathComponent)
            if fm.fileExists(atPath: hashFile.path(percentEncoded: false)) {
                let hashSize: UInt64 = (try? hashFile.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(UInt64.init) ?? 0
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
        if let stable: URL = urls.first(where: { $0.lastPathComponent.lowercased().hasPrefix("stable") }) {
            return stable
        }
        return urls.sorted { a, b in
            compareVersions(a.lastPathComponent, b.lastPathComponent)
        }.last
    }

    private static func scanGradleWrappers() -> [FileItem] {
        olderVersionDirectories(in: MCConstants.home.appending(path: ".gradle/wrapper/dists"))
    }

    private static func scanHerdNodeVersions() -> [FileItem] {
        let defaultAlias = (try? String(contentsOf: MCConstants.herdDefaultNodeAlias, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return olderVersionDirectories(
            in: MCConstants.herdNodeVersions,
            alsoKeeping: Set([defaultAlias, defaultAlias.map { "v" + $0 }].compactMap { $0 })
        )
    }

    public static func scanClaudeCodeVersions() -> [FileItem] {
        olderVersionDirectories(in: MCConstants.claudeDesktopCodeVersions)
    }

    private static func olderVersionDirectories(in directory: URL, alsoKeeping kept: Set<String> = []) -> [FileItem] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let versions = entries
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false }
            .filter { !extractNumbers(from: $0.lastPathComponent).isEmpty }
            .sorted { compareVersions($0.lastPathComponent, $1.lastPathComponent) }
        guard versions.count > 1, let newest = versions.last else { return [] }

        return versions
            .filter { $0.lastPathComponent != newest.lastPathComponent && !kept.contains($0.lastPathComponent) }
            .map { dir in
                let size = DirectorySizing.allocatedSize(of: dir)
                return FileItem(url: dir, name: dir.lastPathComponent, size: size, allocatedSize: size, isDirectory: true)
            }
    }

    private static func compareVersions(_ a: String, _ b: String) -> Bool {
        let aNums: [Int] = extractNumbers(from: a)
        let bNums: [Int] = extractNumbers(from: b)
        for i: Int in 0..<min(aNums.count, bNums.count) {
            if aNums[i] != bNums[i] {
                return aNums[i] < bNums[i]
            }
        }
        return aNums.count < bNums.count
    }

    private static func extractNumbers(from string: String) -> [Int] {
        let components: [String] = string.components(separatedBy: CharacterSet.decimalDigits.inverted)
        return components.compactMap { Int($0) }
    }
}
