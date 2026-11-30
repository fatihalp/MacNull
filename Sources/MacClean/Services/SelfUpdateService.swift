import Foundation
import CryptoKit
import MacCleanKit

struct SelfUpdateRelease: Sendable, Equatable {
    let version: String
    let tagName: String
    let releaseNotes: String
    let htmlURL: URL
    let dmgURL: URL
    let checksumURL: URL?
    let dmgSize: Int64
}

enum SelfUpdateError: LocalizedError {
    case invalidResponse
    case noDiskImageAsset
    case checksumMismatch
    case mountFailed
    case appBundleNotFound
    case signatureInvalid
    case copyFailed
    case installLocationNotWritable(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "Could not reach GitHub releases."
        case .noDiskImageAsset:
            "No macOS disk image was found in the latest release."
        case .checksumMismatch:
            "Downloaded update failed SHA-256 verification."
        case .mountFailed:
            "Could not mount the downloaded update disk image."
        case .appBundleNotFound:
            "Could not find MacNull.app inside the update disk image."
        case .signatureInvalid:
            "Update package failed code signature verification."
        case .copyFailed:
            "Could not stage the updated application bundle."
        case .installLocationNotWritable(let path):
            "Cannot write to \(path). Download the DMG manually to install."
        }
    }
}

enum SelfUpdateService {
    private struct GitHubReleasePayload: Decodable {
        let tagName: String
        let body: String?
        let htmlUrl: String
        let draft: Bool?
        let prerelease: Bool?
        let assets: [GitHubAssetPayload]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case body
            case htmlUrl = "html_url"
            case draft
            case prerelease
            case assets
        }
    }

    private struct GitHubAssetPayload: Decodable {
        let name: String
        let size: Int64
        let browserDownloadUrl: String

        enum CodingKeys: String, CodingKey {
            case name
            case size
            case browserDownloadUrl = "browser_download_url"
        }
    }

    static func fetchLatestRelease(currentVersion: String = MCConstants.appVersion) async throws -> SelfUpdateRelease? {
        var request = URLRequest(url: MCConstants.latestReleaseAPIURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("MacNull/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw SelfUpdateError.invalidResponse
        }

        let payload = try JSONDecoder().decode(GitHubReleasePayload.self, from: data)
        if payload.draft == true || payload.prerelease == true {
            return nil
        }

        let remoteVersion = normalizeVersion(payload.tagName)
        guard isNewerVersion(remoteVersion, than: currentVersion) else {
            return nil
        }

        guard let dmgAsset = payload.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }),
              let dmgURL = URL(string: dmgAsset.browserDownloadUrl),
              let htmlURL = URL(string: payload.htmlUrl) else {
            throw SelfUpdateError.noDiskImageAsset
        }

        let checksumAsset = payload.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg.sha256") })
        let checksumURL = checksumAsset.flatMap { URL(string: $0.browserDownloadUrl) }

        return SelfUpdateRelease(
            version: remoteVersion,
            tagName: payload.tagName,
            releaseNotes: payload.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            htmlURL: htmlURL,
            dmgURL: dmgURL,
            checksumURL: checksumURL,
            dmgSize: dmgAsset.size
        )
    }

    static func downloadAndPrepareInstall(
        _ release: SelfUpdateRelease,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let fm = FileManager.default
        let stagingDir = fm.temporaryDirectory
            .appending(path: "MacNull-Update-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)

        let dmgPath = stagingDir.appending(path: "MacNull-\(release.version).dmg")
        try await downloadFile(from: release.dmgURL, to: dmgPath, expectedSize: release.dmgSize, onProgress: onProgress)

        if let checksumURL = release.checksumURL {
            try await verifyChecksum(of: dmgPath, against: checksumURL)
        }

        let mountPoint = try await mountDiskImage(at: dmgPath)
        defer {
            detachDiskImage(at: mountPoint)
        }

        let mountedApp = mountPoint.appending(path: "\(MCConstants.appName).app", directoryHint: .isDirectory)
        guard fm.fileExists(atPath: mountedApp.path(percentEncoded: false)) else {
            throw SelfUpdateError.appBundleNotFound
        }

        let verifyOutcome = await BoundedProcess.run(
            "/usr/bin/codesign",
            ["--verify", "--deep", "--strict", mountedApp.path(percentEncoded: false)],
            timeout: .seconds(30)
        )
        guard verifyOutcome.succeeded else {
            throw SelfUpdateError.signatureInvalid
        }

        let stagedApp = stagingDir.appending(path: "\(MCConstants.appName).app", directoryHint: .isDirectory)
        let copyOutcome = await BoundedProcess.run(
            "/usr/bin/ditto",
            [mountedApp.path(percentEncoded: false), stagedApp.path(percentEncoded: false)],
            timeout: .seconds(60)
        )
        guard copyOutcome.succeeded else {
            throw SelfUpdateError.copyFailed
        }

        try? fm.removeItem(at: dmgPath)
        return stagedApp
    }

    static func launchInstallerScript(stagedApp: URL) throws {
        let targetApp = targetInstallURL()
        let targetParent = targetApp.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: targetParent.path(percentEncoded: false)) else {
            throw SelfUpdateError.installLocationNotWritable(targetParent.path(percentEncoded: false))
        }

        let pid = ProcessInfo.processInfo.processIdentifier
        let stagedPath = shellQuote(stagedApp.path(percentEncoded: false))
        let targetPath = shellQuote(targetApp.path(percentEncoded: false))
        let backupPath = shellQuote(targetApp.path(percentEncoded: false) + ".previous")
        let stagingParent = shellQuote(stagedApp.deletingLastPathComponent().path(percentEncoded: false))

        let script = """
        PID=\(pid)
        while kill -0 "$PID" 2>/dev/null; do
            sleep 0.2
        done
        rm -rf \(backupPath)
        if [ -d \(targetPath) ]; then
            mv \(targetPath) \(backupPath) || exit 1
        fi
        if mv \(stagedPath) \(targetPath); then
            rm -rf \(backupPath) \(stagingParent)
            open -n \(targetPath)
        else
            if [ -d \(backupPath) ]; then
                mv \(backupPath) \(targetPath)
            fi
            exit 1
        fi
        """

        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", script]
        process.standardInput = nil
        process.standardOutput = nil
        process.standardError = nil
        try process.run()
    }

    static func isNewerVersion(_ candidate: String, than current: String) -> Bool {
        let lhs = parseVersionComponents(candidate)
        let rhs = parseVersionComponents(current)
        let count = max(lhs.count, rhs.count)
        for index in 0..<count {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            if left != right {
                return left > right
            }
        }
        return false
    }

    private static func normalizeVersion(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
    }

    private static func parseVersionComponents(_ version: String) -> [Int] {
        normalizeVersion(version)
            .split(separator: "-")
            .first?
            .split(separator: ".")
            .map { Int($0) ?? 0 } ?? []
    }

    private static func targetInstallURL() -> URL {
        let bundleURL = Bundle.main.bundleURL
        if bundleURL.pathExtension == "app" {
            let parent = bundleURL.deletingLastPathComponent()
            if FileManager.default.isWritableFile(atPath: parent.path(percentEncoded: false)) {
                return bundleURL
            }
        }
        return URL(filePath: "/Applications/\(MCConstants.appName).app", directoryHint: .isDirectory)
    }

    private static func downloadFile(
        from url: URL,
        to destination: URL,
        expectedSize: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        var request = URLRequest(url: url)
        request.setValue("MacNull/\(MCConstants.appVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 120

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw SelfUpdateError.invalidResponse
        }

        let totalBytes = response.expectedContentLength > 0 ? response.expectedContentLength : expectedSize
        FileManager.default.createFile(atPath: destination.path(percentEncoded: false), contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }

        var buffer = Data()
        buffer.reserveCapacity(65_536)
        var received: Int64 = 0
        var lastReported: Double = -1

        for try await byte in bytes {
            buffer.append(byte)
            if buffer.count >= 65_536 {
                try handle.write(contentsOf: buffer)
                received += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                if totalBytes > 0 {
                    let fraction = min(1.0, Double(received) / Double(totalBytes))
                    if fraction - lastReported >= 0.02 {
                        lastReported = fraction
                        onProgress(fraction)
                    }
                }
            }
        }

        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
            received += Int64(buffer.count)
        }
        onProgress(1.0)
    }

    private static func verifyChecksum(of fileURL: URL, against checksumURL: URL) async throws {
        var request = URLRequest(url: checksumURL)
        request.setValue("MacNull/\(MCConstants.appVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let text = String(data: data, encoding: .utf8),
              let expectedHex = text.split(whereSeparator: { $0.isWhitespace }).first?.lowercased(),
              expectedHex.count == 64 else {
            throw SelfUpdateError.checksumMismatch
        }

        let fileData = try Data(contentsOf: fileURL, options: .mappedIfSafe)
        let digest = SHA256.hash(data: fileData)
        let actualHex = digest.map { String(format: "%02x", $0) }.joined()
        guard actualHex == expectedHex else {
            throw SelfUpdateError.checksumMismatch
        }
    }

    private static func mountDiskImage(at dmgURL: URL) async throws -> URL {
        let outcome = await BoundedProcess.run(
            "/usr/bin/hdiutil",
            ["attach", "-nobrowse", "-readonly", "-plist", dmgURL.path(percentEncoded: false)],
            timeout: .seconds(45)
        )
        guard outcome.succeeded,
              let plistData = outcome.stdoutText.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            throw SelfUpdateError.mountFailed
        }

        for entity in entities {
            if let mountPath = entity["mount-point"] as? String, !mountPath.isEmpty {
                return URL(filePath: mountPath, directoryHint: .isDirectory)
            }
        }
        throw SelfUpdateError.mountFailed
    }

    private static func detachDiskImage(at mountPoint: URL) {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = ["detach", "-force", mountPoint.path(percentEncoded: false)]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try? process.run()
        process.waitUntilExit()
    }

    private static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
