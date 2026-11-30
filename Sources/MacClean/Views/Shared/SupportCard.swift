import SwiftUI
import MacCleanKit

struct SupportCard: View {
    private enum Phase { case hidden, asking, thanked }

    @State private var phase: Phase = .asking
    @State private var revealed = false
    @State private var cupBounce = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let coffee = Color(red: 1.0, green: 0.867, blue: 0.0)
    private static let coffeeInk = Color(red: 0.11, green: 0.09, blue: 0.05)

    var body: some View {
        Group {
            switch phase {
            case .hidden:
                EmptyView()
            case .asking:
                askCard
                    .opacity(revealed ? 1 : 0)
                    .offset(y: revealed ? 0 : 14)
                    .onAppear(perform: reveal)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            case .thanked:
                thanks.transition(.opacity)
            }
        }
    }

    private var askCard: some View {
        VStack(alignment: .leading, spacing: Spacing.large) {
            HStack(alignment: .top, spacing: Spacing.medium) {
                ZStack {
                    Circle()
                        .fill(Self.coffee.opacity(0.22))
                        .frame(width: 38, height: 38)
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.primary.opacity(0.85))
                        .symbolEffect(.bounce, value: cupBounce)
                }
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text("That cleanup cost you nothing.")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("No subscription, no ads, no tracking. I build \(MCConstants.appName) on nights and weekends with a few volunteers. If it saved you from paying for a cleaner, a coffee keeps it free for everyone.")
                    .font(.callout)
                    .foregroundStyle(.primary.opacity(0.68))
                    .lineSpacing(2)
                    .lineLimit(4)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.large) {
                    primaryActions
                    Spacer(minLength: 8)
                    optOutButton
                }
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    HStack(spacing: Spacing.large) { primaryActions }
                    optOutButton
                }
            }
            .padding(.leading, Spacing.page)
        }
        .padding(Spacing.large)
        .frame(maxWidth: 460, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: CornerRadius.large, style: .continuous).fill(.primary.opacity(0.06)))
        .overlay(
            RoundedRectangle(cornerRadius: CornerRadius.large, style: .continuous)
                .strokeBorder(Self.coffee.opacity(0.45), lineWidth: 1)
        )
    }

    @ViewBuilder private var primaryActions: some View {
        Button(action: support) {
            Label("Buy me a coffee", systemImage: "heart.fill")
        }
        .buttonStyle(CoffeeButtonStyle(fill: Self.coffee, ink: Self.coffeeInk))
        .help(MCConstants.supportURL.absoluteString)

        Button("Maybe later", action: dismiss)
            .buttonStyle(.plain)
            .font(.callout.weight(.medium))
            .foregroundStyle(.primary.opacity(0.6))
            .fixedSize()
    }

    private var optOutButton: some View {
        Button("Don't ask again", action: optOut)
            .buttonStyle(.plain)
            .font(.subheadline)
            .foregroundStyle(.primary.opacity(0.5))
            .fixedSize()
    }

    private var thanks: some View {
        HStack(spacing: Spacing.small) {
            Image(systemName: "heart.fill")
                .foregroundStyle(.pink)
                .symbolEffect(.bounce, value: cupBounce)
            Text("Thank you. You're the reason it stays free.")
                .font(.body.weight(.medium))
                .foregroundStyle(.primary.opacity(0.8))
        }
    }

    private func reveal() {

        guard !revealed else { return }
        if reduceMotion {
            revealed = true
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) { revealed = true }
            try? await Task.sleep(for: .milliseconds(450))
            cupBounce += 1
        }
    }

    private func support() {
        WorkspaceActions.open(MCConstants.supportURL)
        SupportPrompt.optOut()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { phase = .thanked }
        cupBounce += 1
    }

    private func dismiss() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { phase = .hidden }
    }

    private func optOut() {
        SupportPrompt.optOut()
        dismiss()
    }
}

private struct CoffeeButtonStyle: ButtonStyle {
    let fill: Color
    let ink: Color

    func makeBody(configuration: Configuration) -> some View {
        CoffeeButtonBody(configuration: configuration, fill: fill, ink: ink)
    }
}

private struct CoffeeButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let fill: Color
    let ink: Color
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.body.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(ink)
            .padding(.horizontal, Spacing.large)
            .padding(.vertical, Spacing.small)
            .background(Capsule().fill(fill.opacity(hovering ? 1 : 0.92)))
            .shadow(color: fill.opacity(hovering ? 0.45 : 0.2), radius: hovering ? 8 : 4, y: 2)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}
