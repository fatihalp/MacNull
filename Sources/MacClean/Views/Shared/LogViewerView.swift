import SwiftUI
import AppKit
import MacCleanKit

struct LogViewerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var content: String = ""
    @State private var errorsOnly: Bool = true
    @State private var copied: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.2)
            logBody
            Divider().opacity(0.2)
            footer
        }
        .frame(minWidth: 640, idealWidth: 800, minHeight: 400, idealHeight: 540)
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear { loadLog() }
    }

    private var header: some View {
        HStack(spacing: Spacing.large) {
            VStack(alignment: .leading, spacing: Spacing.hairline) {
                Text("Activity Log")
                    .font(.title2.weight(.semibold))
                Text("~/Library/Logs/MacClean/operations.log - pruned after 30 days")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            Spacer()
            Toggle("Errors only", isOn: $errorsOnly)
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(Spacing.large)
    }

    private var logBody: some View {
        Group {
            if displayedText.isEmpty {
                VStack(spacing: Spacing.small) {
                    Image(systemName: errorsOnly ? "checkmark.seal" : "doc.text")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text(errorsOnly
                         ? "No errors logged."
                         : "Log is empty. Nothing has been cleaned yet.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(displayedText)
                        .font(.system(.subheadline, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Spacing.medium)
                }
                .background(Color(NSColor.textBackgroundColor))
            }
        }
    }

    private var footer: some View {
        HStack(spacing: Spacing.medium) {
            Button {
                revealInFinder()
            } label: {
                Label("Reveal in Finder", systemImage: "folder")
            }
            .buttonStyle(.bordered)

            Button {
                copyAll()
            } label: {
                Label(copied ? "Copied" : "Copy All",
                      systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(.bordered)
            .disabled(displayedText.isEmpty)
            .help("Copy what you see to the clipboard - paste into a GitHub issue")

            Spacer()

            Button("Done") { dismiss() }
                .keyboardShortcut(.defaultAction)
        }
        .padding(Spacing.large)
    }

    private var displayedText: String {
        if !errorsOnly { return content }
        return content
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { $0.contains("[ERROR]") }
            .joined(separator: "\n")
    }

    private func loadLog() {
        content = CleanLogManager.readLogFile()
    }

    private func copyAll() {
        WorkspaceActions.copyToClipboard(displayedText)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
    }

    private func revealInFinder() {
        let url = MCConstants.operationLogFile
        WorkspaceActions.revealInFinder(url)
    }
}
