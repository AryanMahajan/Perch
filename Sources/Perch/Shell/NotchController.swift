import AppKit
import Observation
import SwiftUI

@Observable
final class NotchState {
    var isExpanded = false
    var notchSize = CGSize.zero
    let model: AppModel
    private var selectedID: String
    private let first: PerchModule

    init?(model: AppModel) {
        let modules = model.modules
        guard let first = modules.first else { return nil }
        self.model = model
        self.first = first
        selectedID = first.id
    }

    /// The visible tabs. The first half goes left of the notch, the rest right.
    var modules: [PerchModule] { model.tabs.visible(model.modules) }

    /// Falls back to the first tab if the selected one gets hidden.
    var selected: PerchModule {
        let modules = modules
        return modules.first { $0.id == selectedID } ?? modules.first ?? first
    }

    var hasTray: Bool { modules.contains { $0.id == PerchModule.trayID } }

    /// What the closed notch shows beside the camera, most important first.
    enum LiveActivity { case none, level, timer }
    var live: LiveActivity {
        if model.levels.current != nil { return .level }
        return model.timer.isRunning ? .timer : .none
    }

    private var liveSideWidth: CGFloat {
        switch live {
        case .none: 0
        case .level: LevelLiveView.sideWidth
        case .timer: FocusLiveView.sideWidth
        }
    }

    var closedSize: CGSize {
        CGSize(width: notchSize.width + liveSideWidth * 2, height: notchSize.height)
    }

    func select(_ id: String) {
        guard selected.id != id, modules.contains(where: { $0.id == id }) else { return }
        selectedID = id
    }

    /// Goes to the next or previous tab, and round again at the ends.
    func selectNext(by step: Int) {
        let modules = modules
        guard let index = modules.firstIndex(where: { $0.id == selected.id }) else { return }
        select(modules[(index + step + modules.count) % modules.count].id)
    }

    var maxPanelSize: CGSize {
        CGSize(width: model.modules.map(\.size.width).max() ?? 0, height: model.modules.map(\.size.height).max() ?? 0)
    }
}

/// Owns the notch window and decides when it opens and closes.
///
/// The window has a fixed size and ignores the mouse unless the pointer is over the open panel,
/// so it never blocks menu bar items or windows underneath.
final class NotchController {
    private static let openDelay = Duration.milliseconds(30)
    private static let closeDelay = Duration.milliseconds(120)
    private static let pollInterval = Duration.milliseconds(16)

    private let state: NotchState
    private let model: AppModel
    private let panel: NotchPanel
    private var geometry: NotchGeometry
    private var mouseMonitor: Any?
    private let dragPasteboard = NSPasteboard(name: .drag)
    /// The drag pasteboard keeps old contents, so a new drag shows up as a change since the last click.
    private var dragCountAtMouseDown: Int
    /// The panel was opened by a file dragged from another app.
    private var isIncomingDrag = false
    private var isMenuOpen = false
    private var swipeMonitor: Any?
    private let swipes = SwipeTracker()
    private var openTask: Task<Void, Never>?
    private var trackingTask: Task<Void, Never>?
    /// Development aid: PERCH_PIN=1 keeps the panel open.
    private let isPinned = ProcessInfo.processInfo.environment["PERCH_PIN"] == "1"

    init?(model: AppModel) {
        guard let screen = NotchGeometry.preferredScreen(), let state = NotchState(model: model) else { return nil }
        self.state = state
        self.model = model
        dragCountAtMouseDown = dragPasteboard.changeCount
        geometry = NotchGeometry(screen: screen, maxPanelSize: state.maxPanelSize)
        state.notchSize = geometry.notchSize
        panel = NotchPanel(frame: geometry.windowFrame)

        let host = NSHostingView(rootView: NotchView(state: state))
        host.sizingOptions = []
        host.safeAreaRegions = []
        panel.contentView = DropContainerView(content: host, state: state, tray: model.tray)
        panel.setFrame(geometry.windowFrame, display: true)
        panel.orderFrontRegardless()

        // Fires for events sent to other apps, which is all of them while the panel is closed.
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .leftMouseDragged]) { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.handleMouse(type) }
        }
        swipeMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            nonisolated(unsafe) let event = event
            let isSwipe = MainActor.assumeIsolated { self?.handleScroll(event) ?? false }
            return isSwipe ? nil : event
        }
        // An open context menu can extend past the panel, which must not close underneath it.
        for (name, isOpen) in [(NSMenu.didBeginTrackingNotification, true), (NSMenu.didEndTrackingNotification, false)] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.isMenuOpen = isOpen }
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }

        if isPinned { open() }
    }

    private func handleMouse(_ type: NSEvent.EventType) {
        switch type {
        case .leftMouseDown: dragCountAtMouseDown = dragPasteboard.changeCount
        case .leftMouseDragged: fileDragged()
        default: pointerMoved()
        }
    }

    /// Swiping sideways on Home switches between players.
    private func handleScroll(_ event: NSEvent) -> Bool {
        guard event.window === panel, state.isExpanded, state.selected.id == PerchModule.homeID,
              state.model.music.players.count > 1 else { return false }
        return swipes.handle(event, player: state.model.music)
    }

    /// Opens the tray when a file is dragged up to the notch.
    private func fileDragged() {
        guard !state.isExpanded, state.hasTray, geometry.isNearNotch(NSEvent.mouseLocation),
              dragPasteboard.changeCount != dragCountAtMouseDown,
              dragPasteboard.types?.contains(.fileURL) == true else { return }
        isIncomingDrag = true
        state.select(PerchModule.trayID)
        open()
    }

    private func pointerMoved() {
        guard !state.isExpanded else { return }
        guard geometry.contains(NSEvent.mouseLocation, size: state.closedSize) else {
            openTask?.cancel()
            openTask = nil
            return
        }
        guard openTask == nil else { return }
        // The short delay avoids opening when the pointer only passes through.
        openTask = Task { [weak self] in
            try? await Task.sleep(for: Self.openDelay)
            guard !Task.isCancelled, let self else { return }
            openTask = nil
            if geometry.contains(NSEvent.mouseLocation, size: state.closedSize) { open() }
        }
    }

    private func open() {
        guard !state.isExpanded else { return }
        state.isExpanded = true
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        trackingTask = Task { [weak self] in await self?.trackUntilPointerLeaves() }
    }

    /// Polls only while open: the global monitor doesn't see events over our own window.
    private func trackUntilPointerLeaves() async {
        let clock = ContinuousClock()
        var leftAt: ContinuousClock.Instant?

        while !Task.isCancelled {
            // Ignoring the mouse in the middle of our own drag could cut it off.
            if model.tray.isDraggingOut {
                leftAt = nil
                try? await Task.sleep(for: Self.pollInterval)
                continue
            }
            let inside = geometry.contains(NSEvent.mouseLocation, size: state.selected.size)
            let isMouseDown = NSEvent.pressedMouseButtons != 0
            if !isMouseDown { isIncomingDrag = false }
            // A press that began in the panel, such as a selection rectangle, keeps the mouse until it's released.
            let ignoresMouse = !inside && !(isMouseDown && !isIncomingDrag && !panel.ignoresMouseEvents)
            if panel.ignoresMouseEvents != ignoresMouse { panel.ignoresMouseEvents = ignoresMouse }

            // Don't close in the middle of a drag that started in the panel, or of typing a task.
            let isTyping = panel.isKeyWindow && !model.todos.draft.isEmpty
            if inside || isTyping || isPinned || isMenuOpen || (isMouseDown && !isIncomingDrag) {
                leftAt = nil
            } else if let since = leftAt {
                if clock.now - since >= Self.closeDelay {
                    close()
                    return
                }
            } else {
                leftAt = clock.now
            }
            try? await Task.sleep(for: Self.pollInterval)
        }
    }

    private func close() {
        trackingTask?.cancel()
        trackingTask = nil
        panel.ignoresMouseEvents = true
        if panel.isKeyWindow {
            // Hands the keyboard back to the app you were using.
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
        state.isExpanded = false
    }

    private func screensChanged() {
        guard let screen = NotchGeometry.preferredScreen() else { return }
        geometry = NotchGeometry(screen: screen, maxPanelSize: state.maxPanelSize)
        state.notchSize = geometry.notchSize
        panel.setFrame(geometry.windowFrame, display: true)
        panel.orderFrontRegardless()
    }
}
