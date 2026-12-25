import AppKit
import SwiftUI

/// Transparent layer over a tray item: drag it out, double-click to open, right-click for more.
struct FileDragView: NSViewRepresentable {
    let item: TrayItem
    let store: TrayStore

    func makeNSView(context: Context) -> FileDragNSView { FileDragNSView(item: item, store: store) }
    func updateNSView(_ view: FileDragNSView, context: Context) { view.item = item }
}

final class FileDragNSView: NSView, NSDraggingSource {
    var item: TrayItem
    private let store: TrayStore
    private var mouseDownEvent: NSEvent?

    init(item: TrayItem, store: TrayStore) {
        self.item = item
        self.store = store
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
        if event.clickCount == 2 { openFile() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownEvent, !item.isMissing else { return }
        let moved = hypot(event.locationInWindow.x - start.locationInWindow.x, event.locationInWindow.y - start.locationInWindow.y)
        guard moved > 4 else { return }
        mouseDownEvent = nil

        let dragItem = NSDraggingItem(pasteboardWriter: item.url as NSURL)
        let point = convert(event.locationInWindow, from: nil)
        dragItem.setDraggingFrame(CGRect(x: point.x - 24, y: point.y - 24, width: 48, height: 48),
                                  contents: NSWorkspace.shared.icon(forFile: item.url.path))
        beginDraggingSession(with: [dragItem], event: start, source: self)
    }

    /// Same choices as dragging from a Finder window, where the destination decides between move and copy.
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .link, .generic] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        store.refresh()
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        if !item.isMissing {
            menu.addItem(withTitle: "Open", action: #selector(openFile), keyEquivalent: "")
            menu.addItem(withTitle: "Show in Finder", action: #selector(showInFinder), keyEquivalent: "")
            menu.addItem(withTitle: "AirDrop…", action: #selector(airDrop), keyEquivalent: "")
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: "Remove from Tray", action: #selector(removeFromTray), keyEquivalent: "")
        menu.items.forEach { $0.target = self }
        return menu
    }

    @objc private func openFile() {
        if !item.isMissing { NSWorkspace.shared.open(item.url) }
    }

    @objc private func showInFinder() { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
    @objc private func airDrop() { store.airDrop([item.url]) }
    @objc private func removeFromTray() { store.remove(item.id) }
}
