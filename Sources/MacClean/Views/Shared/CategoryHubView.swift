import SwiftUI
import AppKit
import MacCleanKit

struct CategoryHubView: View {
    @Environment(AppState.self) private var appState
    let category: SidebarCategory

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xxLarge) {
                categoryHeader

                LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.large), GridItem(.flexible(), spacing: Spacing.large)], spacing: Spacing.large) {
                    ForEach(category.subItems) { item in
                        featureItemCard(item)
                    }
                }
            }
            .padding(.horizontal, Spacing.section)
            .padding(.top, Spacing.xxLarge)
            .padding(.bottom, Spacing.section)
        }
        .background(Surface.content)
    }

    private var categoryHeader: some View {
        HStack(alignment: .center, spacing: Spacing.large) {
            ZStack {
                RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                    .fill(category.iconColor)
                    .frame(width: 40, height: 40)
                Image(systemName: category.icon)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: Spacing.hairline) {
                Text(category.title)
                    .font(.title.weight(.bold))
                    .foregroundStyle(.primary)

                Text(category.subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
    }

    private func featureItemCard(_ item: SidebarItem) -> some View {
        Button {
            appState.selectItem(item)
        } label: {
            HStack(alignment: .center, spacing: Spacing.large) {
                ZStack {
                    RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                        .fill(item.iconColor.opacity(0.12))
                        .frame(width: 36, height: 36)
                    Image(systemName: item.icon)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(item.iconColor)
                }

                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(item.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text(item.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                Button(item.actionTitle) {
                    appState.selectItem(item)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(item.iconColor)
            }
            .padding(Spacing.large)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.35))
            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.35), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}
