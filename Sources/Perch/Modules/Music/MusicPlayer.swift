import AppKit
import Observation

/// What's playing on this Mac, from any app, and controls for it.
///
/// `SystemNowPlaying` is the main route. If it isn't available, Spotify and Apple Music are followed through
/// the notifications they broadcast and controlled with AppleScript, which macOS asks about once per app.
/// Spotify's artwork always comes from AppleScript, because the system route has no images.
@Observable
final class MusicPlayer {
    enum Source: String, CaseIterable {
        case spotify = "com.spotify.client"
        case appleMusic = "com.apple.Music"

        var name: String { self == .spotify ? "Spotify" : "Music" }
        fileprivate var notification: Notification.Name {
            Notification.Name(self == .spotify ? "com.spotify.client.PlaybackStateChanged" : "com.apple.Music.playerInfo")
        }
        fileprivate var durationKey: String { self == .spotify ? "Duration" : "Total Time" }
        /// Never script an app that isn't running: that would launch it.
        var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: rawValue).isEmpty }
    }

    struct Track: Equatable, Sendable {
        var title: String
        var artist: String
        var album: String
        var duration: TimeInterval
    }

    struct Update: Sendable {
        var isPlaying: Bool
        var track: Track?
        var position: TimeInterval?
        var artworkURL: URL?
    }

    /// Bundle identifier of the app that's playing.
    private(set) var appID: String?
    private(set) var appName: String?
    private(set) var appIcon: NSImage?
    /// Set if the app is one that can be scripted.
    var source: Source? { appID.flatMap(Source.init) }
    private(set) var track: Track?
    private(set) var isPlaying = false
    private(set) var artwork: NSImage?
    private(set) var needsPermission = false
    /// Where the progress bar is being dragged to.
    private(set) var scrubPosition: TimeInterval?

    private var position: TimeInterval = 0
    private var positionDate = Date.now
    @ObservationIgnored private var artworkURL: URL?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var usesSystem = false
    @ObservationIgnored private var lastSnapshot: (value: SystemNowPlaying.Snapshot, date: Date)?

    init(defaults: UserDefaults = .standard, observesPlayers: Bool = true) {
        self.defaults = defaults
        guard observesPlayers else { return }
        for source in Source.allCases {
            let durationKey = source.durationKey
            DistributedNotificationCenter.default().addObserver(forName: source.notification, object: nil, queue: .main) { [weak self] note in
                let update = Self.parse(note.userInfo ?? [:], durationKey: durationKey)
                MainActor.assumeIsolated {
                    if let self, !self.usesSystem { self.received(update, from: source) }
                }
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated {
                if let self, id != nil, id == self.appID { self.clear() }
            }
        }
    }

    func currentPosition(at date: Date = .now) -> TimeInterval {
        if let scrubPosition { return scrubPosition }
        let elapsed = isPlaying ? date.timeIntervalSince(positionDate) : 0
        return min(max(position + elapsed, 0), track?.duration ?? 0)
    }

    // MARK: Controls

    /// Shows the change straight away. Spotify's own update follows and corrects it if needed.
    func playPause() {
        position = currentPosition()
        positionDate = .now
        isPlaying.toggle()
        send(.togglePlayPause, script: "playpause")
    }

    /// Moves the bar while dragging, without touching the song yet.
    func scrub(to fraction: Double) {
        guard let track, track.duration > 0 else { return }
        scrubPosition = min(max(fraction, 0), 1) * track.duration
    }

    func finishScrubbing() {
        guard let target = scrubPosition else { return }
        scrubPosition = nil
        position = target
        positionDate = .now
        send(.seek(target), script: "set player position to \(Int(target))")
    }

    func next() { send(.next, script: "next track") }
    func previous() { send(.previous, script: "previous track") }

    func openPlayer() {
        guard let appID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: appID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func send(_ command: SystemNowPlaying.Command, script: String) {
        if usesSystem {
            let sent = Date.now
            Task {
                await SystemNowPlaying.send(command)
                try? await Task.sleep(for: .seconds(1.2))
                // Not every app supports every button. If nothing changed, show what's really playing again.
                if let lastSnapshot, lastSnapshot.date < sent { show(lastSnapshot.value, readAt: lastSnapshot.date) }
            }
            return
        }
        guard let source, source.isRunning else { return }
        Task {
            let result = await AppleScriptRunner.run("tell application \"\(source.name)\" to \(script)")
            note(result, from: source)
            // What's on screen assumed this would work, so go back to what's really playing.
            if case .failure(.failed) = result { await refresh() }
        }
    }

    /// Keeps up with what's playing until cancelled. Home runs this while it's visible.
    func follow() async {
        for await snapshot in SystemNowPlaying.updates() {
            usesSystem = true
            needsPermission = false
            received(snapshot)
        }
        guard !Task.isCancelled else { return }
        usesSystem = false
        await refresh()
    }

    func received(_ snapshot: SystemNowPlaying.Snapshot) {
        let now = Date.now
        lastSnapshot = (snapshot, now)
        show(snapshot, readAt: now)
    }

    private func show(_ snapshot: SystemNowPlaying.Snapshot, readAt date: Date) {
        guard let app = snapshot.app, !snapshot.title.isEmpty || snapshot.isPlaying else {
            clear()
            return
        }
        let elapsed = snapshot.isPlaying ? Date.now.timeIntervalSince(date) : 0
        let title = snapshot.title.isEmpty ? "Unknown title" : snapshot.title
        let isNewTrack = title != track?.title || snapshot.artist != track?.artist
        apply(Update(isPlaying: snapshot.isPlaying,
                     track: Track(title: title, artist: snapshot.artist, album: snapshot.album, duration: snapshot.duration),
                     position: snapshot.position + elapsed), from: app)
        if source == .spotify, isNewTrack || artwork == nil { loadSpotifyArtwork() }
    }

    private func loadSpotifyArtwork() {
        guard Source.spotify.isRunning, defaults.object(forKey: "canControl.Spotify") as? Bool != false else { return }
        Task {
            let result = await AppleScriptRunner.run("tell application \"Spotify\" to return artwork url of current track")
            note(result, from: .spotify)
            if case .success(let text) = result, source == .spotify, let url = URL(string: text) { loadArtwork(url) }
        }
    }

    /// Asks the player what's on. May show macOS's permission prompt, so only call it when the user opens Home,
    /// or once they've already allowed it.
    func refresh() async {
        guard let source = (source?.isRunning == true ? source : nil) ?? Source.allCases.first(where: \.isRunning) else {
            clear()
            return
        }
        let artwork = source == .spotify ? "artwork url of t" : "\"\""
        let script = """
        tell application "\(source.name)"
            if player state is stopped then return "stopped"
            set t to current track
            return (player state as text) & linefeed & name of t & linefeed & artist of t & linefeed & album of t & linefeed & (duration of t) & linefeed & (player position) & linefeed & \(artwork)
        end tell
        """
        let result = await AppleScriptRunner.run(script)
        note(result, from: source)
        if case .success(let text) = result {
            apply(Self.parse(scriptOutput: text, durationInMilliseconds: source == .spotify), from: source.rawValue)
        }
    }

    private func note(_ result: Result<String, AppleScriptRunner.Failure>, from source: Source) {
        switch result {
        case .success:
            needsPermission = false
            defaults.set(true, forKey: "canControl.\(source.name)")
        case .failure(.notAllowed):
            needsPermission = !usesSystem
            defaults.set(false, forKey: "canControl.\(source.name)")
        case .failure(.failed):
            break
        }
    }

    // MARK: Updates

    func received(_ update: Update, from source: Source) {
        // Don't let a paused player take over from the one that's playing.
        if isPlaying, let appID, appID != source.rawValue, !update.isPlaying { return }
        let isNewTrack = update.track != nil && (update.track?.title != track?.title || update.track?.artist != track?.artist)
        apply(update, from: source.rawValue)
        // Notifications don't include artwork.
        if isNewTrack || update.position == nil, defaults.bool(forKey: "canControl.\(source.name)") {
            Task { await refresh() }
        }
    }

    private func apply(_ update: Update, from app: String) {
        guard let newTrack = update.track else {
            clear()
            return
        }
        if newTrack.title != track?.title || newTrack.artist != track?.artist {
            artwork = nil
            artworkURL = nil
        }
        if app != appID {
            appID = app
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app)
            appName = url.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
            appIcon = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
        }
        track = newTrack
        if let position = update.position {
            self.position = position
        } else {
            position = currentPosition()
        }
        positionDate = .now
        isPlaying = update.isPlaying
        if let url = update.artworkURL { loadArtwork(url) }
    }

    private func clear() {
        appID = nil
        appName = nil
        appIcon = nil
        track = nil
        isPlaying = false
        artwork = nil
        artworkURL = nil
        scrubPosition = nil
    }

    private func loadArtwork(_ url: URL) {
        guard url != artworkURL, Self.isSpotifyImage(url) else { return }
        artworkURL = url
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url), let image = NSImage(data: data),
                  let self, artworkURL == url else { return }
            artwork = image
        }
    }

    static func isSpotifyImage(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host() else { return false }
        return ["scdn.co", "spotifycdn.com"].contains { host == $0 || host.hasSuffix("." + $0) }
    }

    // MARK: Parsing

    nonisolated static func parse(_ info: [AnyHashable: Any], durationKey: String) -> Update {
        guard let title = info["Name"] as? String, info["Player State"] as? String != "Stopped" else {
            return Update(isPlaying: false)
        }
        return Update(
            isPlaying: info["Player State"] as? String == "Playing",
            track: Track(title: title, artist: info["Artist"] as? String ?? "", album: info["Album"] as? String ?? "",
                         duration: ((info[durationKey] as? NSNumber)?.doubleValue ?? 0) / 1000),
            position: (info["Playback Position"] as? NSNumber)?.doubleValue
        )
    }

    static func parse(scriptOutput: String, durationInMilliseconds: Bool) -> Update {
        let fields = scriptOutput.components(separatedBy: "\n")
        guard fields.count >= 7 else { return Update(isPlaying: false) }
        // AppleScript writes decimals the way the Mac's region does.
        func number(_ text: String) -> Double { Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        return Update(
            isPlaying: fields[0] == "playing",
            track: Track(title: fields[1], artist: fields[2], album: fields[3],
                         duration: number(fields[4]) / (durationInMilliseconds ? 1000 : 1)),
            position: number(fields[5]),
            artworkURL: URL(string: fields[6])
        )
    }
}
