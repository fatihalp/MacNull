import SwiftUI
import MacCleanKit

struct DiskHogsView: View {
    @State private var controller = DiskHogsController()
    @State private var confirmingPrune = false
    @State private var confirmingDelete = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Disk Hogs")
                        .font(.title.weight(.bold))
                    Text("Space used by Docker and Xcode simulators. Only the tools found on this Mac are shown, and nothing is selected for you.")
                        .font(.callout)
                        .foregroundStyle(.primary.opacity(0.6))
                }
                Spacer()
                Button {
                    controller.startWork { await controller.reload() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(controller.isLoading || controller.isWorking)
            }
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.vertical, Spacing.large)

            Group {
                if controller.isLoading {
                    VStack {
                        Spacer()
                        ProgressView().controlSize(.large)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        dockerSection
                        simulatorSection

                        if controller.dockerState == .notInstalled && controller.dockerDiskImageSize == nil && controller.devices.isEmpty && controller.runtimes.isEmpty {
                            Text("No Docker or Xcode simulators found on this Mac.")
                                .foregroundStyle(.secondary)
                        }

                        if !controller.statusLines.isEmpty {
                            VStack(alignment: .leading, spacing: Spacing.hairline) {
                                ForEach(Array(controller.statusLines.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                }
                            }
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        }
                    }
                    .listStyle(.inset)
                }
            }
            .background(Surface.content)
            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large))
            .overlay(
                RoundedRectangle(cornerRadius: CornerRadius.large)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            )
            .padding(.horizontal, Spacing.xLarge)
            .padding(.bottom, Spacing.xLarge)
        }
        .task { await controller.reload() }
        .onDisappear {
            controller.cancelWork()
        }
        .respondsToModuleShortcuts(onScan: { controller.startWork { await controller.reload() } }, canScan: !controller.isLoading && !controller.isWorking)
        .confirmationDialog("Permanently prune the selected Docker items?", isPresented: $confirmingPrune, titleVisibility: .visible) {
            Button("Prune Permanently", role: .destructive) {
                let selection = controller.selectedDocker
                controller.startWork { await controller.pruneDocker(selection) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(pruneConfirmMessage)
        }
        .confirmationDialog("Permanently delete the selected simulator items?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Permanently", role: .destructive) {
                let devices = controller.selectedDevices
                let runtimes = controller.selectedRuntimes
                controller.startWork { await controller.deleteSims(devices: devices, runtimes: runtimes) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(deleteConfirmMessage)
        }
    }

    @ViewBuilder private var dockerSection: some View {
        if controller.dockerState != .notInstalled || controller.dockerDiskImageSize != nil {
            Section {
                if let bytes = controller.dockerDiskImageSize {
                    lockedRow(infoLabel(
                        title: "Docker Desktop disk image" + "  -  " + "Size" + " "
                            + FileSizeFormatter.format(bytes),
                        note: "Docker's virtual disk. It holds all your images, containers, and volumes, so MacNull never deletes it. Pruning Docker items frees space inside it, and Docker Desktop then gives that space back to macOS. To cap its size, lower the disk limit in Docker Desktop's Resources settings."
                    ))
                }
                switch controller.dockerState {
                case .notInstalled:
                    EmptyView()
                case .notResponding:
                    Text("Docker is installed but not responding. Start Docker Desktop, then click Refresh.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                case .rows(let rows):
                    ForEach(rows) { row in
                        if row.category.isPrunable {
                            Toggle(isOn: Binding(
                                get: { controller.selectedDocker.contains(row.category) },
                                set: { on in
                                    if on { controller.selectedDocker.insert(row.category) }
                                    else { controller.selectedDocker.remove(row.category) }
                                }
                            )) {
                                dockerRowLabel(row)
                            }
                        } else {
                            lockedRow(dockerRowLabel(row))
                        }
                    }
                    Button("Prune Selected Docker Items...") { confirmingPrune = true }
                        .disabled(controller.selectedDocker.isEmpty || controller.isWorking)
                }
            } header: {
                Text(verbatim: "Docker")
            }
        }
    }

    private func lockedRow<Label: View>(_ label: Label) -> some View {
        HStack(alignment: .top, spacing: Spacing.small) {
            Image(systemName: "lock.fill")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.top, Spacing.hairline)
            label
        }
    }

    private func dockerRowLabel(_ row: DockerDiskRow) -> some View {
        infoLabel(title: row.category.label + "  -  " + "Size" + " " + row.size, note: row.category.pruneNote)
    }

    private func infoLabel(title: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.hairline) {
            Text(title)
                .font(.body.weight(.medium))
            Text(note)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
    }
    @ViewBuilder private var simulatorSection: some View {
        if !controller.devices.isEmpty || !controller.runtimes.isEmpty {
            Section("Xcode Simulators") {
                ForEach(controller.devices) { device in
                    simToggle(id: device.udid, title: device.name,
                              detail: "Unavailable simulator" + "  -  " + device.runtimeDisplayName)
                }
                ForEach(controller.runtimes) { runtime in
                    simToggle(id: runtime.identifier, title: runtime.name,
                              detail: runtimeDetail(runtime))
                }
                Button("Delete Selected Simulator Items...") { confirmingDelete = true }
                    .disabled(controller.selectedSim.isEmpty || controller.isWorking)
            }
        }
    }

    private func simToggle(id: String, title: String, detail: String) -> some View {
        Toggle(isOn: Binding(
            get: { controller.selectedSim.contains(id) },
            set: { on in
                if on { controller.selectedSim.insert(id) }
                else { controller.selectedSim.remove(id) }
            }
        )) {
            VStack(alignment: .leading, spacing: Spacing.hairline) {
                Text(title)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func runtimeDetail(_ runtime: SimulatorRuntime) -> String {
        guard let bytes = runtime.sizeBytes, bytes > 0 else { return "Older runtime" }
        return "Older runtime" + "  -  " + FileSizeFormatter.format(bytes)
    }

    private var pruneConfirmMessage: String {
        let lines = DockerPrune.commands(for: controller.selectedDocker).map { "- \($0.category.label): \($0.category.pruneNote)" }
        return (lines + ["", "This is permanent. Nothing goes to the Trash."]).joined(separator: "\n")
    }

    private var deleteConfirmMessage: String {
        var lines = controller.selectedDevices.map { "- \($0.name) (\("Unavailable simulator"))" }
        lines += controller.selectedRuntimes.map { "- \($0.name) (\(runtimeDetail($0)))" }
        if !controller.selectedRuntimes.isEmpty { lines += ["", "Deleting a runtime first shuts down any simulator using it, and those simulators become unavailable."] }
        return (lines + ["", "This is permanent. Nothing goes to the Trash."]).joined(separator: "\n")
    }
}
