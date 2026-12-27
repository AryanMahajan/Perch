import AppKit

/// Root view of the notch window. Receives files dropped anywhere on the open panel.
final class DropContainerView: NSView {
    private let state: NotchState
    private let tray: TrayStore

    init(content: NSView, state: NotchState, tray: TrayStore) {
        self.state = state
        self.tray = tray
        super.init(frame: content.frame)
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { update(sender) }
    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { update(sender) }
    override func draggingExited(_ sender: (any NSDraggingInfo)?) { tray.dropZone = nil }
    override func draggingEnded(_ sender: any NSDraggingInfo) { tray.dropZone = nil }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let zone = zone(at: sender.draggingLocation)
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL],
              !urls.isEmpty else { return false }
        switch zone {
        case .tray:
            tray.add(urls)
        case .airDrop:
            // Let the drag finish before the AirDrop window takes over.
            Task { tray.airDrop(urls) }
        }
        return true
    }

    private func update(_ sender: any NSDraggingInfo) -> NSDragOperation {
        // Ignore files dragged out of the tray itself.
        guard state.isExpanded, state.hasTray, !(sender.draggingSource is FileDragNSView) else { return [] }
        // Never accept a move: the source app might delete its file, and the tray only keeps a reference.
        guard let operation = [NSDragOperation.copy, .link, .generic].first(where: sender.draggingSourceOperationMask.contains) else { return [] }
        state.select(PerchModule.trayID)
        let zone = zone(at: sender.draggingLocation)
        if tray.dropZone != zone { tray.dropZone = zone }
        return operation
    }

    private func zone(at windowPoint: CGPoint) -> TrayStore.DropZone {
        let panelRight = bounds.midX + state.selected.size.width / 2
        return convert(windowPoint, from: nil).x > panelRight - TrayView.airDropWidth ? .airDrop : .tray
    }
}
