import AppKit

/// Where the notch is, and the areas Perch occupies around it (AppKit screen coordinates).
struct NotchGeometry {
    /// Transparent margin around the expanded panel, so its shadow isn't clipped.
    static let shadowMargin: CGFloat = 40

    let screenFrame: CGRect
    let notchSize: CGSize
    /// Large enough for the biggest tab. The window never resizes, only what is drawn in it.
    let maxPanelSize: CGSize

    init(screen: NSScreen, maxPanelSize: CGSize) {
        self.maxPanelSize = maxPanelSize
        screenFrame = screen.frame
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            notchSize = CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top)
        } else {
            // No physical notch: draw one the height of the menu bar.
            notchSize = CGSize(width: 185, height: max(24, screen.frame.maxY - screen.visibleFrame.maxY))
        }
    }

    /// The display with a real notch, or the main display if there isn't one.
    static func preferredScreen() -> NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    var windowFrame: CGRect {
        topCentered(CGSize(
            width: maxPanelSize.width + Self.shadowMargin * 2,
            height: maxPanelSize.height + Self.shadowMargin
        ))
    }

    /// Whether the point is over a panel of the given size, or over the notch itself if nil.
    func contains(_ point: CGPoint, panelSize: CGSize? = nil) -> Bool {
        var area = topCentered(panelSize ?? notchSize)
        // At the very top of the screen the pointer sits on maxY, which CGRect.contains excludes.
        area.size.height += 2
        return area.contains(point)
    }

    /// A more forgiving target around the notch, for opening it while dragging a file.
    func isNearNotch(_ point: CGPoint) -> Bool {
        var area = topCentered(CGSize(width: notchSize.width + 60, height: notchSize.height + 16))
        area.size.height += 2
        return area.contains(point)
    }

    private func topCentered(_ size: CGSize) -> CGRect {
        CGRect(x: screenFrame.midX - size.width / 2, y: screenFrame.maxY - size.height,
               width: size.width, height: size.height)
    }
}
