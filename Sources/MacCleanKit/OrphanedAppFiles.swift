import Foundation

public enum OrphanedAppFiles {
    static let neverFlagPrefixes = [
        "com.apple.",
        "org.swift.",
        "org.chromium.",
        "com.google.keystone",
        "org.qt-project.",
        "io.qt.",
        "com.github.electron",
        "com.electron.",
    ]

    public static func vendorPrefixes(for installedBundleIDs: Set<String>) -> Set<String> {
        Set(installedBundleIDs.map { vendorPrefix(of: $0.lowercased()) })
    }

    public static func isOrphan(bundleID: String, installedBundleIDs: Set<String>) -> Bool {
        isOrphan(bundleID: bundleID, installedVendorPrefixes: vendorPrefixes(for: installedBundleIDs))
    }

    public static func isOrphan(bundleID: String, installedVendorPrefixes: Set<String>) -> Bool {
        let id = bundleID.lowercased()
        guard isBundleIDLike(id) else { return false }
        if neverFlagPrefixes.contains(where: { id.hasPrefix($0) }) {
            return false
        }
        return !installedVendorPrefixes.contains(vendorPrefix(of: id))
    }

    static func vendorPrefix(of id: String) -> String {
        id.split(separator: ".").prefix(2).joined(separator: ".")
    }

    static func isBundleIDLike(_ s: String) -> Bool {
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3, parts.allSatisfy({ !$0.isEmpty }) else { return false }
        return s.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "_" }
    }
}
