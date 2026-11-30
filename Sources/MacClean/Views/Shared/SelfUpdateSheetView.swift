import SwiftUI
import MacCleanKit

struct SelfUpdateSheetView: View {
    let controller: SelfUpdateController

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(nsColor: .systemBlue).opacity(0.14))
                        .frame(width: 52, height: 52)
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(Color(nsColor: .systemBlue))
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(headerTitle)
                        .font(.system(size: 17, weight: .bold))
                    Text("Current version: v\(MCConstants.appVersion)")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            if let release = controller.availableRelease, !release.releaseNotes.isEmpty {
                ScrollView {
                    Text(release.releaseNotes)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.primary.opacity(0.9))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(12)
                }
                .frame(height: 170)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }

            statusSection

            HStack(spacing: 10) {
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
        .padding(22)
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
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Downloading v\(release.version)...")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text("\(Int(progress * 100))%")
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
            }
        case .installing(let release):
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Installing v\(release.version) and relaunching...")
                    .font(.system(size: 12, weight: .medium))
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.orange)
        default:
            EmptyView()
        }
    }
}
