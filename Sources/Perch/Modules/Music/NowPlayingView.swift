import SwiftUI

struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().scaledToFill().transition(.opacity)
            } else {
                Rectangle().fill(.white.opacity(0.13))
                Image(systemName: "music.note").font(.system(size: size * 0.4)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: radius))
        .animation(.smooth(duration: 0.3), value: image)
        .accessibilityHidden(true)
    }
}

/// Artwork, a seekable progress bar and playback controls.
struct NowPlayingView: View {
    let player: MusicPlayer
    let track: MusicPlayer.Track

    var body: some View {
        HStack(spacing: 16) {
            Button { player.openPlayer() } label: { ArtworkView(image: player.artwork ?? player.appIcon, size: 104, radius: 14) }
                .buttonStyle(.pressable)
                .help("Open \(player.appName ?? "app")")
            VStack(alignment: .leading, spacing: 5) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title).font(.system(size: 15, weight: .semibold))
                    Text([track.artist, player.appName ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .contentTransition(.opacity)
                progress
                HStack(spacing: 10) {
                    control("backward.fill", "Previous") { player.previous() }
                    control(player.isPlaying ? "pause.fill" : "play.fill", player.isPlaying ? "Pause" : "Play") { player.playPause() }
                    control("forward.fill", "Next") { player.next() }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var progress: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !player.isPlaying)) { _ in
            let position = player.currentPosition()
            let isScrubbing = player.scrubPosition != nil
            VStack(spacing: 0) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.18))
                        Capsule().fill(.white)
                            .frame(width: proxy.size.width * (track.duration > 0 ? position / track.duration : 0))
                            .animation(isScrubbing ? nil : .linear(duration: player.isPlaying ? 1 : 0.2), value: position)
                    }
                    .frame(height: isScrubbing ? 8 : 5)
                    .frame(maxHeight: .infinity)
                    .animation(.smooth(duration: 0.2), value: isScrubbing)
                    // Taller than the bar looks, so it's easy to grab.
                    .contentShape(.rect)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { player.scrub(to: $0.location.x / proxy.size.width) }
                            .onEnded { _ in player.finishScrubbing() }
                    )
                }
                .frame(height: 14)
                .accessibilityLabel("Song position")
                .accessibilityValue(FocusTimer.text(position))
                HStack {
                    Text(FocusTimer.text(position.rounded(.down)))
                    Spacer()
                    Text(track.duration > 0 ? FocusTimer.text(track.duration) : "")
                }
                .font(.system(size: 10))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }
        }
    }

    private func control(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 48, height: 30)
                .background(.white.opacity(0.13), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.pressable)
        .help(title)
        .accessibilityLabel(title)
    }
}
