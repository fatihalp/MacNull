import SwiftUI
import MacCleanKit

struct CleanHistoryView: View {
    @State private var controller = CleanHistoryController()
    @State private var pendingRestore: CleanHistorySession?
    @State private var confirmClear = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Clean History")
                        .font(.title.weight(.bold))
                    Text("Put a whole clean back in one click. Items already emptied from the Trash, or with a new file at their original place, are skipped.")
                    .font(.callout)
                    .foregroundStyle(.primary.opacity(0.6))
                }
                Spacer()
                Button {
                    confirmClear = true
                } label: {
                    Label("Clear History", systemImage: "trash.slash")
                }
                .disabled(controller.sessions.isEmpty || controller.isRestoring)
                Button {
                    Task { await controller.reload() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
            }
            .padding(.horizontal, Spacing.xxLarge)
            .padding(.vertical, Spacing.large)

            Group {
                if controller.sessions.isEmpty {
                    VStack {
                        Spacer()
                        Text("No cleans to restore yet")
                            .foregroundStyle(.primary.opacity(0.4))
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(controller.sessions) { session in
                        HStack {
                            VStack(alignment: .leading, spacing: Spacing.hairline) {
                                Text(session.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.body.weight(.medium))
                                Text("\(Self.itemCount(session.items.count)) - \(FileSizeFormatter.format(session.totalBytes))")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                if session.isPartial {
                                    Label("Partly restorable",
                                          systemImage: "exclamationmark.triangle")
                                        .font(.subheadline)
                                        .foregroundStyle(.orange)
                                }
                            }
                            Spacer()
                            Button("Restore") {
                                pendingRestore = session
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(controller.isRestoring)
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
        .alert(
            "Restore this clean?",
            isPresented: Binding(
                get: { pendingRestore != nil },
                set: { if !$0 { pendingRestore = nil } }
            ),
            presenting: pendingRestore
        ) { session in
            Button("Cancel", role: .cancel) { pendingRestore = nil }
            Button("Restore") {
                let target = session
                pendingRestore = nil
                Task { await controller.restore(target) }
            }
        } message: { session in
            Text(Self.restoreMessage(for: session))
        }
        .alert(
            "Restore finished",
            isPresented: Binding(
                get: { controller.lastSummary != nil },
                set: { if !$0 { controller.lastSummary = nil } }
            )
        ) {
            Button("OK", role: .cancel) { controller.lastSummary = nil }
        } message: {
            if let lastSummary = controller.lastSummary {
                Text(Self.summaryMessage(lastSummary))
            }
        }
        .alert(
            "Clear clean history?",
            isPresented: $confirmClear
        ) {
            Button("Cancel", role: .cancel) {}
            Button("Clear", role: .destructive) {
                controller.clear()
            }
        } message: {
            Text("This only forgets the restore list. Nothing in the Trash is touched, but these cleans can no longer be restored in one click.")
        }
    }

    static func itemCount(_ n: Int) -> String {
        String(format: n == 1 ? "%ld item" : "%ld items", n)
    }

    static func restoreMessage(for session: CleanHistorySession) -> String {
        var lines = [
            itemCount(session.items.count),
            "Each item goes back to its original place. A file already at that place is never overwritten.",
        ]
        if let omitted = session.omittedCount, omitted > 0 {
            lines.append(String(format: "This clean was too large to track in full: only the first %ld items can be restored. The other %ld are still in the Trash, and you can put them back from Finder.", session.items.count, omitted))
        }
        return lines.joined(separator: "\n\n")
    }

    static func summaryMessage(_ summary: CleanHistoryRestoreSummary) -> String {
        var lines = [String(format: "Restored: %ld", summary.restored)]
        if summary.emptied > 0 {
            lines.append(String(format: "Already emptied from the Trash: %ld", summary.emptied))
        }
        if summary.reappeared > 0 {
            lines.append(String(format: "Skipped, original place taken: %ld", summary.reappeared))
        }
        if summary.failed > 0 {
            lines.append(String(format: "Couldn't restore: %ld", summary.failed))
        }
        return lines.joined(separator: "\n")
    }
}
