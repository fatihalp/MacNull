import SwiftUI
import MacCleanKit

public struct SidebarView: View {
    @Environment(AppState.self) private var appState
    @Binding var selection: SidebarCategory
    var onSelectCategory: ((SidebarCategory) -> Void)? = nil

    public init(
        selection: Binding<SidebarCategory>,
        onSelectCategory: ((SidebarCategory) -> Void)? = nil
    ) {
        self._selection = selection
        self.onSelectCategory = onSelectCategory
    }

    public var body: some View {
        List(selection: $selection) {
            ForEach(SidebarCategory.allCases.filter { $0 != .settings }) { category in
                sidebarCategoryRow(category)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                trashFooter
                settingsFooter
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(
            minWidth: 205,
            idealWidth: 220
        )
    }

    private var trashFooter: some View {
        HStack(spacing: Spacing.small) {
            Image(systemName: "trash")
                .font(.subheadline)
            Text("\(FileSizeFormatter.format(appState.trashSizeController.bytes)) in Trash")
                .font(.subheadline)
            Spacer()
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, Spacing.xLarge)
        .padding(.top, Spacing.small)
        .onAppear { appState.trashSizeController.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .cleanCompleted)) { _ in appState.trashSizeController.refresh() }
        .help("User files and recoverable items stay in the Trash until you empty it.")
    }

    private var settingsFooter: some View {
        Button {
            selection = .settings
            onSelectCategory?(.settings)
        } label: {
            HStack(spacing: Spacing.small) {
                ZStack {
                    RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
                        .fill(SidebarCategory.settings.iconColor)
                    Image(systemName: "gearshape.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 20, height: 20)

                Text("Settings")
                    .font(.system(size: 13, weight: selection == .settings ? .medium : .regular))
                    .lineLimit(1)
                    .layoutPriority(1)

                Spacer(minLength: 4)

                if appState.selfUpdateController.hasUpdateAvailable {
                    Button("Update") {
                        appState.selfUpdateController.isUpdateSheetPresented = true
                    }
                    .buttonStyle(.plain)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, Spacing.small)
                    .padding(.vertical, Spacing.hairline)
                    .background(Color(nsColor: .systemBlue), in: Capsule())
                } else {
                    Text("v\(MCConstants.appVersion)")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, Spacing.medium)
            .padding(.vertical, Spacing.small)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
                .fill(selection == .settings ? Color(nsColor: .selectedContentBackgroundColor).opacity(0.15) : Color.clear)
        )
        .padding(.horizontal, Spacing.small)
        .padding(.vertical, Spacing.small)
        .accessibilityLabel("Settings")
    }

    private func sidebarCategoryRow(_ category: SidebarCategory) -> some View {
        Label {
            Text(category.title)
                .font(.system(size: 13, weight: selection == category ? .medium : .regular))
        } icon: {
            ZStack {
                RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
                    .fill(category.iconColor)
                Image(systemName: category.icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 20, height: 20)
        }
        .tag(category)
        .simultaneousGesture(TapGesture().onEnded {
            selection = category
            onSelectCategory?(category)
        })
    }
}
