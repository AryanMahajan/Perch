import AppKit
import SwiftUI

/// Fixed positions in the tray, so the selection rectangle knows which files it touches.
enum TrayGrid {
    static let columns = 4
    static let tile = CGSize(width: 88, height: 68)
    static let spacing: CGFloat = 4
    static let padding = CGSize(width: 12, height: 8)

    static func frame(at index: Int) -> CGRect {
        CGRect(
            x: padding.width + CGFloat(index % columns) * (tile.width + spacing),
            y: padding.height + CGFloat(index / columns) * (tile.height + spacing),
            width: tile.width, height: tile.height
        )
    }

    /// The part of a tile that's drawn. Starting a drag beside it draws a selection rectangle instead.
    static let contentWidth: CGFloat = 76

    static func indices(in rect: CGRect, count: Int) -> [Int] {
        (0..<count).filter { frame(at: $0).insetBy(dx: (tile.width - contentWidth) / 2, dy: 0).intersects(rect) }
    }
}

/// Empty space behind the files. Click it to deselect, or drag to draw a selection rectangle.
struct MarqueeArea: NSViewRepresentable {
    let onBegin: (_ isAdding: Bool) -> Void
    let onChange: (CGRect) -> Void
    let onEnd: () -> Void

    func makeNSView(context: Context) -> MarqueeNSView { MarqueeNSView(area: self) }
    func updateNSView(_ view: MarqueeNSView, context: Context) { view.area = self }
}

final class MarqueeNSView: NSView {
    var area: MarqueeArea
    private var start: CGPoint?

    init(area: MarqueeArea) {
        self.area = area
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    // Same direction as SwiftUI and TrayGrid.
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
        area.onBegin(!event.modifierFlags.isDisjoint(with: [.command, .shift]))
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        autoscroll(with: event)
        let point = convert(event.locationInWindow, from: nil)
        let rect = CGRect(x: min(start.x, point.x), y: min(start.y, point.y), width: abs(point.x - start.x), height: abs(point.y - start.y))
        area.onChange(rect.intersection(bounds))
    }

    override func mouseUp(with event: NSEvent) {
        start = nil
        area.onEnd()
    }
}
