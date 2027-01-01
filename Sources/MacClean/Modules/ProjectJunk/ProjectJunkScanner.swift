import Foundation
import MacCleanKit

public struct ProjectJunkScanner: Sendable {
    public init() {}

    static var junkNames: Set<String> { ProjectJunkFinder.junkDirectoryNames }

    private static var hiddenJunkNames: Set<String> { ProjectJunkFinder.hiddenJunkDirectoryNames }

    private static let excludedTopLevelHomeDirectories: Set<String> = [
        "Library", "Applications", "Movies", "Music", "Pictures", "Public", "Downloads",
    ]

    private static let nonCollapsibleHomeChildren: Set<String> = [
        "Documents", "Desktop",
    ]

    private static let maxDiscoveryDepth = 4
    private static let maxDiscoveryDirectoriesPerRoot = 500
    private static let maxDiscoveryDirectoriesTotal = 2_500

    public static func defaultProjectRoots(
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [URL] {
        let fm = FileManager.default
        let resolvedHome = home.resolvingSymlinksInPath()
        let homePath = normalized(resolvedHome)
        let markers = ProjectJunkFinder.allProjectMarkers
        let resourceKeys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]

        let topEntries = ((try? fm.contentsOfDirectory(
            at: resolvedHome,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [.skipsHiddenFiles]
        )) ?? []).sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }

        var topRoots: [URL] = []
        for entry in topEntries {
            let name = entry.lastPathComponent
            if excludedTopLevelHomeDirectories.contains(name) || ProjectJunkFinder.isJunkDirectoryName(name) { continue }
            guard let values = try? entry.resourceValues(forKeys: resourceKeys),
                  values.isDirectory == true,
                  values.isSymbolicLink != true,
                  values.isPackage != true,
                  isAllowedRoot(entry) else { continue }
            topRoots.append(entry)
        }

        var discoveredProjects: [URL] = []
        var totalVisited = 0

        for topRoot in topRoots {
            guard totalVisited < maxDiscoveryDirectoriesTotal else { break }
            var queue: [(url: URL, depth: Int)] = [(topRoot, 1)]
            var rootVisited = 0
            var head = 0

            while head < queue.count,
                  rootVisited < maxDiscoveryDirectoriesPerRoot,
                  totalVisited < maxDiscoveryDirectoriesTotal {
                let current = queue[head]
                head += 1
                rootVisited += 1
                totalVisited += 1

                let currentPath = normalized(current.url)
                let childNames = (try? fm.contentsOfDirectory(atPath: currentPath)) ?? []
                if childNames.contains(where: { markers.contains($0) }) {
                    discoveredProjects.append(current.url)
                    continue
                }

                guard current.depth < maxDiscoveryDepth else { continue }

                for childName in childNames {
                    if childName.hasPrefix(".") || ProjectJunkFinder.isJunkDirectoryName(childName) { continue }
                    let childURL = current.url.appending(path: childName, directoryHint: .isDirectory)
                    guard let values = try? childURL.resourceValues(forKeys: resourceKeys),
                          values.isDirectory == true,
                          values.isSymbolicLink != true,
                          values.isPackage != true else { continue }
                    queue.append((childURL, current.depth + 1))
                }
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
    ) async -> [ProjectJunkItem] {
        await scan(roots: [root], maxDepth: maxDepth, onProgress: onProgress)
    }

    public func scan(
        roots: [URL],
        maxDepth: Int = 6,
        onProgress: (@Sendable (Double, Int, UInt64) -> Void)? = nil
    ) async -> [ProjectJunkItem] {
        let allowedRoots = roots.filter { Self.isAllowedRoot($0) }
        guard !allowedRoots.isEmpty else { return [] }

        let maxConcurrency = min(6, max(2, ProcessInfo.processInfo.activeProcessorCount))
        let allNodes: [ProjectTreeNode] = await withTaskGroup(of: [ProjectTreeNode].self) { group in
            var collected: [ProjectTreeNode] = []
            var nextIndex = 0

            func enqueueNext() {
                guard nextIndex < allowedRoots.count, !Task.isCancelled else { return }
                let root = allowedRoots[nextIndex]
                nextIndex += 1
                group.addTask {
                    self.collectNodes(root: root, maxDepth: maxDepth)
                }
            }

            for _ in 0..<min(maxConcurrency, allowedRoots.count) {
                enqueueNext()
            }

            for await batch in group {
                collected.append(contentsOf: batch)
                enqueueNext()
            }
            return collected
        }
        guard !Task.isCancelled else { return [] }
        let matches = ProjectJunkFinder.find(nodes: allNodes)
        onProgress?(Self.walkShare, 0, 0)
        guard !matches.isEmpty else { return [] }

        let totalMatches = Double(matches.count)
        let items: [ProjectJunkItem] = await withTaskGroup(of: ProjectJunkItem?.self) { group in
            var results: [ProjectJunkItem] = []
            results.reserveCapacity(matches.count)
            var runningBytes: UInt64 = 0
            var nextIndex = 0

            func enqueueNext() {
                guard nextIndex < matches.count, !Task.isCancelled else { return }
                let match = matches[nextIndex]
                nextIndex += 1
                group.addTask {
                    guard !Task.isCancelled else { return nil }
                    let bytes = Self.directoryBytes(URL(filePath: match.path, directoryHint: .isDirectory))
                    guard bytes > 0 else { return nil }
                    return ProjectJunkItem(
                        path: match.path,
                        projectPath: match.projectPath,
                        kind: match.kind,
                        bytes: bytes,
                        projectModified: match.projectModified
                    )
                }
            }

            for _ in 0..<min(maxConcurrency, matches.count) {
                enqueueNext()
            }

            var completed = 0
            for await item in group {
                completed += 1
                if let item {
                    results.append(item)
                    runningBytes += item.bytes
                }
                let fraction = Self.walkShare + (1 - Self.walkShare) * Double(completed) / totalMatches
                onProgress?(fraction, results.count, runningBytes)
                enqueueNext()
            }
            return results
        }
        return items.sorted { lhs, rhs in
            if lhs.bytes != rhs.bytes { return lhs.bytes > rhs.bytes }
            return lhs.path < rhs.path
        }
    }

    public func gitStatuses(for items: [ProjectJunkItem]) async -> [String: GitRepoStatus] {
        let uniqueProjects = Array(Set(items.map(\.projectPath)))
        guard !uniqueProjects.isEmpty else { return [:] }
        let maxConcurrency = min(6, max(2, ProcessInfo.processInfo.activeProcessorCount))

        return await withTaskGroup(of: (String, GitRepoStatus)?.self) { group in
            var statuses: [String: GitRepoStatus] = [:]
            statuses.reserveCapacity(uniqueProjects.count)
            var nextIndex = 0

            func enqueueNext() {
                guard nextIndex < uniqueProjects.count, !Task.isCancelled else { return }
                let projectPath = uniqueProjects[nextIndex]
                nextIndex += 1
                group.addTask {
                    let outcome = await BoundedProcess.run(
                        "/usr/bin/git",
                        ["-C", projectPath, "status", "--porcelain=v1", "-b"],
                        timeout: .seconds(2)
                    )
                    guard outcome.succeeded else { return nil }
                    return (projectPath, GitRepoStatus.parse(outcome.stdoutText))
                }
            }

            for _ in 0..<min(maxConcurrency, uniqueProjects.count) {
                enqueueNext()
            }

            for await result in group {
                if let (path, status) = result {
                    statuses[path] = status
                }
                enqueueNext()
            }
            return statuses
        }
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
            if ProjectJunkFinder.isJunkDirectoryName(name) {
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
