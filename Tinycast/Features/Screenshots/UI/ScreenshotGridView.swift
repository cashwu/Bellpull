import SwiftUI

/// One grid row of images; `images` keeps the flat indices the selection uses.
private struct ScreenshotGridRow: Identifiable {
    let id: String
    let images: ArraySlice<ScreenshotImage>
    let isLastInSection: Bool

    var start: Int { images.startIndex }
}

struct ScreenshotGridView: View {
    @Environment(\.metrics) private var metrics
    let sections: [ScreenshotSection]
    let pendingNote: String?
    let selection: Int
    let thumbnails: ScreenshotThumbnails
    /// The pending scroll request; mouse selection leaves it untouched.
    let scroll: ScrollIntent
    let onSelect: (Int) -> Void
    let onActivate: () -> Void
    let onActions: (Int) -> Void

    private static func rowID(_ section: ScreenshotSection, _ row: Int) -> String {
        "\(section.id)-row-\(row)"
    }

    private func rows(of section: ScreenshotSection) -> [ScreenshotGridRow] {
        let columns = ScreenshotsScreen.columns
        return stride(from: section.start, to: section.images.endIndex, by: columns).enumerated().map {
            let end = min($1 + columns, section.images.endIndex)
            return ScreenshotGridRow(
                id: Self.rowID(section, $0), images: section.images[$1..<end],
                isLastInSection: end == section.images.endIndex)
        }
    }

    private var selectedRowID: String? {
        guard let section = sections.first(where: { $0.images.indices.contains(selection) }) else {
            return nil
        }
        return Self.rowID(section, (selection - section.start) / ScreenshotsScreen.columns)
    }

    /// First grid row; selecting into it restores the origin instead, so its header shows.
    private var firstRowID: String? { sections.first.map { Self.rowID($0, 0) } }

    var body: some View {
        let selectedRowID = selectedRowID
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(sections) { section in
                        SectionHeader(
                            title: section.title, subtitle: section.id == 0 ? pendingNote : nil,
                            isFirst: section.id == 0)
                        ForEach(rows(of: section)) { row in
                            ScreenshotRowView(
                                row: row, selection: selection, thumbnails: thumbnails,
                                onSelect: onSelect, onActivate: onActivate, onActions: onActions
                            )
                            .padding(.bottom, row.isLastInSection ? 0 : metrics.spacing.md)
                            .selectionFrame(row.id == selectedRowID)
                        }
                    }
                }
                .padding(.horizontal, metrics.size.emojiGridInset)
                .padding(.top, metrics.spacing.xs)
                .padding(.bottom, metrics.spacing.md)
                .hideNativeScrollers()
                .scrollOriginAnchor()
            }
            .edgeDissolve()
            .thinScrollbar()
            .scrollFollowsSelection(
                scroll, row: selectedRowID, atOrigin: selectedRowID == firstRowID, proxy: proxy)
        }
    }
}

/// One grid row, owning all interaction for its cells.
private struct ScreenshotRowView: View {
    @Environment(\.metrics) private var metrics
    let row: ScreenshotGridRow
    let selection: Int
    let thumbnails: ScreenshotThumbnails
    let onSelect: (Int) -> Void
    let onActivate: () -> Void
    let onActions: (Int) -> Void

    @State private var hoveredColumn: Int?

    private var cellWidth: CGFloat {
        let columns = CGFloat(ScreenshotsScreen.columns)
        let contentWidth = metrics.size.panelWidth - metrics.size.emojiGridInset * 2
        return (contentWidth - metrics.spacing.md * (columns - 1)) / columns
    }

    var body: some View {
        HStack(spacing: metrics.spacing.md) {
            ForEach(Array(zip(row.images.indices, row.images)), id: \.1.id) { index, image in
                ScreenshotCell(
                    image: image, isSelected: index == selection,
                    isHovered: index - row.start == hoveredColumn, width: cellWidth,
                    thumbnails: thumbnails)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .gridRowInteraction(
            cells: row.images.count, cellWidth: cellWidth, spacing: metrics.spacing.md,
            hovered: $hoveredColumn, onSelect: { onSelect(row.start + $0) },
            onActivate: { _ in onActivate() }, onActions: { onActions(row.start + $0) })
    }
}

private struct ScreenshotCell: View {
    @Environment(\.metrics) private var metrics
    let image: ScreenshotImage
    let isSelected: Bool
    let isHovered: Bool
    let width: CGFloat
    let thumbnails: ScreenshotThumbnails

    /// A lazy stack keeps every row scrolled past, and only an object still reaches one of those.
    @Observable
    final class Tile {
        /// Shown until a rewritten file's own picture arrives.
        var picture: NSImage?
    }

    @State private var tile = Tile()

    private var fill: Color {
        if isSelected { return Theme.Colors.selection }
        return isHovered ? Theme.Colors.rowHover : Theme.Colors.emojiCell
    }

    /// Never small enough for the cache's row tier, which closing the palette does not free.
    private var maxPixel: CGFloat { max(width, 160).rounded(.up) }

    var body: some View {
        VStack(spacing: metrics.spacing.xs) {
            Color.clear
                .overlay {
                    if let picture = tile.picture {
                        Image(nsImage: picture).resizable().scaledToFit()
                    }
                }
                .accessibilityHidden(true)
            Text(image.url.lastPathComponent)
                .font(metrics.typography.rowTrailing)
                .foregroundStyle(isSelected ? Theme.Colors.textPrimary : Theme.Colors.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(metrics.spacing.sm)
        .frame(width: width, height: metrics.size.screenshotCellHeight)
        .background(
            fill, in: RoundedRectangle(cornerRadius: metrics.radius.emojiCell, style: .continuous)
        )
        // Ahead of the load, so a picture already kept is there on the first frame.
        .onAppear { tile.picture = thumbnails.cached(image, maxPixel: maxPixel) }
        .task(id: image) {
            let loaded = await thumbnails.load(image, maxPixel: maxPixel)
            // Quick Look answers a cancelled request too, after the row has let its picture go.
            if let loaded, !Task.isCancelled { tile.picture = loaded }
        }
        .onDisappear { tile.picture = nil }
    }
}
