import Foundation
import Observation
import MacCleanKit

@MainActor @Observable
public final class ScanCoordinator {
    public enum ScanState: Sendable {
        case idle
        case scanning(progress: Double, currentModule: String, phase: String, filesScanned: Int, sizeFound: UInt64)
        case completed(results: [ModuleScanResult])
        case failed(Error)
    }

    public private(set) var state: ScanState = .idle
    public private(set) var filesScanned: Int = 0
    public private(set) var totalSizeFound: UInt64 = 0
    public private(set) var completedResults: [ModuleScanResult] = []

    @ObservationIgnored private var scanTask: Task<Void, Never>?
    private var modules: [ScanModule] = []

    public init() {}

    public func registerModules(_ newModules: [ScanModule]) {
        modules.append(contentsOf: newModules)
    }

    public func scanSmart(mode: SmartScanMode, onStateChange: (@MainActor (ScanState) -> Void)? = nil) {
        let targets: [ScanModule]
        switch mode {
        case .safe:
            targets = modules.filter { $0.includedInSmartScan && !$0.deepCleanOnly }
        case .deep:
            targets = modules.filter { $0.includedInSmartScan }
        }
        scanModules(targets, onStateChange: onStateChange)
    }

    public func cancel() {
        scanTask?.cancel()
        scanTask = nil
        filesScanned = 0
        totalSizeFound = 0
        completedResults = []
        state = .idle
    }

    private func scanModules(
        _ modulesToScan: [ScanModule],
        onStateChange: (@MainActor (ScanState) -> Void)? = nil
    ) {
        scanTask?.cancel()

        filesScanned = 0
        totalSizeFound = 0
        completedResults = []

        scanTask = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }

            let totalModules = modulesToScan.count
            guard totalModules > 0 else {
                await self.completeScan(results: [], onStateChange: onStateChange)
                return
            }

            if let first = modulesToScan.first {
                await self.updateProgress(
                    progress: 0,
                    currentModule: first.name,
                    phase: first.name,
                    files: 0,
                    size: 0,
                    onStateChange: onStateChange
                )
            }

            var rawByIndex: [(module: ScanModule, results: [ScanResult], duration: TimeInterval)?] =
                Array(repeating: nil, count: totalModules)
            var completedCount = 0

            await withTaskGroup(of: (index: Int, module: ScanModule, results: [ScanResult], duration: TimeInterval).self) { group in
                let maxConcurrency = min(3, totalModules)
                var nextIndex = 0

                func enqueueNext() {
                    guard nextIndex < totalModules, !Task.isCancelled else { return }
                    let index = nextIndex
                    let module = modulesToScan[index]
                    nextIndex += 1
                    group.addTask {
                        let start = Date()
                        let rawResults = await module.scan(onProgress: nil)
                        let duration = Date().timeIntervalSince(start)
                        return (index, module, rawResults, duration)
                    }
                }

                for _ in 0..<maxConcurrency {
                    enqueueNext()
                }

                for await outcome in group {
                    if Task.isCancelled { break }
                    rawByIndex[outcome.index] = (outcome.module, outcome.results, outcome.duration)
                    completedCount += 1
                    let previewResult = ModuleScanResult(
                        moduleID: outcome.module.id,
                        moduleName: outcome.module.name,
                        categories: outcome.results,
                        scanDuration: outcome.duration
                    )
                    let progress = Double(completedCount) / Double(totalModules)
                    await self.recordModuleCompleted(
                        result: previewResult,
                        progress: progress,
                        onStateChange: onStateChange
                    )
                    enqueueNext()
                }
            }

            guard !Task.isCancelled else { return }

            var claims = ScanPathClaims()
            var finalResults: [ModuleScanResult] = []
            finalResults.reserveCapacity(totalModules)
            for entry in rawByIndex.compactMap({ $0 }) {
                finalResults.append(ModuleScanResult(
                    moduleID: entry.module.id,
                    moduleName: entry.module.name,
                    categories: claims.claim(entry.results),
                    scanDuration: entry.duration
                ))
            }

            await self.completeScan(results: finalResults, onStateChange: onStateChange)
        }
    }

    @MainActor
    private func updateProgress(
        progress: Double,
        currentModule: String,
        phase: String,
        files: Int,
        size: UInt64,
        onStateChange: (@MainActor (ScanState) -> Void)?
    ) {
        self.state = .scanning(
            progress: progress,
            currentModule: currentModule,
            phase: phase,
            filesScanned: files,
            sizeFound: size
        )
        onStateChange?(self.state)
    }

    @MainActor
    private func recordModuleCompleted(
        result: ModuleScanResult,
        progress: Double,
        onStateChange: (@MainActor (ScanState) -> Void)?
    ) {
        self.completedResults.append(result)
        self.filesScanned += result.totalFileCount
        self.totalSizeFound += result.totalSize
        self.state = .scanning(
            progress: progress,
            currentModule: result.moduleName,
            phase: result.moduleName,
            filesScanned: self.filesScanned,
            sizeFound: self.totalSizeFound
        )
        onStateChange?(self.state)
    }

    @MainActor
    private func completeScan(
        results: [ModuleScanResult],
        onStateChange: (@MainActor (ScanState) -> Void)?
    ) {
        self.state = .completed(results: results)
        onStateChange?(self.state)
    }
}
