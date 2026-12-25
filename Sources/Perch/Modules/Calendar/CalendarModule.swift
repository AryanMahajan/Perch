import SwiftUI

extension PerchModule {
    static func calendar(_ store: CalendarStore) -> PerchModule {
        PerchModule(id: "calendar", title: "Calendar", symbol: "calendar", size: CGSize(width: 500, height: 226)) {
            AnyView(CalendarView(store: store))
        }
    }
}

struct CalendarView: View {
    let store: CalendarStore

    var body: some View {
        Group {
            switch store.access {
            case .notAsked:
                VStack(spacing: 10) {
                    Text("See your next events here").font(.system(size: 14, weight: .semibold))
                    Text("Perch only reads your calendar. It never changes it.").font(.system(size: 11)).foregroundStyle(.secondary)
                    Button("Allow access") { Task { await store.requestAccess() } }
                        .buttonStyle(.pressable)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 18)
                        .frame(height: 30)
                        .background(.white.opacity(0.18), in: .capsule)
                }
            case .denied:
                VStack(spacing: 4) {
                    Text("Perch can't read your calendar").font(.system(size: 13, weight: .medium))
                    Text("System Settings → Privacy & Security → Calendars → Perch → Full Access")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            case .allowed:
                EventList(events: store.events)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 8)
        .task {
            while !Task.isCancelled {
                store.refresh()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}

struct EventList: View {
    let events: [CalendarEvent]

    private var days: [(day: Date, events: [CalendarEvent])] {
        let today = Calendar.current.startOfDay(for: .now)
        // Events that began on an earlier day are listed under today.
        return Dictionary(grouping: events) { max(Calendar.current.startOfDay(for: $0.start), today) }
            .sorted { $0.key < $1.key }
            .map { (day: $0.key, events: $0.value) }
    }

    var body: some View {
        if events.isEmpty {
            Text("Nothing in the next 7 days").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(days, id: \.day) { group in
                        Text(title(group.day)).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.top, 4)
                        ForEach(group.events) { row($0) }
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }

    private func title(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInTomorrow(day) { return "Tomorrow" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    private func row(_ event: CalendarEvent) -> some View {
        HStack(spacing: 10) {
            Capsule().fill(Color(nsColor: event.color)).frame(width: 4, height: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(event.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Text(time(event)).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if let url = event.joinURL {
                Button("Join") { NSWorkspace.shared.open(url) }
                    .buttonStyle(.pressable)
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 22)
                    .background(.green.opacity(0.75), in: .capsule)
                    .help(url.host() ?? "")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 36)
        .background(.white.opacity(0.07), in: .rect(cornerRadius: 9))
    }

    private func time(_ event: CalendarEvent) -> String {
        if event.isAllDay { return "All day" }
        let range = "\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))"
        let minutes = Int((event.start.timeIntervalSinceNow / 60).rounded(.up))
        if event.start <= .now { return "Now · \(range)" }
        return minutes <= 60 ? "In \(minutes) min · \(range)" : range
    }
}
