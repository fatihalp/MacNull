import Foundation

public struct ScanPathClaims {
    private var claimedPaths: Set<String> = []
    private var ancestorsOfClaimedPaths: Set<String> = []

    public init() {}

    public mutating func claim(_ results: [ScanResult]) -> [ScanResult] {
        results.compactMap { result in
            let unclaimedItems = result.items.filter { claimIfUnclaimed($0.url) }
            guard !unclaimedItems.isEmpty else { return nil }
            return ScanResult(category: result.category, items: unclaimedItems, autoSelect: result.autoSelect)
        }
    }

    private mutating func claimIfUnclaimed(_ url: URL) -> Bool {
        let path = Self.normalizedPath(of: url)
        let ancestors = Self.ancestors(of: path)
        guard !claimedPaths.contains(path),
              !ancestorsOfClaimedPaths.contains(path),
              ancestors.allSatisfy({ !claimedPaths.contains($0) })
        else { return false }
        claimedPaths.insert(path)
        ancestorsOfClaimedPaths.formUnion(ancestors)
        return true
    }

    private static func normalizedPath(of url: URL) -> String {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        guard path.count > 1, path.hasSuffix("/") else { return path }
        return String(path.dropLast())
    }

    private static func ancestors(of path: String) -> [String] {
        var result: [String] = []
        var current = path
        while let separator = current.lastIndex(of: "/"), separator > current.startIndex {
            current = String(current[..<separator])
            result.append(current)
        }
        return result
    }
}
