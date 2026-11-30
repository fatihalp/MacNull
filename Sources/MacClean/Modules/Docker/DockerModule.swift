import Foundation
import MacCleanKit

public struct DockerModule: ScanModule {
    public let id = "docker"
    public let name = "Docker"
    public let category = ModuleCategory.cleanup
    public var deepCleanOnly: Bool { true }

    private let client = DockerEngineClient()

    public init() {}

    public func scan() async -> [ScanResult] {
        let findings = await client.reclaimableFindings()
        let itemsByCategory = Dictionary(grouping: findings, by: \.target.category).mapValues { group in
            group.map { finding in
                FileItem(
                    url: finding.target.virtualURL,
                    name: finding.target.label,
                    size: finding.bytes,
                    allocatedSize: finding.bytes,
                    isDirectory: false
                )
            }
        }
        return itemsByCategory
            .map { ScanResult(category: $0.key, items: $0.value, autoSelect: $0.key.autoSelect) }
            .sorted { $0.totalSize > $1.totalSize }
    }
}
