import SwiftUI
import AppKit
import MacCleanKit

struct OnboardingWelcomeStep: View {
    let onStart: () -> Void

    var body: some View {
        VStack(spacing: Spacing.section) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 128, height: 128)
            VStack(spacing: Spacing.xSmall) {
                Text("Welcome to")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(MCConstants.appName)
                    .font(.largeTitle.weight(.semibold))
            }
            Text("Free up space safely. Caches and temp files are removed directly; your files stay safe in the Trash.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            OnboardingPrimaryButton(title: "Get started", systemImage: "arrow.right", action: onStart)
        }
    }
}

struct OnboardingScanStep: View {
    let scan: SmartScanController

    var body: some View {
        VStack(spacing: Spacing.xLarge) {
            Text("Running your first scan...")
                .font(.title.weight(.semibold))
            ProgressView(value: progress)
                .frame(maxWidth: 420)
            ScrollView {
                VStack(spacing: Spacing.small) {
                    ForEach(scan.completedModules.filter { $0.size > 0 }) { module in
                        HStack(spacing: Spacing.medium) {
                            Image(systemName: module.icon)
                                .frame(width: 22)
                                .foregroundStyle(.secondary)
                            Text(module.name)
                                .font(.body.weight(.medium))
                            Spacer()
                            Text(FileSizeFormatter.format(module.size))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .padding(.horizontal, Spacing.large)
                        .padding(.vertical, Spacing.medium)
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: CornerRadius.medium))
                        .transition(.opacity.combined(with: .offset(y: 6)))
                    }
                }
                .animation(.easeOut(duration: 0.25), value: scan.completedModules.count)
            }
            .frame(maxWidth: 420, maxHeight: 280)
        }
    }

    private var progress: Double {
        if case .scanning(_, let progress, _, _) = scan.scanState { return progress }
        return 1
    }
}

struct OnboardingResultsStep: View {
    let bytes: UInt64
    let breakdown: [(name: String, bytes: UInt64)]
    let onClean: () -> Void
    let onReview: () -> Void

    var body: some View {
        VStack(spacing: Spacing.section) {
            VStack(spacing: Spacing.xSmall) {
                Text(FileSizeFormatter.format(bytes))
                    .font(.system(size: SymbolSize.hero, weight: .semibold))
                Text("safe to clean on your Mac")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: Spacing.small) {
                ForEach(breakdown, id: \.name) { row in
                    HStack {
                        Text(row.name)
                        Spacer()
                        Text(FileSizeFormatter.format(row.bytes)).monospacedDigit()
                    }
                    .font(.body)
                    .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 300)
            VStack(spacing: Spacing.medium) {
                OnboardingPrimaryButton(
                    title: "Clean \(FileSizeFormatter.format(bytes))",
                    systemImage: "sparkles",
                    action: onClean
                )
                Button("Review everything first", action: onReview)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
        }
    }
}

struct OnboardingProgressStep: View {
    let title: String

    var body: some View {
        VStack(spacing: Spacing.large) {
            ProgressView().controlSize(.large)
            Text(title)
                .font(.title2.weight(.medium))
        }
    }
}

struct OnboardingCleanedStep: View {
    let bytes: UInt64
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: Spacing.xLarge) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: SymbolSize.hero))
                .foregroundStyle(.green)
            Text("\(FileSizeFormatter.format(bytes)) cleaned")
                .font(.title.weight(.semibold))
            Text("Caches and temporary files were removed directly. Any user files stay in the Trash until you empty it.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
            OnboardingPrimaryButton(title: "Continue", systemImage: nil, action: onContinue)
        }
    }
}

struct OnboardingFullDiskAccessStep: View {
    let onAllow: () -> Void
    let onSkip: () -> Void

    var body: some View {
        VStack(spacing: Spacing.xxLarge) {
            VStack(spacing: Spacing.small) {
                Text("Want \(MCConstants.appName) to look deeper?")
                    .font(.title.weight(.semibold))
                Text("Some clutter hides in folders macOS keeps locked.")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: Spacing.medium) {
                promise("eye", "Only cleans when you say")
                promise("icloud.slash", "Nothing leaves your Mac")
                promise("trash", "User files stay safe in the Trash")
            }
            Text("macOS calls this Full Disk Access. Turn it off anytime in System Settings.")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
            VStack(spacing: Spacing.medium) {
                OnboardingPrimaryButton(title: "Let \(MCConstants.appName) in", systemImage: "arrow.up.right", action: onAllow)
                Button("Not now", action: onSkip)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
        }
    }

    private func promise(_ icon: String, _ text: String) -> some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: icon)
                .frame(width: 20)
                .foregroundStyle(.secondary)
            Text(text).font(.body)
        }
    }
}

struct OnboardingPrimaryButton: View {
    let title: String
    let systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.small) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.title3.weight(.semibold))
            .frame(minWidth: 220)
            .padding(.vertical, Spacing.xSmall)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}
