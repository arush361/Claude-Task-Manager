import Cocoa

// A single tile's already-resolved visual data. StatusController computes this from a Session's
// effective state (color, label text per the configured TileLabelMode) before calling render, so
// this file stays pure layout/drawing with no knowledge of hook payloads, state strings, or the
// Session model itself.
struct TileData {
    let color: NSColor
    let label: String   // "" for a plain color chip (TileLabelMode.none)
}

enum TileLabelMode: String, CaseIterable {
    case none, projectOnly, combined
}

// Renders several sessions as small colored chips composited into one menu-bar image, for the
// opt-in "Tile Grid" icon style — an alternative to the default single aggregated icon, for users
// running enough concurrent sessions that they'd rather see all of them at a glance than just the
// highest-priority one (StatusController.priority(of:)). Unlike the default icon, chips are static
// per state rather than frame-animated: the whole grid just gets redrawn on each 0.4s poll tick,
// which is far cheaper than N independent per-tile spinner timers.
enum TileIconRenderer {
    static let chipHeight: CGFloat = 15
    static let imageHeight: CGFloat = 18
    static let gap: CGFloat = 3
    static let dotDiameter: CGFloat = 10   // plain color-only chip (no label)
    static let hPad: CGFloat = 6           // horizontal padding inside a labeled chip
    static let maxChipWidth: CGFloat = 70  // truncation guard so one long project name can't blow out the menu bar
    static let font = NSFont.monospacedSystemFont(ofSize: 9.5, weight: .semibold)

    // `tiles` should already be ordered and capped by the caller (StatusController owns the
    // recency ordering and the maxTiles setting); `overflowCount` renders as a trailing "+N" chip.
    static func render(tiles: [TileData], overflowCount: Int) -> NSImage {
        var all = tiles
        if overflowCount > 0 {
            all.append(TileData(color: .tertiaryLabelColor, label: "+\(overflowCount)"))
        }
        guard !all.isEmpty else { return dot(color: .tertiaryLabelColor) }  // never collapse to zero width

        let widths = all.map(chipWidth)
        let totalWidth = widths.reduce(0, +) + gap * CGFloat(all.count - 1)
        return NSImage(size: NSSize(width: totalWidth, height: imageHeight), flipped: false) { _ in
            var x: CGFloat = 0
            for (tile, width) in zip(all, widths) {
                drawChip(tile, width: width, at: x)
                x += width + gap
            }
            return true
        }
    }

    private static func chipWidth(_ tile: TileData) -> CGFloat {
        guard !tile.label.isEmpty else { return dotDiameter }
        let w = ceil((tile.label as NSString).size(withAttributes: [.font: font]).width)
        return min(w + hPad * 2, maxChipWidth)
    }

    private static func drawChip(_ tile: TileData, width: CGFloat, at x: CGFloat) {
        let y = (imageHeight - chipHeight) / 2
        tile.color.setFill()
        guard !tile.label.isEmpty else {
            // A label-less chip draws as a centered dot rather than a full-width bar, so a run of
            // them reads as discrete indicators instead of one solid stripe.
            let dotRect = NSRect(x: x + (width - dotDiameter) / 2, y: y + (chipHeight - dotDiameter) / 2,
                                  width: dotDiameter, height: dotDiameter)
            NSBezierPath(ovalIn: dotRect).fill()
            return
        }
        let rect = NSRect(x: x, y: y, width: width, height: chipHeight)
        NSBezierPath(roundedRect: rect, xRadius: chipHeight / 2, yRadius: chipHeight / 2).fill()
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byTruncatingTail
        para.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white, .paragraphStyle: para]
        let textRect = NSRect(x: x + 2, y: y + (chipHeight - font.pointSize) / 2 - 1, width: width - 4, height: chipHeight)
        (tile.label as NSString).draw(in: textRect, withAttributes: attrs)
    }

    private static func dot(color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: dotDiameter + 6, height: imageHeight), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: 3, y: (rect.height - dotDiameter) / 2, width: dotDiameter, height: dotDiameter)).fill()
            return true
        }
    }
}
