import Foundation
import MacCleanKit

public struct DockerEngineClient: Sendable {
    private static let probeTimeout: Duration = .seconds(30)
    private static let reclaimTimeout: Duration = .seconds(600)

    public init() {}

    public static func executablePath() -> String? {
        MaintenanceTask.resolveDockerPath(existing: { FileManager.default.isExecutableFile(atPath: $0) })
    }

    public func reclaimableFindings() async -> [DockerReclaimFinding] {
        guard let docker = Self.executablePath() else { return [] }
        async let summaryTask = BoundedProcess.run(docker, DockerSystemDFParser.arguments, timeout: Self.probeTimeout)
        async let verboseTask = BoundedProcess.run(docker, DockerReclaimInventory.verboseArguments, timeout: Self.probeTimeout)
        let (summary, verbose) = await (summaryTask, verboseTask)
        guard summary.succeeded else { return [] }
        return DockerReclaimInventory.findings(
            summary: DockerSystemDFParser.parse(summary.stdoutText),
            verbose: verbose.succeeded ? verbose.stdoutData : Data()
        )
    }

    public func reclaim(_ items: [FileItem]) async -> CleaningEngine.CleanResult {
        let jobs = items
            .compactMap { item in DockerReclaimTarget(virtualURL: item.url).map { (target: $0, item: item) } }
            .sorted { $0.target.executionOrder < $1.target.executionOrder }
        guard !jobs.isEmpty else { return .empty }
        guard let docker = Self.executablePath() else {
            return CleaningEngine.CleanResult(
                errors: jobs.map { CleaningEngine.CleanError(path: $0.target.label, error: "Docker command-line tool not found") },
                skippedCount: jobs.count
            )
        }

        var result = CleaningEngine.CleanResult()
        var logLines: [String] = []
        for job in jobs {
            if Task.isCancelled { break }
            let timestamp = Date().formatted(.iso8601)
            guard let arguments = job.target.arguments else {
                result.skippedCount += 1
                result.errors.append(CleaningEngine.CleanError(path: job.target.label, error: "Invalid Docker object name"))
                continue
            }
            let outcome = await BoundedProcess.run(docker, arguments, timeout: Self.reclaimTimeout)
            let command = (["docker"] + arguments).joined(separator: " ")
            guard outcome.succeeded else {
                let detail = outcome.failureDetail.isEmpty ? "Docker did not finish the command" : outcome.failureDetail
                result.errors.append(CleaningEngine.CleanError(path: job.target.label, error: detail))
                logLines.append("\(timestamp) [ERROR] \(command) - \(detail)\n")
                continue
            }
            let freed = DockerSizeParser.reclaimedBytes(fromPruneOutput: outcome.stdoutText) ?? job.item.size
            result.removedCount += 1
            result.freedBytes += freed
            result.removedURLs.insert(job.item.url)
            logLines.append("\(timestamp) [DOCKER] \(command) (\(FileSizeFormatter.format(freed)))\n")
        }
        OperationLog.append(logLines)
        return result
    }
}
