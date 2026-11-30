import SwiftUI
import MacCleanKit

struct WiFiNetworksView: View {
    @State private var controller = WiFiNetworksController()
    @State private var pendingForget: [PreferredWiFiNetwork]?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Saved Wi-Fi")
                        .font(.title.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("Remove saved networks you no longer use to shrink your tracking surface. Administrator access is required.")
                        .font(.callout)
                        .foregroundStyle(.primary.opacity(0.6))
                }
                Spacer()
                Button {
                    Task { await controller.reload() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(controller.isLoading || controller.isForgetting)
                .help("Reload saved networks")

                Button("Forget Selected") {
                    pendingForget = controller.selectedNetworks
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(controller.selected.isEmpty || controller.isLoading || controller.isForgetting)
            }
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.vertical, Spacing.large)

            Group {
                if controller.isLoading {
                    VStack(spacing: Spacing.medium) {
                        Spacer()
                        ProgressView()
                            .controlSize(.large)
                            .tint(.primary)
                        Text("Reading saved networks...")
                            .font(.body)
                            .foregroundStyle(.primary.opacity(0.6))
                        Spacer()
                    }
                } else if let errorMessage = controller.errorMessage, controller.networks.isEmpty {
                    VStack(spacing: Spacing.small) {
                        Spacer()
                        Text(errorMessage)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, Spacing.section)
                        Spacer()
                    }
                } else if controller.networks.isEmpty {
                    VStack {
                        Spacer()
                        Text("No saved Wi-Fi networks")
                            .foregroundStyle(.primary.opacity(0.4))
                            .font(.body)
                        Spacer()
                    }
                } else {
                    List(controller.networks) { net in
                        HStack(spacing: Spacing.medium) {
                            Toggle("", isOn: Binding(
                                get: { controller.selected.contains(net.id) },
                                set: { on in
                                    if on { controller.selected.insert(net.id) }
                                    else { controller.selected.remove(net.id) }
                                }
                            ))
                            .toggleStyle(.checkbox)
                            .labelsHidden()

                            Image(systemName: "wifi")
                                .foregroundStyle(.secondary)
                                .font(.callout)

                            VStack(alignment: .leading, spacing: Spacing.hairline) {
                                Text(net.ssid)
                                    .font(.body.weight(.medium))
                                Text(net.device)
                                    .font(.subheadline)
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, Spacing.hairline)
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
        .respondsToModuleShortcuts(onScan: { Task { await controller.reload() } }, canScan: !controller.isLoading && !controller.isForgetting)
        .alert(
            "Forget selected networks?",
            isPresented: Binding(
                get: { pendingForget != nil },
                set: { if !$0 { pendingForget = nil } }
            ),
            presenting: pendingForget
        ) { nets in
            Button("Cancel", role: .cancel) { pendingForget = nil }
            Button("Forget", role: .destructive) {
                let captured = nets
                pendingForget = nil
                Task { await controller.forget(captured) }
            }
        } message: { nets in
            Text("\(nets.count) saved Wi-Fi \(nets.count == 1 ? "network" : "networks") will be removed from this Mac. macOS will ask for administrator access. Forgetting the network you are on may disconnect you.")
        }
        .alert("Saved Wi-Fi",
               isPresented: Binding(get: { controller.errorMessage != nil && !controller.networks.isEmpty },
                                    set: { if !$0 { controller.errorMessage = nil } })) {
            Button("OK", role: .cancel) { controller.errorMessage = nil }
        } message: {
            Text(controller.errorMessage ?? "")
        }
    }
}
