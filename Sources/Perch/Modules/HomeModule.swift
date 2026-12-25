import SwiftUI

extension PerchModule {
    static func home(_ player: MusicPlayer) -> PerchModule {
        PerchModule(id: "home", title: "Home", symbol: "house.fill", size: CGSize(width: 540, height: 168)) {
            AnyView(HomeView(player: player))
        }
    }
}

/// The clock, joined by the music controls while a player has a song loaded.
private struct HomeView: View {
    let player: MusicPlayer

    var body: some View {
        HStack(spacing: 22) {
            VStack(spacing: 6) {
                clock
                if player.needsPermission {
                    Text("For music, allow Perch in System Settings → Privacy & Security → Automation")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: player.track == nil ? .infinity : 128)
            if let track = player.track {
                NowPlayingView(player: player, track: track)
                    .transition(.opacity)
            }
        }
        .frame(maxHeight: .infinity)
        .padding(.top, 8)
        .animation(.smooth(duration: 0.3), value: player.track)
        .task { await player.refresh() }
    }

    private var clock: some View {
        let isLarge = player.track == nil
        return TimelineView(.everyMinute) { context in
            VStack(spacing: 2) {
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.system(size: isLarge ? 52 : 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(context.date, format: isLarge ? .dateTime.weekday(.wide).day().month(.wide) : .dateTime.weekday().day().month())
                    .font(.system(size: isLarge ? 14 : 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
    }
}
