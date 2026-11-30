import Foundation

public enum DockerReclaimTarget: Hashable, Sendable {
    case stoppedContainers
    case unusedImages
    case buildCache
    case volume(String)

    public static let engineRoot = MCConstants.dockerDesktopDiskImages[0]
    public static let volumesRoot = engineRoot.appending(path: volumesComponent)

    private static let volumesComponent = "Volumes"

    public static func isValidVolumeName(_ name: String) -> Bool {
        guard let first = name.unicodeScalars.first, isASCIIAlphanumeric(first) else { return false }
        return name.unicodeScalars.allSatisfy { isASCIIAlphanumeric($0) || "_.-".unicodeScalars.contains($0) }
    }

    private static func isASCIIAlphanumeric(_ scalar: Unicode.Scalar) -> Bool {
        scalar.isASCII && (("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar) || ("0"..."9").contains(scalar))
    }

    public var label: String {
        switch self {
        case .stoppedContainers: "Stopped Containers"
        case .unusedImages: "Unused Images"
        case .buildCache: "Build Cache"
        case .volume(let name): name
        }
    }

    public var category: ScanCategory {
        switch self {
        case .stoppedContainers, .unusedImages, .buildCache: .dockerData
        case .volume: .dockerVolumes
        }
    }

    public var executionOrder: Int {
        switch self {
        case .stoppedContainers: 0
        case .unusedImages: 1
        case .buildCache: 2
        case .volume: 3
        }
    }

    public var virtualURL: URL {
        switch self {
        case .volume(let name): Self.volumesRoot.appending(path: name)
        default: Self.engineRoot.appending(path: label)
        }
    }

    public init?(virtualURL url: URL) {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        let volumesPrefix = Self.volumesRoot.standardizedFileURL.path(percentEncoded: false) + "/"
        if path.hasPrefix(volumesPrefix) {
            let name = String(path.dropFirst(volumesPrefix.count))
            guard Self.isValidVolumeName(name) else { return nil }
            self = .volume(name)
            return
        }
        let match = [Self.stoppedContainers, .unusedImages, .buildCache].first {
            $0.virtualURL.standardizedFileURL.path(percentEncoded: false) == path
        }
        guard let match else { return nil }
        self = match
    }

    public var arguments: [String]? {
        switch self {
        case .stoppedContainers: ["container", "prune", "--force"]
        case .unusedImages: ["image", "prune", "--all", "--force"]
        case .buildCache: ["builder", "prune", "--all", "--force"]
        case .volume(let name): Self.isValidVolumeName(name) ? ["volume", "rm", name] : nil
        }
    }
}

public struct DockerReclaimFinding: Equatable, Sendable {
    public let target: DockerReclaimTarget
    public let bytes: UInt64

    public init(target: DockerReclaimTarget, bytes: UInt64) {
        self.target = target
        self.bytes = bytes
    }
}

public enum DockerReclaimInventory {
    public static let verboseArguments = ["system", "df", "--verbose", "--format", "json"]

    public static func findings(summary: [DockerDiskRow], verbose: Data) -> [DockerReclaimFinding] {
        let engineFindings = summary.compactMap { row -> DockerReclaimFinding? in
            guard let target = target(for: row.category) else { return nil }
            return DockerReclaimFinding(target: target, bytes: DockerSizeParser.bytes(from: row.reclaimable))
        }
        return (engineFindings + unusedVolumes(verbose)).filter { $0.bytes > 0 }
    }

    static func unusedVolumes(_ data: Data) -> [DockerReclaimFinding] {
        struct Report: Decodable {
            struct Volume: Decodable {
                let name: String
                let links: String
                let size: String
                enum CodingKeys: String, CodingKey {
                    case name = "Name", links = "Links", size = "Size"
                }
            }
            let volumes: [Volume]?
            enum CodingKeys: String, CodingKey {
                case volumes = "Volumes"
            }
        }
        guard let report = try? JSONDecoder().decode(Report.self, from: data) else { return [] }
        return (report.volumes ?? []).compactMap { volume in
            guard volume.links == "0", DockerReclaimTarget.isValidVolumeName(volume.name) else { return nil }
            return DockerReclaimFinding(target: .volume(volume.name), bytes: DockerSizeParser.bytes(from: volume.size))
        }
    }

    private static func target(for category: DockerDiskCategory) -> DockerReclaimTarget? {
        switch category {
        case .containers: .stoppedContainers
        case .images: .unusedImages
        case .buildCache: .buildCache
        case .volumes: nil
        }
    }
}

public enum DockerSizeParser {
    private static let multipliers: [String: Double] = [
        "b": 1,
        "kb": 1e3, "mb": 1e6, "gb": 1e9, "tb": 1e12, "pb": 1e15,
        "kib": 1024, "mib": 1_048_576, "gib": 1_073_741_824, "tib": 1_099_511_627_776,
    ]

    public static func bytes(from text: String) -> UInt64 {
        let trimmed = text.drop { $0.isWhitespace }
        let number = trimmed.prefix { $0.isNumber || $0 == "." }
        let unitText = trimmed.dropFirst(number.count).drop { $0.isWhitespace }.prefix { $0.isLetter }
        guard let value = Double(number) else { return 0 }
        let unit = unitText.isEmpty ? "b" : unitText.lowercased()
        guard let multiplier = multipliers[unit] else { return 0 }
        return UInt64(value * multiplier)
    }

    public static func reclaimedBytes(fromPruneOutput text: String) -> UInt64? {
        guard let line = text.split(whereSeparator: \.isNewline)
            .first(where: { $0.localizedCaseInsensitiveContains("reclaimed space") }),
              let colon = line.lastIndex(of: ":") else { return nil }
        return bytes(from: String(line[line.index(after: colon)...]))
    }
}
