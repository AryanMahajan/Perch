import AppKit
import OSLog
import SwiftUI

private let logger = Logger(subsystem: "local.perch.app", category: "tray")

/// Transparent layer over a tray item: click to select, drag it out, double-click to open, right-click for more.
/// Dragging or right-clicking a selected item acts on the whole selection.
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
    /// Clicking a file that's already selected waits for the button to come up, in case it's the start of a drag.
    private var selectOnMouseUp: (() -> Void)?

    private var isSelected: Bool { store.selection.contains(item.id) }
    /// What an action on this file applies to.
    private var targets: [TrayItem] { isSelected ? store.arranged.filter { store.selection.contains($0.id) } : [item] }
    private var targetURLs: [URL] { targets.filter { !$0.isMissing }.map(\.url) }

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
        selectOnMouseUp = nil
        let id = item.id
        if event.modifierFlags.contains(.command) {
            if isSelected { selectOnMouseUp = { [store] in store.toggleSelection(id) } } else { store.toggleSelection(id) }
        } else if event.modifierFlags.contains(.shift) {
            store.extendSelection(to: id)
        } else if event.clickCount == 2 {
            if !item.isMissing { NSWorkspace.shared.open(item.url) }
        } else if isSelected {
            selectOnMouseUp = { [store] in store.selectOnly(id) }
        } else {
            store.selectOnly(id)
        }
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownEvent = nil
        selectOnMouseUp?()
        selectOnMouseUp = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownEvent, !item.isMissing else { return }
        let moved = hypot(event.locationInWindow.x - start.locationInWindow.x, event.locationInWindow.y - start.locationInWindow.y)
        guard moved > 4 else { return }
        mouseDownEvent = nil
        selectOnMouseUp = nil

        let point = convert(event.locationInWindow, from: nil)
        // The file under the pointer goes on top of the pile.
        let urls = [item.url] + targetURLs.filter { $0 != item.url }
        let dragItems = urls.enumerated().map { index, url in
            let dragItem = NSDraggingItem(pasteboardWriter: url as NSURL)
            let offset = CGFloat(min(index, 4)) * 5
            dragItem.setDraggingFrame(CGRect(x: point.x - 24 + offset, y: point.y - 24 - offset, width: 48, height: 48),
                                      contents: NSWorkspace.shared.icon(forFile: url.path))
            return dragItem
        }
        beginDraggingSession(with: dragItems, event: start, source: self)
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
        if !isSelected { store.selectOnly(item.id) }
        let menu = NSMenu()
        let urls = targetURLs
        if !urls.isEmpty {
            menu.addItem(withTitle: "Open", action: #selector(openFiles), keyEquivalent: "")
            menu.addItem(withTitle: "Show in Finder", action: #selector(showInFinder), keyEquivalent: "")
            menu.addItem(withTitle: "AirDrop…", action: #selector(airDrop), keyEquivalent: "")
            // Only what every selected file can become.
            let formats = FileConverter.formats(for: urls[0]).filter { format in
                urls.allSatisfy { FileConverter.formats(for: $0).contains(format) }
            }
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
        menu.addItem(withTitle: targets.count > 1 ? "Remove \(targets.count) Items from Tray" : "Remove from Tray", action: #selector(removeFromTray), keyEquivalent: "")
        for entry in menu.items where entry.submenu == nil { entry.target = self }
        return menu
    }

    @objc private func openFiles() { targetURLs.forEach { NSWorkspace.shared.open($0) } }

    @objc private func showInFinder() { NSWorkspace.shared.activateFileViewerSelecting(targetURLs) }
    @objc private func airDrop() { store.airDrop(targetURLs) }
    @objc private func convert(_ sender: NSMenuItem) {
        guard let format = (sender.representedObject as? String).flatMap(FileConverter.Format.init) else { return }
        let urls = targetURLs
        Task { [store] in await store.convert(urls, to: format) }
    }

    @objc private func removeFromTray() { store.remove(Set(targets.map(\.id))) }
}
