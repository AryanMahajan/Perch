import Foundation

/// Runs PerchNowPlaying, which lists every app with media loaded and controls the active one.
///
/// Apple only lets its own programs do this, and there is no public API. The perl that ships with macOS
/// qualifies, so it loads the library from Perch's bundle. If a macOS update breaks this, `messages()` ends
/// without a value and `MusicPlayer` falls back to scripting Spotify and Apple Music.
final class NowPlayingHelper {
    nonisolated struct Message: Decodable, Sendable {
        nonisolated struct Player: Decodable, Sendable {
            var app: String
            var isPlaying: Bool
            var title: String
            var artist: String
            var album: String
            var duration: TimeInterval
            var position: TimeInterval
            var artworkID: String
            var canGoNext: Bool
            var canGoPrevious: Bool
            var canSeek: Bool
            /// The one player macOS lets Perch send commands to.
            var isActive: Bool
        }
        nonisolated struct Artwork: Decodable, Sendable {
            var app: String
            var id: String
            var data: Data
        }
        var players: [Player]?
        var artwork: Artwork?
    }

    /// MediaRemote's command numbers.
    enum Command: Int { case play = 0, pause = 1, next = 4, previous = 5, seek = 24 }

    private struct Request: Encodable {
        var app: String
        var command: Int
        var position: TimeInterval?
    }

    private static let loader = """
    use DynaLoader;
    my $library = DynaLoader::dl_load_file($ARGV[0], 0) or exit 1;
    my $symbol = DynaLoader::dl_find_symbol($library, "perch_now_playing") or exit 1;
    DynaLoader::dl_install_xsub("main::run", $symbol);
    &main::run();
    """

    private let library: URL
    private var input: FileHandle?

    init(library: URL = Bundle.main.bundleURL.appending(path: "Contents/Frameworks/libPerchNowPlaying.dylib")) {
        self.library = library
    }

    /// Follows changes until the task reading them is cancelled, which also stops the helper.
    func messages() -> AsyncStream<Message> {
        let process = Process()
        let output = Pipe()
        let input = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = ["-e", Self.loader, library.path]
        process.environment = [:]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        // Writing to a helper that has quit should be an error, not end Perch.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        self.input = input.fileHandleForWriting

        return AsyncStream { continuation in
            continuation.onTermination = { _ in if process.isRunning { process.terminate() } }
            do {
                try process.run()
            } catch {
                continuation.finish()
                return
            }
            Task.detached {
                let decoder = JSONDecoder()
                do {
                    for try await line in output.fileHandleForReading.bytes.lines {
                        if let message = try? decoder.decode(Message.self, from: Data(line.utf8)) { continuation.yield(message) }
                    }
                } catch {}
                continuation.finish()
            }
        }
    }

    /// Does nothing if `app` isn't the active player.
    func send(_ command: Command, to app: String, position: TimeInterval? = nil) {
        guard var data = try? JSONEncoder().encode(Request(app: app, command: command.rawValue, position: position)) else { return }
        data.append(0x0A)
        try? input?.write(contentsOf: data)
    }
}
