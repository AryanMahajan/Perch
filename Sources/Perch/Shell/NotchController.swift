import AppKit
import Observation
import SwiftUI

@Observable
final class NotchState {
    var isExpanded = false
    var notchSize = CGSize.zero
    let modules: [PerchModule]
    var selected: PerchModule

    init?(modules: [PerchModule]) {
        guard let first = modules.first else { return nil }
        self.modules = modules
        selected = first
    }

    var maxPanelSize: CGSize {
        CGSize(width: modules.map(\.size.width).max() ?? 0, height: modules.map(\.size.height).max() ?? 0)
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
    private let panel: NotchPanel
    private var geometry: NotchGeometry
    private var mouseMonitor: Any?
    private var openTask: Task<Void, Never>?
    private var trackingTask: Task<Void, Never>?
    /// Development aid: PERCH_PIN=1 keeps the panel open.
    private let isPinned = ProcessInfo.processInfo.environment["PERCH_PIN"] == "1"

    init?(modules: [PerchModule]) {
        guard let screen = NotchGeometry.preferredScreen(), let state = NotchState(modules: modules) else { return nil }
        self.state = state
        geometry = NotchGeometry(screen: screen, maxPanelSize: state.maxPanelSize)
        state.notchSize = geometry.notchSize
        panel = NotchPanel(frame: geometry.windowFrame)

        let host = NSHostingView(rootView: NotchView(state: state))
        host.sizingOptions = []
        host.safeAreaRegions = []
        panel.contentView = host
        panel.setFrame(geometry.windowFrame, display: true)
        panel.orderFrontRegardless()

        // Fires for events sent to other apps, which is all of them while the panel is closed.
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }

        if isPinned { open() }
    }

    private func pointerMoved() {
        guard !state.isExpanded else { return }
        guard geometry.contains(NSEvent.mouseLocation) else {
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
            if geometry.contains(NSEvent.mouseLocation) { open() }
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
            let inside = geometry.contains(NSEvent.mouseLocation, panelSize: state.selected.size)
            if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }

            // Don't close in the middle of a drag that started in the panel.
            if inside || isPinned || NSEvent.pressedMouseButtons != 0 {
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
        if panel.isKeyWindow { panel.resignKey() }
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
