import SwiftUI
import AppKit
import MacCleanKit

struct SmartScanView: View {
    private var controller: SmartScanController { appState.smartScanController }
    @Environment(AppState.self) private var appState
    @State private var showCleanConfirm: Bool = false

    var body: some View {
        Group {
            switch controller.scanState {
            case .idle:
                idleView
            case .scanning(let phase, let progress, let filesFound, let sizeFound):
                scanningView(phase: phase, progress: progress, filesFound: filesFound, sizeFound: sizeFound)
            case .results(_, _, _, let totalSize, _):
                resultsView(totalSize: totalSize)
            case .empty:
                emptyView
            case .cleaning(let progress):
                cleaningView(progress: progress)
            case .done(let freedSize, let breakdown, let issueCount):
                doneView(freedSize: freedSize, breakdown: breakdown, issueCount: issueCount)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .respondsToModuleShortcuts(
            onScan: { controller.startScan() },
            onClean: { showCleanConfirm = true },
            canScan: {
                switch controller.scanState {
                case .idle, .empty, .done, .results: true
                case .scanning, .cleaning: false
                }
            }(),
            canClean: {
                if case .results = controller.scanState { return (controller.review?.selectedCount ?? 0) > 0 }
                return false
            }()
        )
    }

    private var idleView: some View {
        HomeDashboardView(onStartScan: { mode in
            controller.startScan(mode: mode)
        })
    }

    private func scanningView(phase: String, progress: Double, filesFound: Int, sizeFound: UInt64) -> some View {
        let activeModules = SmartScanModules.modules(for: controller.scanMode)
        let isPreparing = progress >= 1.0 || phase == "Preparing results..."

        return ScrollView {
            VStack(spacing: Spacing.xLarge) {

                VStack(spacing: Spacing.small) {
                    HStack(spacing: Spacing.small) {
                        Image(systemName: controller.scanMode.icon)
                        Text(controller.scanMode.title)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(controller.scanMode == .deep ? Color(nsColor: .systemOrange) : Color(nsColor: .systemIndigo))
                    .padding(.horizontal, Spacing.medium)
                    .padding(.vertical, 3.5)
                    .background((controller.scanMode == .deep ? Color(nsColor: .systemOrange) : Color(nsColor: .systemIndigo)).opacity(0.12))
                    .clipShape(Capsule())

                    Text(isPreparing ? "Preparing Review..." : "Scanning your Mac...")
                        .font(.system(.title, design: .rounded).weight(.bold))
                        .foregroundStyle(.primary)

                    if isPreparing {
                        HStack(spacing: Spacing.small) {
                            ProgressView().controlSize(.mini)
                            Text("Analyzing findings for \(filesFound.formatted()) items...")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        HStack(spacing: Spacing.small) {
                            let cleanPhase = phase.replacingOccurrences(of: "...", with: "")
                            Text(cleanPhase.isEmpty ? "Checking system files..." : "\("Scanning") \(cleanPhase)...")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.top, Spacing.xSmall)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                            .frame(height: 8)

                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: controller.scanMode == .deep
                                        ? [Color.orange, Color.red.opacity(0.85)]
                                        : [Color(nsColor: .systemBlue), Color(nsColor: .systemIndigo)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(0, min(geo.size.width, geo.size.width * progress)), height: 8)
                            .animation(.smooth(duration: 0.3), value: progress)
                    }
                }
                .frame(height: 8)

                HStack(spacing: Spacing.medium) {
                    statCard(
                        title: "Progress",
                        value: isPreparing ? "100%" : "\(Int(progress * 100))%",
                        icon: "gauge.with.dots.needle.50percent",
                        color: Color(nsColor: .systemBlue)
                    )

                    statCard(
                        title: "Files Found",
                        value: filesFound.formatted(),
                        icon: "doc.on.doc.fill",
                        color: Color(nsColor: .systemPurple)
                    )

                    statCard(
                        title: "Size Found",
                        value: FileSizeFormatter.format(sizeFound),
                        icon: "arrow.down.circle.fill",
                        color: Color(nsColor: .systemGreen)
                    )
                }

                VStack(spacing: 0) {
                    HStack {
                        Label("Scan Areas", systemImage: "checklist")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(controller.completedModules.count) / \(activeModules.count)")
                            .font(.system(.subheadline, design: .rounded).weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, Spacing.large)
                    .padding(.vertical, Spacing.medium)

                    Divider()

                    VStack(spacing: Spacing.hairline) {
                        ForEach(Array(activeModules.enumerated()), id: \.offset) { index, module in
                            moduleRow(module: module, currentPhase: phase)
                            if index < activeModules.count - 1 {
                                Divider()
                                    .padding(.leading, 42)
                            }
                        }
                    }
                    .padding(.vertical, Spacing.small)
                }
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: CornerRadius.large, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.25), lineWidth: 0.5)
                )
                .shadow(color: Color.black.opacity(0.02), radius: 6, x: 0, y: 2)

                if !isPreparing {
                    Button(role: .cancel) {
                        controller.cancelScan()
                    } label: {
                        HStack(spacing: Spacing.small) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.callout)
                            Text("Stop Scan")
                                .font(.body.weight(.medium))
                        }
                        .frame(minWidth: 130, minHeight: 32)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .keyboardShortcut(.cancelAction)
                    .padding(.top, Spacing.xSmall)
                } else {
                    HStack(spacing: Spacing.small) {
                        ProgressView().controlSize(.small)
                        Text("Loading review...")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(height: 32)
                    .padding(.top, Spacing.xSmall)
                }
            }
            .frame(maxWidth: 720)
            .padding(.horizontal, Spacing.section)
            .padding(.top, Spacing.large)
            .padding(.bottom, Spacing.section)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func statCard(title: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: Spacing.medium) {
            ZStack {
                RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                    .fill(color.opacity(0.12))
                    .frame(width: 32, height: 32)
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(color)
            }

            VStack(alignment: .leading, spacing: Spacing.hairline) {
                Text(value)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
                    .animation(.smooth(duration: 0.2), value: value)
                    .lineLimit(1)

                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.large)
        .padding(.vertical, Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.2), lineWidth: 0.5)
        )
    }

    private func moduleRow(module: SmartScanModuleInfo, currentPhase: String) -> some View {
        let completed = controller.completedModules.contains { $0.name == module.name }
        let isActive = (controller.currentModuleName == module.name || currentPhase == module.name || currentPhase.hasPrefix(module.name)) && !completed
        let completedInfo = controller.completedModules.first { $0.name == module.name }

        return HStack(spacing: Spacing.medium) {
            ZStack {
                if isActive {
                    ProgressView()
                        .controlSize(.small)
                } else if completed {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color(nsColor: .systemGreen))
                } else {
                    Image(systemName: "circle")
                        .font(.title2)
                        .foregroundStyle(Color.secondary.opacity(0.25))
                }
            }
            .frame(width: 20)

            Image(systemName: module.icon)
                .font(.title3)
                .foregroundStyle(isActive ? Color.primary : Color.secondary.opacity(completed ? 0.8 : 0.4))
                .frame(width: 20)

            Text(module.name)
                .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? Color.primary : (completed ? Color.primary : Color.secondary))

            Spacer()

            if let info = completedInfo, info.fileCount > 0 {
                HStack(spacing: Spacing.small) {
                    Text("\(info.fileCount) items")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(FileSizeFormatter.format(info.size))
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundStyle(.primary)
                }
            } else if completedInfo != nil {
                Text("Clean")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color(nsColor: .systemGreen))
            } else if isActive {
                Text("Scanning...")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color(nsColor: .systemBlue))
            }

            Text(module.group)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Spacing.small)
                .padding(.vertical, 2.5)
                .background(Color.primary.opacity(0.06))
                .clipShape(Capsule())
        }
        .padding(.horizontal, Spacing.large)
        .padding(.vertical, Spacing.small)
        .background(isActive ? Color.accentColor.opacity(0.08) : Color.clear)
    }

    @ViewBuilder
    private func resultsView(totalSize: UInt64) -> some View {
        let selectedCount = controller.review?.selectedCount ?? 0
        let isDeepClean = controller.review?.scanMode == .deep
        Group {
            if controller.showingReview, let review = controller.review {
                ReviewBrowserView(
                    data: review.data,
                    selection: review,
                    initialSectionID: controller.reviewSectionID,
                    onDone: { controller.showingReview = false },
                    onReset: { controller.resetScan() },
                    onClean: { showCleanConfirm = true }
                )
            } else {
                resultsSummary(totalSize: totalSize)
            }
        }
        .alert(isDeepClean ? "Continue with Deep Clean?" : "Clean \(selectedCount) item\(selectedCount == 1 ? "" : "s")?", isPresented: $showCleanConfirm) {
            Button("Cancel", role: .cancel) { }
            Button(isDeepClean ? "Deep Clean" : "Clean", role: .destructive) {
                controller.runCleanup(deepCleanConfirmed: isDeepClean)
            }
        } message: {
            Text(controller.cleanupWarning)
        }
    }

    private func resultsSummary(totalSize: UInt64) -> some View {
        let selectedCount = controller.review?.selectedCount ?? 0
        let selectedSize = controller.review?.selectedSize ?? 0
        return VStack(spacing: Spacing.large) {

            HStack(spacing: Spacing.medium) {
                Button {
                    controller.resetScan()
                } label: {
                    HStack(spacing: Spacing.xSmall) {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                        Text("Dashboard")
                            .font(.body.weight(.medium))
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color(nsColor: .systemBlue))
                .help("Return to Home Dashboard")

                Spacer()

                Button {
                    controller.startScan()
                } label: {
                    HStack(spacing: Spacing.xSmall) {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                        Text("Rescan")
                            .font(.callout.weight(.medium))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Run scan again")
            }
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.top, Spacing.large)

            SizeDisplay(size: totalSize, label: "of junk found")
                .foregroundStyle(.primary)
                .padding(.top, Spacing.xSmall)

            HStack(spacing: Spacing.small) {
                Image(systemName: controller.scanMode.icon)
                    .foregroundStyle(controller.scanMode == .deep ? Color(nsColor: .systemOrange) : Color(nsColor: .systemIndigo))
                Text(
                    controller.scanMode == .deep
                    ? "Deep Clean Active - Project build outputs & developer caches auto-selected for maximum space recovery."
                    : "Safe Clean Active - Only safe system caches selected. Code & project builds preserved."
                )
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, Spacing.medium)
            .padding(.vertical, Spacing.xSmall)
            .background((controller.scanMode == .deep ? Color(nsColor: .systemOrange) : Color(nsColor: .systemIndigo)).opacity(0.1))
            .clipShape(Capsule())

            HStack(spacing: Spacing.xxLarge) {
                if case .results(let cleanup, _, _, _, _) = controller.scanState {
                    resultPill(icon: "trash.circle.fill", label: "Cleanup", value: FileSizeFormatter.format(cleanup))
                }
                if case .results(_, _, let perf, _, _) = controller.scanState {
                    resultPill(icon: "gauge.with.dots.needle.67percent", label: "Speed", value: "\(perf) items")
                }
            }

            if let review = controller.review {
                HStack(spacing: Spacing.small) {
                    Button("Select All") {
                        review.applyToAll(.all)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Smart") {
                        review.applyToAll(.smart)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Deselect All") {
                        review.applyToAll(.none)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 200, maximum: 250), spacing: Spacing.large)],
                        spacing: Spacing.large
                    ) {
                        ForEach(review.data.sections) { section in
                            sectionCard(section, selection: review)
                        }
                    }
                    .padding(.horizontal, Spacing.xxLarge)
                    .padding(.vertical, Spacing.xSmall)
                }
                .frame(maxWidth: 820, maxHeight: .infinity)
            } else {
                Spacer()
            }

            HStack(spacing: Spacing.medium) {
                Button {
                    controller.resetScan()
                } label: {
                    HStack(spacing: Spacing.xSmall) {
                        Image(systemName: "house.fill")
                            .font(.subheadline)
                        Text("Dashboard")
                            .font(.callout.weight(.medium))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .help("Return to Home Dashboard")

                Button {
                    controller.startScan()
                } label: {
                    HStack(spacing: Spacing.xSmall) {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                        Text("Rescan")
                            .font(.callout.weight(.medium))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .help("Run scan again")

                Spacer()

                Text("\(selectedCount.formatted()) \(selectedCount == 1 ? "item selected" : "items selected") - \(FileSizeFormatter.format(selectedSize))")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    controller.reviewSectionID = nil
                    controller.showingReview = true
                } label: {
                    Label("Review Details", systemImage: "list.bullet.rectangle")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(controller.review == nil)

                Button { showCleanConfirm = true } label: {
                    Text("Clean - \(FileSizeFormatter.format(selectedSize))")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(nsColor: .systemBlue))
                .controlSize(.large)
                .disabled(selectedCount == 0)
            }
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.bottom, Spacing.xxLarge)
        }
        .padding(.horizontal, Spacing.xLarge)
    }

    private func sectionCard(_ section: ReviewSection, selection: ReviewSelection) -> some View {
        let selected = selection.selectedSize(ofSection: section)
        return VStack(alignment: .leading, spacing: Spacing.small) {
            HStack {
                ReviewCheckbox(state: selection.state(ofSection: section)) {
                    selection.toggleSection(section)
                }
                Image(systemName: ReviewSectionInfo.icon(for: section.id))
                    .font(.title2)
                    .foregroundStyle(Color(nsColor: .systemBlue))
                Spacer()
                Button {
                    controller.reviewSectionID = section.id
                    controller.showingReview = true
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Button {
                controller.reviewSectionID = section.id
                controller.showingReview = true
            } label: {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(section.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(FileSizeFormatter.format(section.size))
                        .font(.system(.title, design: .rounded).weight(.bold))
                        .foregroundStyle(.primary)
                    Text("\(FileSizeFormatter.format(selected)) selected")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(Spacing.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Surface.subtle, in: RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        )
        .help("Review Details")
    }

    private var emptyView: some View {
        VStack(spacing: Spacing.xLarge) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: SymbolSize.hero))
                .foregroundStyle(.primary.opacity(0.9))
            Text("Your Mac is clean!")
                .font(.title.weight(.bold))
                .foregroundStyle(.primary)
            Text("No junk, threats, or performance issues found")
                .font(.title3)
                .foregroundStyle(.primary.opacity(0.6))
            Button("Done") { controller.resetScan() }
                .buttonStyle(.bordered)
                .tint(.primary)
                .controlSize(.large)
            Spacer()
        }
    }

    private func cleaningView(progress: Double) -> some View {
        VStack(spacing: Spacing.xLarge) {
            Spacer()
            ScanProgressRing(progress: progress, phase: "Cleaning your Mac...", theme: .smartScan)

            Button("Cancel") { controller.cancelCleaning() }
                .buttonStyle(.bordered)
                .tint(.primary)
                .controlSize(.large)
            Spacer()
        }
    }

    private func doneView(freedSize: UInt64, breakdown: [SmartScanCleanup.RecentlyCleanedRow], issueCount: Int) -> some View {
        FitOrScroll { doneContent(freedSize: freedSize, breakdown: breakdown, issueCount: issueCount) }
    }

    private func doneContent(freedSize: UInt64, breakdown: [SmartScanCleanup.RecentlyCleanedRow], issueCount: Int) -> some View {
        VStack(spacing: Spacing.xLarge) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: SymbolSize.hero))
                .foregroundStyle(.primary)
            Text("Cleanup Complete")
                .font(.title.weight(.bold))
                .foregroundStyle(.primary)
            SizeDisplay(size: freedSize, label: "cleaned")
                .foregroundStyle(.primary)

            if !breakdown.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text("Recently cleaned")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.primary.opacity(0.55))
                        .textCase(.uppercase)
                    ForEach(breakdown, id: \.moduleID) { row in
                        HStack(spacing: Spacing.medium) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.green)
                            Text(row.moduleName)
                                .font(.title3.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text(recentlyCleanedDetail(row))
                                .font(.system(.body, design: .monospaced))
                                .foregroundStyle(.primary.opacity(0.7))
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }
                .padding(Spacing.large)
                .frame(maxWidth: 420)
                .background(.primary.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large))
            }

            if issueCount > 0 {
                Label("Cleanup reported \(issueCount) issue(s). Protected and unavailable files may have been skipped.", systemImage: "exclamationmark.triangle")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            if controller.askForSupport { SupportCard() }
            Button("Done") { controller.resetScan() }
                .buttonStyle(.bordered)
                .tint(.primary)
                .controlSize(.large)
            Spacer()
        }
        .padding(.horizontal, Spacing.page)
    }

    private func recentlyCleanedDetail(_ row: SmartScanCleanup.RecentlyCleanedRow) -> String {
        let size = FileSizeFormatter.format(row.size)
        if row.itemCount <= 1 {
            return size
        }
        return "\(size) (\(row.itemCount) items)"
    }

    private func resultPill(icon: String, label: String, value: String) -> some View {
        VStack(spacing: Spacing.small) {
            Image(systemName: icon)
                .font(.title)
            Text(label)
                .font(.subheadline.weight(.medium))
                .opacity(0.7)
            Text(value)
                .font(.body.weight(.semibold))
        }
        .foregroundStyle(.primary)
        .frame(width: 110, height: 90)
        .background(.primary.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large))
    }
}
