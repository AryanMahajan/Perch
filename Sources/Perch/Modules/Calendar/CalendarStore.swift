import AppKit
import EventKit
import Observation

struct CalendarEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: NSColor
    let joinURL: URL?
}

/// Reads the next week of events from macOS Calendar. Never changes anything.
@Observable
final class CalendarStore {
    enum Access { case notAsked, allowed, denied }

    private(set) var access = Access.notAsked
    private(set) var events: [CalendarEvent] = []

    @ObservationIgnored private let store = EKEventStore()

    init() {
        updateAccess()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func requestAccess() async {
        // Without this the prompt can open behind other windows, because Perch is a background app.
        NSApp.activate()
        _ = try? await store.requestFullAccessToEvents()
        refresh()
    }

    func refresh() {
        updateAccess()
        guard access == .allowed else { return }
        let now = Date.now
        guard let end = Calendar.current.date(byAdding: .day, value: 7, to: Calendar.current.startOfDay(for: now)) else { return }
        let found = store.events(matching: store.predicateForEvents(withStart: now, end: end, calendars: nil))
            .filter { $0.endDate > now && $0.status != .canceled }
            .sorted { ($0.startDate, $0.isAllDay ? 0 : 1) < ($1.startDate, $1.isAllDay ? 0 : 1) }
            .prefix(20)
            .map { event in
                CalendarEvent(
                    // Repeating events share an identifier, so add the start time.
                    id: "\(event.calendarItemIdentifier)-\(event.startDate.timeIntervalSince1970)",
                    title: event.title ?? "Untitled", start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
                    color: event.calendar?.color ?? .systemGray,
                    joinURL: Self.meetingLink(in: [event.url?.absoluteString, event.location, event.notes])
                )
            }
        if Array(found) != events { events = Array(found) }
    }

    private func updateAccess() {
        access = switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .allowed
        case .notDetermined: .notAsked
        default: .denied
        }
    }

    /// Finds a Zoom, Google Meet, Teams or Webex link. The host is matched in full, so look-alike sites aren't offered.
    static func meetingLink(in fields: [String?]) -> URL? {
        let pattern = #"https://(?:(?:[\w-]+\.)*zoom\.us/(?:j|my|w|s)/|meet\.google\.com/|teams\.microsoft\.com/(?:l/meetup-join|meet)/|teams\.live\.com/meet/|(?:[\w-]+\.)+webex\.com/)[^\s<>"')\]]*"#
        for field in fields.compactMap({ $0 }) {
            if let range = field.range(of: pattern, options: [.regularExpression, .caseInsensitive]),
               let url = URL(string: String(field[range])) { return url }
        }
        return nil
    }
}
