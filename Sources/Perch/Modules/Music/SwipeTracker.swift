import AppKit

/// Turns two-finger trackpad scrolling into sideways swipes. Ignores vertical scrolling and mouse wheels.
final class SwipeTracker {
    private enum Axis { case undecided, horizontal, vertical }

    private var axis = Axis.undecided
    private var x: CGFloat = 0
    private var y: CGFloat = 0
    private var speed: CGFloat = 0

    /// True if the event was part of a swipe.
    func handle(_ event: NSEvent, player: MusicPlayer) -> Bool {
        // Deltas follow the content. This makes them follow the fingers whatever the scroll direction setting is.
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        return handle(phase: event.phase, isMomentum: !event.momentumPhase.isEmpty,
                      deltaX: event.scrollingDeltaX * sign, deltaY: event.scrollingDeltaY, player: player)
    }

    func handle(phase: NSEvent.Phase, isMomentum: Bool, deltaX: CGFloat, deltaY: CGFloat, player: MusicPlayer) -> Bool {
        // The scrolling that continues after the fingers lift must not count as another swipe.
        if isMomentum { return axis == .horizontal }
        if phase.contains(.began) { (axis, x, y, speed) = (.undecided, 0, 0, 0) }
        if phase.contains(.began) || phase.contains(.changed) {
            x += deltaX
            y += deltaY
            speed = deltaX
            if axis == .undecided, hypot(x, y) > 4 { axis = abs(x) > abs(y) ? .horizontal : .vertical }
            guard axis == .horizontal else { return false }
            player.swipe(to: x)
            return true
        }
        if phase.contains(.ended) || phase.contains(.cancelled), axis == .horizontal {
            player.endSwipe(offset: phase.contains(.cancelled) ? 0 : x, speed: speed)
            return true
        }
        return false
    }
}
