import SwiftUI

extension PerchModule {
    static func music(_ player: MusicPlayer) -> PerchModule {
        PerchModule(id: "music", title: "Music", symbol: "music.note", size: CGSize(width: 500, height: 176)) {
            AnyView(MusicView(player: player))
        }
    }
}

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

private struct MusicView: View {
    let player: MusicPlayer

    var body: some View {
        Group {
            if player.needsPermission {
                message("Perch isn't allowed to control your music app.",
                        "System Settings → Privacy & Security → Automation → Perch")
            } else if let track = player.track {
                nowPlaying(track)
            } else {
                VStack(spacing: 10) {
                    Text("Nothing playing").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                    Button("Open \(player.source?.name ?? "Spotify")") { player.openPlayer() }
                        .buttonStyle(.pressable)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(.white.opacity(0.13), in: .capsule)
                }
            }
        }
        .padding(.top, 10)
        .animation(.smooth(duration: 0.3), value: player.track)
        .task { await player.refresh() }
    }

    private func message(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.system(size: 13, weight: .medium))
            Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }

    private func nowPlaying(_ track: MusicPlayer.Track) -> some View {
        HStack(spacing: 18) {
            Button { player.openPlayer() } label: { ArtworkView(image: player.artwork, size: 108, radius: 14) }
                .buttonStyle(.pressable)
                .help("Open \(player.source?.name ?? "player")")
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title).font(.system(size: 15, weight: .semibold))
                    Text(track.artist).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .contentTransition(.opacity)
                progress(track)
                HStack(spacing: 10) {
                    control("backward.fill", "Previous") { player.previous() }
                    control(player.isPlaying ? "pause.fill" : "play.fill", player.isPlaying ? "Pause" : "Play") { player.playPause() }
                    control("forward.fill", "Next") { player.next() }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func progress(_ track: MusicPlayer.Track) -> some View {
        TimelineView(.animation(minimumInterval: 1, paused: !player.isPlaying)) { _ in
            let position = player.currentPosition()
            VStack(spacing: 3) {
                GeometryReader { proxy in
                    Capsule().fill(.white.opacity(0.18))
                    Capsule().fill(.white)
                        .frame(width: proxy.size.width * (track.duration > 0 ? position / track.duration : 0))
                        .animation(.linear(duration: player.isPlaying ? 1 : 0.2), value: position)
                }
                .frame(height: 4)
                HStack {
                    Text(FocusTimer.text(position.rounded(.down)))
                    Spacer()
                    Text(FocusTimer.text(track.duration))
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

/// Beside the closed notch while music plays. Widens to name the song for a moment when it changes.
struct MusicLiveView: View {
    let player: MusicPlayer
    let notchWidth: CGFloat

    static func sideWidth(announcing: Bool) -> CGFloat { announcing ? 150 : 38 }

    var body: some View {
        let side = Self.sideWidth(announcing: player.isAnnouncing)
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                ArtworkView(image: player.artwork, size: 20, radius: 5)
                if player.isAnnouncing {
                    Text(player.track?.title ?? "").fontWeight(.semibold).transition(.opacity)
                }
            }
            .padding(.leading, 9)
            .frame(width: side, alignment: .leading)
            Color.clear.frame(width: notchWidth)
            HStack(spacing: 7) {
                if player.isAnnouncing {
                    Text(player.track?.artist ?? "").foregroundStyle(.secondary).transition(.opacity)
                }
                // Still on purpose: a moving one would keep the processor busy for as long as music plays.
                Image(systemName: "waveform").foregroundStyle(.secondary)
            }
            .padding(.trailing, 11)
            .frame(width: side, alignment: .trailing)
        }
        .font(.system(size: 11))
        .lineLimit(1)
    }
}
