import AppKit
import Observation

/// Pomodoro timer. A break starts by itself after a focus session; the next focus session waits for you.
@Observable
final class FocusTimer {
    enum Phase {
        case focus, rest
        var title: String { self == .focus ? "Focus" : "Break" }
        var symbol: String { self == .focus ? "timer" : "cup.and.saucer.fill" }
        fileprivate var defaultsKey: String { self == .focus ? "focusMinutes" : "breakMinutes" }
    }

    private(set) var phase = Phase.focus
    /// Set while running. Wall-clock time, so it stays right if the Mac sleeps.
    private(set) var endDate: Date?
    private(set) var completedSessions = 0
    /// Time left while paused or not started.
    private var pausedRemaining: TimeInterval

    private var focusLength: TimeInterval
    private var restLength: TimeInterval
    /// Where chosen lengths are saved. Nil keeps them in memory only.
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let onPhaseEnd: () -> Void
    @ObservationIgnored private var countdown: Task<Void, Never>?

    private static let minuteRange = 1...120

    /// Uses the lengths saved earlier, or 25 and 5 minutes.
    convenience init(defaults: UserDefaults) {
        func length(_ phase: Phase, fallback: Int) -> TimeInterval {
            let saved = defaults.integer(forKey: phase.defaultsKey)
            return TimeInterval((Self.minuteRange.contains(saved) ? saved : fallback) * 60)
        }
        self.init(focusLength: length(.focus, fallback: 25), restLength: length(.rest, fallback: 5), defaults: defaults)
    }

    init(focusLength: TimeInterval = 25 * 60, restLength: TimeInterval = 5 * 60, defaults: UserDefaults? = nil,
         onPhaseEnd: @escaping () -> Void = { NSSound(named: "Glass")?.play() }) {
        self.focusLength = focusLength
        self.restLength = restLength
        self.defaults = defaults
        self.onPhaseEnd = onPhaseEnd
        pausedRemaining = focusLength
    }

    var isRunning: Bool { endDate != nil }
    var isUntouched: Bool { !isRunning && phase == .focus && pausedRemaining == focusLength }

    /// The length can only change before a phase starts, not halfway through it.
    var canAdjustLength: Bool { !isRunning && pausedRemaining == length(of: phase) }

    func canAdjustLength(longer: Bool) -> Bool { canAdjustLength && adjustedMinutes(longer: longer) != minutes }

    /// Changes the current phase's length in steps of 5 minutes, or 1 minute below 5.
    func adjustLength(longer: Bool) {
        guard canAdjustLength(longer: longer) else { return }
        let new = adjustedMinutes(longer: longer)
        if phase == .focus { focusLength = TimeInterval(new * 60) } else { restLength = TimeInterval(new * 60) }
        pausedRemaining = TimeInterval(new * 60)
        defaults?.set(new, forKey: phase.defaultsKey)
    }

    private var minutes: Int { Int(length(of: phase) / 60) }

    private func adjustedMinutes(longer: Bool) -> Int {
        let new = longer ? (minutes < 5 ? minutes + 1 : minutes + 5) : (minutes <= 5 ? minutes - 1 : minutes - 5)
        return min(max(new, Self.minuteRange.lowerBound), Self.minuteRange.upperBound)
    }

    func remaining(at date: Date = .now) -> TimeInterval {
        endDate.map { max(0, $0.timeIntervalSince(date)) } ?? pausedRemaining
    }

    /// 0 at the start of the phase, 1 at the end.
    func progress(at date: Date = .now) -> Double { 1 - remaining(at: date) / length(of: phase) }

    func toggle() { isRunning ? pause() : start() }

    func start() {
        guard !isRunning else { return }
        let end = Date.now.addingTimeInterval(pausedRemaining)
        endDate = end
        countdown = Task { [weak self] in
            while !Task.isCancelled, end > .now {
                try? await Task.sleep(for: .seconds(max(0.01, end.timeIntervalSinceNow)))
            }
            guard !Task.isCancelled else { return }
            self?.finishPhase()
        }
    }

    func pause() {
        pausedRemaining = remaining()
        stopCountdown()
    }

    /// Moves to the other phase without counting the current one.
    func skip() { enter(phase == .focus ? .rest : .focus, running: isRunning) }

    func reset() { enter(.focus, running: false) }

    private func finishPhase() {
        let wasFocus = phase == .focus
        if wasFocus { completedSessions += 1 }
        enter(wasFocus ? .rest : .focus, running: wasFocus)
        onPhaseEnd()
    }

    private func enter(_ next: Phase, running: Bool) {
        stopCountdown()
        phase = next
        pausedRemaining = length(of: next)
        if running { start() }
    }

    private func stopCountdown() {
        countdown?.cancel()
        countdown = nil
        endDate = nil
    }

    private func length(of phase: Phase) -> TimeInterval { phase == .focus ? focusLength : restLength }

    static func text(_ remaining: TimeInterval) -> String {
        let seconds = Int(remaining.rounded(.up))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
