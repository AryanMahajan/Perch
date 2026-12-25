import AppKit
import Observation
import SwiftUI

/// Everything playing or paused on this Mac, and controls for the one that's selected.
///
/// `NowPlayingHelper` lists them all, but can only control the one macOS considers active. Spotify and Apple
/// Music are controlled with AppleScript the rest of the time, which macOS asks about once per app. They're
/// also read that way if the helper isn't available.
@Observable
final class MusicPlayer {
    struct Track: Equatable, Sendable {
        var title: String
        var artist: String
        var album: String
        var duration: TimeInterval
    }

    struct Player: Identifiable {
        /// The app's bundle identifier.
        let id: String
        let name: String
        let icon: NSImage?
        var track: Track
        var isPlaying: Bool
        var position: TimeInterval
        var positionDate = Date.now
        var artwork: NSImage?
        var artworkID = ""
        var canGoNext = true
        var canGoPrevious = true
        var canSeek = true
        var isActive = false

        /// Other apps can only be controlled while they're the active player.
        var canControl: Bool { isActive || ScriptedPlayer(rawValue: id) != nil }

        init(id: String, track: Track, isPlaying: Bool, position: TimeInterval) {
            self.id = id
            self.track = track
            self.isPlaying = isPlaying
            self.position = position
            (name, icon) = Self.app(id)
        }

        private static var knownApps: [String: (String, NSImage?)] = [:]

        /// Looked up once per app: updates arrive often, sometimes while the panel is moving.
        private static func app(_ id: String) -> (String, NSImage?) {
            if let known = knownApps[id] { return known }
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return ("Unknown app", nil) }
            let found = (FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""),
                         Optional(NSWorkspace.shared.icon(forFile: url.path)))
            knownApps[id] = found
            return found
        }
    }

    private(set) var players: [Player] = []
    private(set) var selectedID: Player.ID?
    private(set) var needsPermission = false
    /// Where the progress bar is being dragged to.
    private(set) var scrubPosition: TimeInterval?
    /// How far the current swipe has moved the player.
    private(set) var swipeOffset: CGFloat = 0
    /// The way the next player comes in: 1 from the right, -1 from the left.
    private(set) var direction = 1

    @ObservationIgnored private let helper: NowPlayingHelper
    @ObservationIgnored private var usesHelper = false
    /// Once you've picked or used a player, Perch stops switching by itself until Home is opened again.
    @ObservationIgnored private var hasChosen = false
    @ObservationIgnored private var lastReport: (players: [NowPlayingHelper.Message.Player], date: Date)?

    init(helper: NowPlayingHelper = NowPlayingHelper()) { self.helper = helper }

    var current: Player? { players.first { $0.id == selectedID } }

    func currentPosition(at date: Date = .now) -> TimeInterval {
        if let scrubPosition { return scrubPosition }
        guard let current else { return 0 }
        let position = max(current.position + (current.isPlaying ? date.timeIntervalSince(current.positionDate) : 0), 0)
        return current.track.duration > 0 ? min(position, current.track.duration) : position
    }

    // MARK: Following

    /// Keeps up with what's playing until cancelled. Home runs this while it's visible.
    func follow() async {
        hasChosen = false
        needsPermission = false
        for await message in helper.messages() {
            usesHelper = true
            if let players = message.players { received(players) }
            if let artwork = message.artwork { received(artwork) }
        }
        guard !Task.isCancelled else { return }
        usesHelper = false
        while !Task.isCancelled {
            await readScriptedPlayers()
            try? await Task.sleep(for: .seconds(2))
        }
    }

    func received(_ reported: [NowPlayingHelper.Message.Player]) {
        let now = Date.now
        lastReport = (reported, now)
        show(reported, readAt: now)
    }

    private func show(_ reported: [NowPlayingHelper.Message.Player], readAt date: Date) {
        var updated = reported.map { item in
            var player = Player(id: item.app,
                                track: Track(title: item.title.isEmpty ? "Unknown title" : item.title, artist: item.artist, album: item.album, duration: item.duration),
                                isPlaying: item.isPlaying, position: item.position)
            player.positionDate = date
            player.artworkID = item.artworkID
            player.canGoNext = item.canGoNext
            player.canGoPrevious = item.canGoPrevious
            player.canSeek = item.canSeek
            player.isActive = item.isActive
            if let old = players.first(where: { $0.id == item.app }), old.artworkID == item.artworkID { player.artwork = old.artwork }
            return player
        }
        // macOS changes the order as things play. Keep it steady so swiping is predictable.
        let order = Dictionary(uniqueKeysWithValues: players.enumerated().map { ($1.id, $0) })
        updated.sort { (order[$0.id] ?? .max, $0.id) < (order[$1.id] ?? .max, $1.id) }
        players = updated
        chooseIfNeeded()
    }

    private func received(_ artwork: NowPlayingHelper.Message.Artwork) {
        guard let index = players.firstIndex(where: { $0.id == artwork.app && $0.artworkID == artwork.id }) else { return }
        players[index].artwork = NSImage(data: artwork.data)
    }

    private func chooseIfNeeded() {
        if current == nil { hasChosen = false }
        guard !hasChosen, current?.isPlaying != true else { return }
        if let playing = players.first(where: \.isPlaying) {
            selectedID = playing.id
        } else if current == nil {
            selectedID = players.first?.id
        }
    }

    // MARK: Switching

    func select(_ id: Player.ID) {
        guard id != selectedID, let from = players.firstIndex(where: { $0.id == selectedID }),
              let to = players.firstIndex(where: { $0.id == id }) else { return }
        change(to: to, direction: to > from ? 1 : -1)
    }

    /// Goes round to the other end after the last player.
    func selectNeighbour(_ step: Int) {
        guard players.count > 1, let index = players.firstIndex(where: { $0.id == selectedID }) else { return }
        change(to: (index + step + players.count) % players.count, direction: step)
    }

    private func change(to index: Int, direction: Int) {
        hasChosen = true
        scrubPosition = nil
        self.direction = direction
        let id = players[index].id
        // The outgoing player needs one update to learn the new direction before it leaves.
        Task { selectedID = id }
    }

    /// `offset` is how far two fingers have moved since the swipe began.
    func swipe(to offset: CGFloat) {
        // Follows the fingers, with some resistance.
        swipeOffset = offset * 0.6
        let direction = offset < 0 ? 1 : -1
        if self.direction != direction { self.direction = direction }
    }

    func endSwipe(offset: CGFloat, speed: CGFloat) {
        withAnimation(.smooth(duration: 0.28)) { swipeOffset = 0 }
        if abs(offset) > 45 || (abs(speed) > 9 && abs(offset) > 12) { selectNeighbour(offset < 0 ? 1 : -1) }
    }

    // MARK: Controls

    /// Shows the change straight away. The app's own update follows and corrects it if needed.
    func playPause() {
        guard let index = players.firstIndex(where: { $0.id == selectedID }), players[index].canControl else { return }
        players[index].position = currentPosition()
        players[index].positionDate = .now
        players[index].isPlaying.toggle()
        send(players[index].isPlaying ? .play : .pause, script: players[index].isPlaying ? "play" : "pause")
    }

    func next() { send(.next, script: "next track") }
    func previous() { send(.previous, script: "previous track") }

    /// Moves the bar while dragging, without touching the song yet.
    func scrub(to fraction: Double) {
        guard let current, current.canControl, current.canSeek, current.track.duration > 0 else { return }
        scrubPosition = min(max(fraction, 0), 1) * current.track.duration
    }

    func finishScrubbing() {
        guard let target = scrubPosition, let index = players.firstIndex(where: { $0.id == selectedID }) else { return }
        scrubPosition = nil
        players[index].position = target
        players[index].positionDate = .now
        send(.seek, position: target, script: "set player position to \(Int(target))")
    }

    func openPlayer() {
        guard let selectedID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: selectedID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func send(_ command: NowPlayingHelper.Command, position: TimeInterval? = nil, script: String) {
        guard let current, current.canControl else { return }
        hasChosen = true
        if !current.isActive || !usesHelper {
            guard let source = ScriptedPlayer(rawValue: current.id), source.isRunning else { return }
            Task {
                note(await AppleScriptRunner.run("tell application \"\(source.name)\" to \(script)"))
                if !usesHelper { await readScriptedPlayers() }
            }
        } else {
            helper.send(command, to: current.id, position: position)
        }
        if usesHelper {
            let sent = Date.now
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                // If nothing changed, the app ignored it, so show what's really playing again.
                if let lastReport, lastReport.date < sent { show(lastReport.players.map { $0.advanced(by: Date.now.timeIntervalSince(lastReport.date)) }, readAt: .now) }
            }
        }
    }

    // MARK: Fallback

    enum ScriptedPlayer: String, CaseIterable {
        case spotify = "com.spotify.client"
        case appleMusic = "com.apple.Music"

        var name: String { self == .spotify ? "Spotify" : "Music" }
        /// Never script an app that isn't running: that would launch it.
        var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: rawValue).isEmpty }
    }

    private func readScriptedPlayers() async {
        var found: [NowPlayingHelper.Message.Player] = []
        for source in ScriptedPlayer.allCases where source.isRunning {
            let result = await AppleScriptRunner.run("""
            tell application "\(source.name)"
                if player state is stopped then return "stopped"
                set t to current track
                return (player state as text) & linefeed & name of t & linefeed & artist of t & linefeed & album of t & linefeed & (duration of t) & linefeed & (player position)
            end tell
            """)
            note(result)
            if case .success(let text) = result, let player = Self.parse(text, from: source) { found.append(player) }
        }
        guard !Task.isCancelled else { return }
        received(found)
    }

    private func note(_ result: Result<String, AppleScriptRunner.Failure>) {
        switch result {
        case .success: needsPermission = false
        case .failure(.notAllowed): needsPermission = true
        case .failure(.failed): break
        }
    }

    static func parse(_ output: String, from source: ScriptedPlayer) -> NowPlayingHelper.Message.Player? {
        let fields = output.components(separatedBy: "\n")
        guard fields.count >= 6 else { return nil }
        // AppleScript writes decimals the way the Mac's region does.
        func number(_ text: String) -> Double { Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        // Spotify reports milliseconds, Apple Music seconds.
        return .init(app: source.rawValue, isPlaying: fields[0] == "playing", title: fields[1], artist: fields[2], album: fields[3],
                     duration: number(fields[4]) / (source == .spotify ? 1000 : 1), position: number(fields[5]),
                     artworkID: fields[1], canGoNext: true, canGoPrevious: true, canSeek: true, isActive: false)
    }
}

private extension NowPlayingHelper.Message.Player {
    func advanced(by time: TimeInterval) -> Self {
        var copy = self
        if isPlaying { copy.position += time }
        return copy
    }
}
