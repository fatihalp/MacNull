import Foundation
import MacCleanKit

public struct ProjectJunkScanner: Sendable {
    public init() {}

    static let junkNames: Set<String> = [
        "node_modules", "target", "build", ".build", "dist", ".next", ".nuxt",
        ".turbo", ".parcel-cache", "Pods", ".venv", "venv", "__pycache__",
        ".pytest_cache", ".gradle", ".dart_tool", "vendor",
    ]

    private static let hiddenJunkNames: Set<String> = [
        ".next", ".nuxt", ".turbo", ".parcel-cache", ".venv", ".build",
        ".pytest_cache", ".gradle", ".dart_tool",
    ]

    private static let excludedTopLevelHomeDirectories: Set<String> = [
        "Library", "Applications", "Movies", "Music", "Pictures", "Public", "Downloads",
    ]

    private static let nonCollapsibleHomeChildren: Set<String> = [
        "Documents", "Desktop",
    ]

    private static let maxDiscoveryDepth = 4
    private static let maxDiscoveryDirectories = 2_000

    public static func defaultProjectRoots(
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [URL] {
        let fm = FileManager.default
        let resolvedHome = home.resolvingSymlinksInPath()
        let homePath = normalized(resolvedHome)
        let markers = ProjectJunkFinder.allProjectMarkers
        let resourceKeys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]

        var queue: [(url: URL, depth: Int)] = []
        let topEntries = (try? fm.contentsOfDirectory(
            at: resolvedHome,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [.skipsHiddenFiles]
        )) ?? []

        for entry in topEntries {
            let name = entry.lastPathComponent
            if excludedTopLevelHomeDirectories.contains(name) || junkNames.contains(name) { continue }
            guard let values = try? entry.resourceValues(forKeys: resourceKeys),
                  values.isDirectory == true,
                  values.isSymbolicLink != true,
                  values.isPackage != true,
                  isAllowedRoot(entry) else { continue }
            queue.append((entry, 1))
        }

        var discoveredProjects: [URL] = []
        var visited = 0
        var head = 0

        while head < queue.count && visited < maxDiscoveryDirectories {
            let current = queue[head]
            head += 1
            visited += 1

            let currentPath = normalized(current.url)
            let childNames = (try? fm.contentsOfDirectory(atPath: currentPath)) ?? []
            if childNames.contains(where: { markers.contains($0) }) {
                discoveredProjects.append(current.url)
                continue
            }

            guard current.depth < maxDiscoveryDepth else { continue }

            for childName in childNames {
                if childName.hasPrefix(".") || junkNames.contains(childName) { continue }
                let childURL = current.url.appending(path: childName, directoryHint: .isDirectory)
                guard let values = try? childURL.resourceValues(forKeys: resourceKeys),
                      values.isDirectory == true,
                      values.isSymbolicLink != true,
                      values.isPackage != true else { continue }
                queue.append((childURL, current.depth + 1))
            }
        }

        return collapseProjectRoots(discoveredProjects, homePath: homePath)
    }

    private static func collapseProjectRoots(_ projects: [URL], homePath: String) -> [URL] {
        let nonCollapsibleParents: Set<String> = Set(
            [homePath] + nonCollapsibleHomeChildren.map { homePath + "/" + $0 }
        )

        var byParent: [String: [URL]] = [:]
        for project in projects {
            let parentPath = normalized(project.deletingLastPathComponent())
            byParent[parentPath, default: []].append(project)
        }

        var seen: Set<String> = []
        var result: [URL] = []

        for (parentPath, children) in byParent {
            if children.count >= 2 && !nonCollapsibleParents.contains(parentPath) {
                let key = parentPath.lowercased()
                if seen.insert(key).inserted {
                    result.append(URL(filePath: parentPath, directoryHint: .isDirectory))
                }
            } else {
                for child in children {
                    let key = normalized(child).lowercased()
                    if seen.insert(key).inserted {
                        result.append(child)
                    }
                }
            }
        }

        return result.sorted { normalized($0).localizedStandardCompare(normalized($1)) == .orderedAscending }
    }

    static let walkShare = 0.4

    public func scan(
        root: URL,
        maxDepth: Int = 6,
        onProgress: (@Sendable (Double, Int, UInt64) -> Void)? = nil
    ) -> [ProjectJunkItem] {
        scan(roots: [root], maxDepth: maxDepth, onProgress: onProgress)
    }

    public func scan(
        roots: [URL],
        maxDepth: Int = 6,
        onProgress: (@Sendable (Double, Int, UInt64) -> Void)? = nil
    ) -> [ProjectJunkItem] {
        let allowedRoots = roots.filter { Self.isAllowedRoot($0) }
        guard !allowedRoots.isEmpty else { return [] }

        var allNodes: [ProjectTreeNode] = []
        for root in allowedRoots {
            if Task.isCancelled { return [] }
            allNodes.append(contentsOf: collectNodes(root: root, maxDepth: maxDepth))
        }
        let matches = ProjectJunkFinder.find(nodes: allNodes)
        onProgress?(Self.walkShare, 0, 0)

        var items: [ProjectJunkItem] = []
        var runningBytes: UInt64 = 0
        for (index, item) in matches.enumerated() {
            if Task.isCancelled { return [] }
            let bytes = Self.directoryBytes(URL(filePath: item.path, directoryHint: .isDirectory))
            runningBytes += bytes
            items.append(ProjectJunkItem(
                path: item.path,
                projectPath: item.projectPath,
                kind: item.kind,
                bytes: bytes,
                projectModified: item.projectModified
            ))
            let fraction = Self.walkShare + (1 - Self.walkShare) * Double(index + 1) / Double(matches.count)
            onProgress?(fraction, items.count, runningBytes)
        }
        return items
    }

    public func gitStatuses(for items: [ProjectJunkItem]) async -> [String: GitRepoStatus] {
        let uniqueProjects = Array(Set(items.map(\.projectPath)))
        var statuses: [String: GitRepoStatus] = [:]
        for projectPath in uniqueProjects {
            if Task.isCancelled { break }
            let outcome = await BoundedProcess.run(
                "/usr/bin/git",
                ["-C", projectPath, "status", "--porcelain=v1", "-b"],
                timeout: .seconds(2)
            )
            if outcome.succeeded {
                statuses[projectPath] = GitRepoStatus.parse(outcome.stdoutText)
            }
        }
        return statuses
    }

    static func isAllowedRoot(_ root: URL) -> Bool {
        let path = normalized(root.resolvingSymlinksInPath())
        if path == "/" { return false }
        let home = normalized(FileManager.default.homeDirectoryForCurrentUser)
        let forbidden = ["/System", "/Library", "/Applications", "/usr", "/bin", "/sbin",
                         "/opt", home + "/Library"]
        return !forbidden.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    static func normalized(_ url: URL) -> String {
        var path = url.standardizedFileURL.path(percentEncoded: false)
        while path.count > 1 && path.hasSuffix("/") { path.removeLast() }
        return path
    }

    public func asScanResults(_ items: [ProjectJunkItem]) -> [ScanResult] {
        guard !items.isEmpty else { return [] }
        let files = items.map { item in
            let projectName = (item.projectPath as NSString).lastPathComponent
            let junkName = (item.path as NSString).lastPathComponent
            let displayName = projectName.isEmpty ? junkName : "\(junkName) (\(projectName))"
            return FileItem(
                url: URL(filePath: item.path, directoryHint: .isDirectory),
                name: displayName,
                size: item.bytes,
                allocatedSize: item.bytes,
                isDirectory: true,
                modificationDate: item.projectModified
            )
        }
        return [
            ScanResult(
                category: .projectJunk,
                items: files,
                autoSelect: false
            )
        ]
    }

    private func collectNodes(root: URL, maxDepth: Int) -> [ProjectTreeNode] {
        let fm = FileManager.default
        let home = Self.normalized(fm.homeDirectoryForCurrentUser)
        guard let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey],
            options: [.skipsPackageDescendants]
        ) else { return [] }

        var nodes: [ProjectTreeNode] = []

        nodes.append(node(path: Self.normalized(root), url: root, fm: fm))

        while let url = enumerator.nextObject() as? URL {
            if Task.isCancelled { return [] }
            let name = url.lastPathComponent
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])

            guard values?.isDirectory == true, values?.isSymbolicLink != true else { continue }
            let path = Self.normalized(url)
            if path == home + "/Library" || (name.hasPrefix(".") && !Self.hiddenJunkNames.contains(name)) {
                enumerator.skipDescendants()
                continue
            }
            if enumerator.level > maxDepth {
                enumerator.skipDescendants()
                continue
            }
            nodes.append(node(path: path, url: url, fm: fm))
            if Self.junkNames.contains(name) {
                enumerator.skipDescendants()
            }
        }
        return nodes
    }

    private func node(path: String, url: URL, fm: FileManager) -> ProjectTreeNode {
        let children = (try? fm.contentsOfDirectory(atPath: path)) ?? []
        let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        return ProjectTreeNode(
            path: path,
            bytes: 0,
            modified: modified,
            childNames: children,
            gitignoreLines: children.contains(".gitignore") ? Self.gitignoreLines(in: path) : []
        )
    }

    private static func gitignoreLines(in directory: String) -> [String] {
        let path = (directory as NSString).appendingPathComponent(".gitignore")
        guard let handle = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 256 * 1024),
              let text = String(data: data, encoding: .utf8) else { return [] }
        return text.components(separatedBy: .newlines)
    }

    static func directoryBytes(_ url: URL) -> UInt64 {
        DirectorySizing.allocatedSize(of: url)
    }
}
