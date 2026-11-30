import Foundation
import Observation
import AppKit
import MacCleanKit

@MainActor @Observable
final class SelfUpdateController {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(SelfUpdateRelease)
        case downloading(SelfUpdateRelease, Double)
        case installing(SelfUpdateRelease)
        case failed(String)
    }

    private(set) var status: Status = .idle
    private(set) var availableRelease: SelfUpdateRelease?
    var isUpdateSheetPresented = false

    @ObservationIgnored private var monitorTask: Task<Void, Never>?
    @ObservationIgnored private var checkTask: Task<Void, Never>?
    @ObservationIgnored private var installTask: Task<Void, Never>?
    @ObservationIgnored private var dismissedVersion: String?
    @ObservationIgnored private static let pollIntervalSeconds: UInt64 = 6 * 3600

    var isBusy: Bool {
        switch status {
        case .checking, .downloading, .installing:
            true
        default:
            false
        }
    }

    var hasUpdateAvailable: Bool {
        availableRelease != nil
    }

    func startMonitoring() {
        guard monitorTask == nil else { return }
        monitorTask = Task { [weak self] in
            guard let self else { return }
            await self.performCheck(userInitiated: false)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.pollIntervalSeconds))
                if Task.isCancelled { break }
                await self.performCheck(userInitiated: false)
            }
        }
    }

    func checkManually() {
        checkTask?.cancel()
        checkTask = Task { [weak self] in
            await self?.performCheck(userInitiated: true)
        }
    }

    func dismissUpdateSheet() {
        if let release = availableRelease {
            dismissedVersion = release.version
        }
        isUpdateSheetPresented = false
    }

    func openReleasePage() {
        let url = availableRelease?.htmlURL ?? MCConstants.releasesURL
        WorkspaceActions.open(url)
    }

    func installAvailableUpdate() {
        guard let release = availableRelease, !isBusy else { return }
        installTask?.cancel()
        status = .downloading(release, 0)

        installTask = Task { [weak self] in
            guard let self else { return }
            do {
                let stagedApp = try await SelfUpdateService.downloadAndPrepareInstall(release) { [weak self] progress in
                    Task { @MainActor in
                        guard let self else { return }
                        if case .downloading(let current, _) = self.status {
                            self.status = .downloading(current, progress)
                        }
                    }
                }
                guard !Task.isCancelled else { return }
                self.status = .installing(release)
                try SelfUpdateService.launchInstallerScript(stagedApp: stagedApp)
                NSApp.terminate(nil)
            } catch {
                self.status = .failed(error.localizedDescription)
            }
        }
    }

    private func performCheck(userInitiated: Bool) async {
        if case .downloading = status { return }
        if case .installing = status { return }

        if userInitiated {
            status = .checking
        }

        do {
            if let release = try await SelfUpdateService.fetchLatestRelease() {
                availableRelease = release
                status = .available(release)
                if userInitiated || dismissedVersion != release.version {
                    isUpdateSheetPresented = true
                }
            } else {
                availableRelease = nil
                status = .upToDate
            }
        } catch {
            if userInitiated {
                status = .failed(error.localizedDescription)
            }
        }
    }
}
