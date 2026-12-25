import AppKit
import OSLog
import SwiftUI

private let logger = Logger(subsystem: "local.perch.app", category: "tray")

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

    /// Copy only, so the original always stays where it is.
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        store.isDraggingOut = true
        logger.notice("Drag out began")
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        store.isDraggingOut = false
        // 0 means nothing accepted the drop, 1 copy, 2 link, 4 generic, 16 move.
        logger.notice("Drag out ended, operation \(operation.rawValue, privacy: .public)")
        store.refresh()
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        if !item.isMissing {
            menu.addItem(withTitle: "Open", action: #selector(openFile), keyEquivalent: "")
            menu.addItem(withTitle: "Show in Finder", action: #selector(showInFinder), keyEquivalent: "")
            menu.addItem(withTitle: "AirDrop…", action: #selector(airDrop), keyEquivalent: "")
            let formats = FileConverter.formats(for: item.url)
            if !formats.isEmpty {
                let submenu = NSMenu()
                for format in formats {
                    let entry = submenu.addItem(withTitle: format.rawValue, action: #selector(convert(_:)), keyEquivalent: "")
                    entry.representedObject = format.rawValue
                    entry.target = self
                }
                menu.addItem(withTitle: "Convert to", action: nil, keyEquivalent: "").submenu = submenu
            }
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: "Remove from Tray", action: #selector(removeFromTray), keyEquivalent: "")
        for entry in menu.items where entry.submenu == nil { entry.target = self }
        return menu
    }

    @objc private func openFile() {
        if !item.isMissing { NSWorkspace.shared.open(item.url) }
    }

    @objc private func showInFinder() { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
    @objc private func airDrop() { store.airDrop([item.url]) }
    @objc private func convert(_ sender: NSMenuItem) {
        guard let format = (sender.representedObject as? String).flatMap(FileConverter.Format.init) else { return }
        let url = item.url
        Task { [store] in await store.convert(url, to: format) }
    }

    @objc private func removeFromTray() { store.remove(item.id) }
}
