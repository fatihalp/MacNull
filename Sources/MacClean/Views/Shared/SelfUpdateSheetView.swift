import SwiftUI
import MacCleanKit

struct SelfUpdateSheetView: View {
    let controller: SelfUpdateController

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xLarge) {
            HStack(spacing: Spacing.large) {
                ZStack {
                    RoundedRectangle(cornerRadius: CornerRadius.large, style: .continuous)
                        .fill(Color(nsColor: .systemBlue).opacity(0.14))
                        .frame(width: 52, height: 52)
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Color(nsColor: .systemBlue))
                }

                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(headerTitle)
                        .font(.title2.weight(.bold))
                    Text("Current version: v\(MCConstants.appVersion)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            if let release = controller.availableRelease, !release.releaseNotes.isEmpty {
                ScrollView {
                    Text(release.releaseNotes)
                        .font(.callout)
                        .foregroundStyle(.primary.opacity(0.9))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(Spacing.medium)
                }
                .frame(height: 170)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }

            statusSection

            HStack(spacing: Spacing.medium) {
                Button("Download Manually") {
                    controller.openReleasePage()
                }
                .buttonStyle(.bordered)
                .disabled(isInstalling)

                Spacer()

                Button("Later") {
                    controller.dismissUpdateSheet()
                }
                .buttonStyle(.bordered)
                .disabled(isInstalling)

                if controller.availableRelease != nil {
                    Button("Install & Relaunch") {
                        controller.installAvailableUpdate()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(nsColor: .systemBlue))
                    .disabled(controller.isBusy)
                }
            }
        }
        .padding(Spacing.xxLarge)
        .frame(width: 470)
    }

    private var headerTitle: String {
        if let release = controller.availableRelease {
            return "\(MCConstants.appName) v\(release.version) is Available"
        }
        return "\(MCConstants.appName) Update"
    }

    private var isInstalling: Bool {
        if case .installing = controller.status { return true }
        return false
    }

    @ViewBuilder
    private var statusSection: some View {
        switch controller.status {
        case .downloading(let release, let progress):
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack {
                    Text("Downloading v\(release.version)...")
                        .font(.callout.weight(.medium))
                    Spacer()
                    Text("\(Int(progress * 100))%")
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
            }
        case .installing(let release):
            HStack(spacing: Spacing.medium) {
                ProgressView()
                    .controlSize(.small)
                Text("Installing v\(release.version) and relaunching...")
                    .font(.callout.weight(.medium))
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.orange)
        default:
            EmptyView()
        }
    }
}
