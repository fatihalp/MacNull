import SwiftUI
import MacCleanKit

enum SpaceLensPalette {
    private static let folderSwatches: [Color] = [
        Color(red: 0.22, green: 0.52, blue: 0.96),
        Color(red: 0.35, green: 0.44, blue: 0.92),
        Color(red: 0.14, green: 0.65, blue: 0.78),
        Color(red: 0.20, green: 0.68, blue: 0.56),
        Color(red: 0.56, green: 0.42, blue: 0.90),
        Color(red: 0.86, green: 0.48, blue: 0.22),
        Color(red: 0.82, green: 0.34, blue: 0.52),
        Color(red: 0.38, green: 0.60, blue: 0.84),
    ]

    static func color(for node: TreemapNode, rankIndex: Int) -> Color {
        if node.isDirectory {
            return folderSwatches[rankIndex % folderSwatches.count]
        }
        return color(for: node.fileTypeCategory)
    }

    static func color(for node: FileNode, rankIndex: Int) -> Color {
        if node.isDirectory {
            return folderSwatches[rankIndex % folderSwatches.count]
        }
        return color(for: node.fileTypeCategory)
    }

    static func color(for category: FileTypeCategory) -> Color {
        switch category {
        case .folders: folderSwatches[0]
        case .documents: Color(red: 0.90, green: 0.55, blue: 0.20)
        case .images: Color(red: 0.24, green: 0.70, blue: 0.46)
        case .video: Color(red: 0.62, green: 0.38, blue: 0.88)
        case .audio: Color(red: 0.88, green: 0.36, blue: 0.56)
        case .archives: Color(red: 0.82, green: 0.66, blue: 0.18)
        case .code: Color(red: 0.16, green: 0.68, blue: 0.78)
        case .diskImages: Color(red: 0.20, green: 0.62, blue: 0.66)
        case .applications: Color(red: 0.36, green: 0.44, blue: 0.90)
        case .system: Color(red: 0.48, green: 0.52, blue: 0.58)
        case .other: Color(red: 0.52, green: 0.56, blue: 0.62)
        }
    }
}

struct SpaceLensTreemapView: View {
    let controller: SpaceLensController

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 14
            let width = max(geo.size.width - inset * 2, 100)
            let height = max(geo.size.height - inset * 2, 120)
            let nodes = controller.treemapNodes
            let rankByURL = Dictionary(
                uniqueKeysWithValues: nodes.enumerated().map { ($0.element.url, $0.offset) }
            )
            let rects = SquarifiedTreemap.layout(
                nodes: nodes,
                in: CGRect(x: 0, y: 0, width: width, height: height)
            )
            let totalSize = controller.currentNode?.totalSize ?? 0

            ZStack(alignment: .topLeading) {
                ForEach(rects) { item in
                    let rank = rankByURL[item.node.url] ?? 0
                    let share = totalSize > 0 ? Double(item.node.size) / Double(totalSize) : 0
                    treemapTile(item: item, rank: rank, share: share)
                }
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .padding(inset)
        }
        .background(Color(nsColor: .underPageBackgroundColor).opacity(0.45))
    }

    private func treemapTile(item: TreemapRect, rank: Int, share: Double) -> some View {
        let baseColor = SpaceLensPalette.color(for: item.node, rankIndex: rank)
        let isHovered = controller.hoveredNodeURL == item.node.url
        let isSelected = controller.selectedNodeURL == item.node.url
        let tileWidth = max(item.rect.width - 4, 0)
        let tileHeight = max(item.rect.height - 4, 0)
        let cornerRadius: CGFloat = min(8, max(3, min(tileWidth, tileHeight) * 0.12))

        return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        baseColor.opacity(isHovered ? 0.96 : 0.84),
                        baseColor.opacity(isHovered ? 0.84 : 0.70),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        isHovered || isSelected
                            ? Color.white.opacity(0.95)
                            : Color.white.opacity(0.22),
                        lineWidth: isHovered || isSelected ? 2 : 1
                    )
            }
            .overlay {
                tileLabel(node: item.node, width: tileWidth, height: tileHeight, share: share)
            }
            .shadow(
                color: isHovered ? baseColor.opacity(0.35) : .clear,
                radius: isHovered ? 8 : 0,
                y: isHovered ? 3 : 0
            )
            .frame(width: tileWidth, height: tileHeight)
            .position(x: item.rect.midX, y: item.rect.midY)
            .zIndex(isHovered ? 2 : 0)
            .onHover { hovering in
                if hovering {
                    controller.hoveredNodeURL = item.node.url
                } else if controller.hoveredNodeURL == item.node.url {
                    controller.hoveredNodeURL = nil
                }
            }
            .onTapGesture(count: 2) {
                if item.node.isDirectory {
                    controller.drillInto(url: item.node.url)
                } else if let fileNode = controller.node(for: item.node.url) {
                    controller.quickLook(fileNode)
                }
            }
            .onTapGesture(count: 1) {
                if item.node.isDirectory {
                    controller.drillInto(url: item.node.url)
                } else {
                    controller.selectedNodeURL = item.node.url
                }
            }
            .contextMenu {
                if let fileNode = controller.node(for: item.node.url) {
                    tileContextMenu(for: fileNode)
                }
            }
            .help("\(item.node.name) - \(item.node.formattedSize)")
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }

    @ViewBuilder
    private func tileLabel(node: TreemapNode, width: CGFloat, height: CGFloat, share: Double) -> some View {
        if width >= 110 && height >= 64 {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: node.isDirectory ? "folder.fill" : "doc.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    Text(node.name)
                        .font(.system(size: min(14, max(11, width / 16)), weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(node.formattedSize)
                        .font(.system(size: min(13, max(10, width / 18)), weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    if width >= 145 && share >= 0.01 {
                        Text(String(format: "%.1f%%", share * 100))
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.20), in: Capsule())
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(10)
        } else if width >= 64 && height >= 36 {
            VStack(spacing: 2) {
                Text(node.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(node.formattedSize)
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
            }
            .padding(6)
        }
    }

    @ViewBuilder
    private func tileContextMenu(for node: FileNode) -> some View {
        if node.isDirectory {
            Button("Open Folder") {
                controller.drillInto(node)
            }
        } else {
            Button("Quick Look") {
                controller.quickLook(node)
            }
            Button("Open") {
                controller.openItem(node)
            }
        }
        Button("Reveal in Finder") {
            controller.revealInFinder(node)
        }
        Button("Copy Path") {
            controller.copyPath(node)
        }
        Divider()
        Button("Move to Trash", role: .destructive) {
            controller.requestMoveToTrash(node)
        }
    }
}
