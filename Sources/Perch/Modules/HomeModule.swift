import SwiftUI

extension PerchModule {
    static let home = PerchModule(id: "home", title: "Home", symbol: "house.fill", size: CGSize(width: 440, height: 150)) { AnyView(HomeView()) }
}

private struct HomeView: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(spacing: 2) {
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.system(size: 52, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
