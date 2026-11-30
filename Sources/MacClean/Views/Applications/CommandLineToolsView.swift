import SwiftUI
import MacCleanKit

struct CommandLineToolsView: View {
    @Bindable var controller: CommandLineToolsController
    @State private var showConfirm = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
            if !controller.selectedNames.isEmpty && !controller.isUninstalling {
                Divider()
                actionBar
            }
        }
        .background(Surface.content)
        .task { await controller.reload() }
        .alert("Uninstall \(controller.selectedNames.count) tool\(controller.selectedNames.count == 1 ? "" : "s")?",
               isPresented: $showConfirm) {
            Button("Cancel", role: .cancel) { }
            Button("Uninstall", role: .destructive) { controller.uninstallSelected() }
        } message: {
            Text("Homebrew removes these tools permanently. They do not go to the Trash. You can install them again with brew install.")
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text("Command-Line Tools")
                    .font(.title.weight(.semibold))
                Text("Homebrew tools you installed yourself. Tools that only exist to support another one are left alone.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                Task { await controller.reload() }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .disabled(controller.isLoading || controller.isUninstalling)
        }
        .padding(.horizontal, Spacing.xxLarge)
        .padding(.vertical, Spacing.large)
    }

    @ViewBuilder
    private var content: some View {
        if controller.isLoading || controller.isUninstalling {
            VStack(spacing: Spacing.medium) {
                Spacer()
                ProgressView().controlSize(.large)
                Text(controller.isUninstalling ? "Uninstalling..." : "Looking for tools...")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !controller.hasHomebrew {
            message("Homebrew is not installed", detail: "There are no Homebrew tools to manage on this Mac.")
        } else if controller.formulae.isEmpty {
            message("No Homebrew tools found", detail: "Nothing was installed with brew install.")
        } else {
            List(controller.formulae) { formula in
                HStack(spacing: Spacing.medium) {
                    Toggle("", isOn: Binding(
                        get: { controller.selectedNames.contains(formula.name) },
                        set: { on in
                            if on { controller.selectedNames.insert(formula.name) }
                            else { controller.selectedNames.remove(formula.name) }
                        }
                    ))
                    .toggleStyle(.checkbox)
                    .labelsHidden()

                    Image(systemName: "terminal")
                        .frame(width: 24)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: Spacing.hairline) {
                        Text(formula.name)
                            .font(.body.weight(.medium))
                        Text("Homebrew")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(FileSizeFormatter.format(formula.bytes))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(.vertical, Spacing.hairline)
            }
            .listStyle(.inset)
        }
    }

    private var actionBar: some View {
        HStack(spacing: Spacing.medium) {
            Text("\(controller.selectedNames.count) selected - \(FileSizeFormatter.format(controller.selectedBytes))")
                .font(.callout.weight(.medium))
            if let failure = controller.failures.first {
                Text("\(failure.name): \(failure.detail)")
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .lineLimit(1)
            }
            Spacer()
            Button("Uninstall...") { showConfirm = true }
                .buttonStyle(.borderedProminent)
                .tint(.red)
        }
        .padding(.horizontal, Spacing.large)
        .frame(height: 48)
        .background(Surface.subtle)
    }

    private func message(_ title: String, detail: String) -> some View {
        VStack(spacing: Spacing.small) {
            Spacer()
            Text(title).font(.body.weight(.medium))
            Text(detail).font(.callout).foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
