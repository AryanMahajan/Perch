import SwiftUI

/// A square picture. Video thumbnails are wide, so they're shown whole over a blurred copy of themselves.
/// That also keeps them sharper: browsers only share small ones, and filling the square would enlarge them more.
struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat

    /// Album covers that are a few pixels off square still fill it.
    static func fills(_ size: CGSize) -> Bool {
        guard size.width > 0, size.height > 0 else { return true }
        return (0.9...1.1).contains(size.width / size.height)
    }

    var body: some View {
        ZStack {
            if let image {
                Group {
                    if Self.fills(image.size) {
                        Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
                    } else {
                        Image(nsImage: image).resizable().scaledToFill()
                            .frame(width: size, height: size)
                            .blur(radius: size * 0.12, opaque: true)
                            .overlay(.black.opacity(0.3))
                        Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                    }
                }
                .transition(.opacity)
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

/// The selected player. Swipe sideways with two fingers to change it.
struct NowPlayingView: View {
    let player: MusicPlayer

    var body: some View {
        ZStack {
            if let current = player.current {
                PlayerCard(player: player, current: current)
                    .id(current.id)
                    .transition(.asymmetric(
                        insertion: .move(edge: player.direction > 0 ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: player.direction > 0 ? .leading : .trailing).combined(with: .opacity)
                    ))
            }
        }
        .offset(x: player.swipeOffset)
        .frame(maxWidth: .infinity)
        .clipped()
        .contentShape(.rect)
        .animation(.smooth(duration: 0.28), value: player.selectedID)
    }
}

/// One icon per player, to show there's more than one and switch with a click.
struct PlayerSwitcher: View {
    let player: MusicPlayer

    var body: some View {
        HStack(spacing: 6) {
            ForEach(player.players) { item in
                let isSelected = item.id == player.selectedID
                Button { player.select(item.id) } label: {
                    Group {
                        if let icon = item.icon { Image(nsImage: icon).resizable() } else { Image(systemName: "music.note") }
                    }
                    .frame(width: 20, height: 20)
                    .padding(4)
                    .background(.white.opacity(isSelected ? 0.2 : 0), in: .rect(cornerRadius: 8))
                    .opacity(isSelected ? 1 : 0.5)
                    .contentShape(.rect)
                }
                .buttonStyle(.pressable)
                .help("\(item.name): \(item.track.title)")
                .accessibilityLabel(item.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .animation(.smooth(duration: 0.25), value: player.selectedID)
    }
}

/// Artwork, a seekable progress bar and playback controls.
private struct PlayerCard: View {
    let player: MusicPlayer
    let current: MusicPlayer.Player

    private var track: MusicPlayer.Track { current.track }

    var body: some View {
        HStack(spacing: 16) {
            Button { player.openPlayer() } label: { ArtworkView(image: current.artwork ?? current.icon, size: 104, radius: 14) }
                .buttonStyle(.pressable)
                .help("Open \(current.name)")
            VStack(alignment: .leading, spacing: 5) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title).font(.system(size: 15, weight: .semibold))
                    Text([track.artist, current.name].filter { !$0.isEmpty }.joined(separator: " · ")).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .contentTransition(.opacity)
                .help([track.title, track.artist].filter { !$0.isEmpty }.joined(separator: "\n"))
                progress
                Group {
                    if current.canControl {
                        HStack(spacing: 10) {
                            control("backward.fill", "Previous") { player.previous() }.disabled(!current.canGoPrevious)
                            control(current.isPlaying ? "pause.fill" : "play.fill", current.isPlaying ? "Pause" : "Play") { player.playPause() }
                            control("forward.fill", "Next") { player.next() }.disabled(!current.canGoNext)
                        }
                    } else {
                        Button { player.openPlayer() } label: {
                            Text("Open \(current.name)")
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 16)
                                .frame(height: 30)
                                .background(.white.opacity(0.13), in: .capsule)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(.pressable)
                        .help("macOS only lets Perch control \(current.name) when it was the last app to play")
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var progress: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !current.isPlaying)) { _ in
            let position = player.currentPosition()
            let isScrubbing = player.scrubPosition != nil
            VStack(spacing: 0) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.18))
                        Capsule().fill(.white)
                            .frame(width: proxy.size.width * (track.duration > 0 ? position / track.duration : 0))
                            .animation(isScrubbing ? nil : .linear(duration: current.isPlaying ? 1 : 0.2), value: position)
                    }
                    .frame(height: isScrubbing ? 8 : 5)
                    // Keeps the slow bar animation from also applying to the card sliding in.
                    .geometryGroup()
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
