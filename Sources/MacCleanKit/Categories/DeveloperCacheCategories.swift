import Foundation

public struct PackageManagerCachesCategory: JunkCategory {
    public init() {}
    public let scanCategory = ScanCategory.packageManagerCaches
    public var targets: [ScanTarget] {
        [
            MCConstants.npmCacache,
            MCConstants.npxCache,
            MCConstants.npmLogs,
            MCConstants.yarnCache,
            MCConstants.pnpmStore,
            MCConstants.bunCache,
            MCConstants.cargoRegistryCache,
            MCConstants.cargoRegistrySrc,
            MCConstants.cargoGit,
            MCConstants.rustupDownloads,
            MCConstants.rustupTmp,
            MCConstants.pubCache,
            MCConstants.dartServer,
            MCConstants.gradleCaches,
            MCConstants.gradleDaemon,
            MCConstants.gradleWrapperDists,
            MCConstants.gradleTmp,
            MCConstants.homebrewCache,
            MCConstants.pipCache,
            MCConstants.poetryCache,
            MCConstants.uvCache,
            MCConstants.uvXDGCache,
            MCConstants.pnpmCache,
            MCConstants.pnpmXDGCache,
            MCConstants.ruffCache,
            MCConstants.cocoapodsCache,
            MCConstants.composerCache,
            MCConstants.composerHomeCache,
            MCConstants.swiftpmCache,
            MCConstants.goBuildCache,
            MCConstants.electronDownloadCache,
            MCConstants.nodeGypCache,
            MCConstants.playwrightCache,
            MCConstants.cypressCache,
            MCConstants.dockerInstaller,
            MCConstants.puppeteerCache,
            MCConstants.platformioCache,
            MCConstants.arduinoStaging,
            MCConstants.androidCache,
            MCConstants.vcpkgCache,
            MCConstants.vcpkgDownloads,
            MCConstants.vcpkgBuildtrees,
            MCConstants.vcpkgPackages,
            MCConstants.turboHomeCache,
        ].map { ScanTarget(path: $0, recursive: false) }
    }
}

public struct IDECachesCategory: JunkCategory {
    public init() {}
    public let scanCategory = ScanCategory.ideCaches
    public var targets: [ScanTarget] {
        (MCConstants.cursorCaches
            + MCConstants.vscodeCaches
            + MCConstants.vscodiumCaches
            + MCConstants.windsurfCaches
            + [MCConstants.zedCache, MCConstants.phpactorCache])
            .map { ScanTarget(path: $0, recursive: false) }
    }
}

public struct AIToolCachesCategory: JunkCategory {
    public init() {}
    public let scanCategory = ScanCategory.aiToolCaches
    public var targets: [ScanTarget] {
        (MCConstants.antigravityCaches
            + MCConstants.claudeCaches
            + MCConstants.codexCaches
            + [
                MCConstants.huggingfaceCache,
                MCConstants.opencodeCache,
                MCConstants.copilotSdkCache,
                MCConstants.copilotCache,
            ])
            .map { ScanTarget(path: $0, recursive: false) }
    }
}

public struct AppCachesCategory: JunkCategory {
    public init() {}
    public let scanCategory = ScanCategory.appCaches
    public var targets: [ScanTarget] {
        (MCConstants.whatsAppCaches
            + MCConstants.chromeAppCaches
            + MCConstants.braveAppCaches
            + MCConstants.desktopAppCaches)
            .map { ScanTarget(path: $0, recursive: false) }
    }
}
