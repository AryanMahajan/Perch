import Foundation

/// Reads and controls whatever macOS's own Now Playing controls show, from any app or website.
///
/// Apple only lets its own programs use this, and there is no public API. The osascript tool that ships with
/// macOS qualifies, so the work happens in small scripts it runs. If an update breaks this, `updates()` ends
/// without a value and `MusicPlayer` falls back to scripting Spotify and Apple Music directly.
nonisolated enum SystemNowPlaying {
    struct Snapshot: Decodable, Sendable {
        /// Nil when no app has anything loaded. The other fields are then empty.
        var app: String?
        var isPlaying = false
        var title = ""
        var artist = ""
        var album = ""
        var duration = 0.0
        var position = 0.0
    }

    enum Command: Sendable {
        case togglePlayPause, next, previous
        case seek(TimeInterval)

        fileprivate var script: String {
            switch self {
            case .togglePlayPause: "$.MRMediaRemoteSendCommand(2, $())"
            case .next: "$.MRMediaRemoteSendCommand(4, $())"
            case .previous: "$.MRMediaRemoteSendCommand(5, $())"
            case .seek(let time): "$.MRMediaRemoteSetElapsedTime(\(Int(time)))"
            }
        }
    }

    private static let load = """
    ObjC.import('Foundation');
    $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load;
    """

    /// Prints one line of JSON whenever something changes. Stops by itself if Perch goes away.
    private static let watcher = load + """
    ObjC.bindFunction('getppid', ['int', []]);
    function text(value) { return !value || value.isNil() ? '' : String(ObjC.unwrap(value.description)); }
    function run() {
        const request = $.NSClassFromString('MRNowPlayingRequest');
        const output = $.NSFileHandle.fileHandleWithStandardOutput;
        const parent = $.getppid();
        let last = null;
        while ($.getppid() === parent) {
            const state = {isPlaying: false, title: '', artist: '', album: '', duration: 0, position: 0};
            let stamp = '';
            const path = request.localNowPlayingPlayerPath;
            const client = path.isNil() ? null : path.client;
            const item = request.localNowPlayingItem;
            if (client && !client.isNil() && !item.isNil()) {
                const info = item.nowPlayingInfo;
                const field = key => info.isNil() ? null : info.valueForKey('kMRMediaRemoteNowPlayingInfo' + key);
                // Browsers play sound in a helper process, so prefer the app it belongs to.
                state.app = text(client.parentApplicationBundleIdentifier) || text(client.bundleIdentifier);
                state.isPlaying = Boolean(request.localIsPlaying);
                state.title = text(field('Title'));
                state.artist = text(field('Artist'));
                state.album = text(field('Album'));
                state.duration = Number(text(field('Duration'))) || 0;
                state.position = Number(text(field('ElapsedTime'))) || 0;
                const date = field('Timestamp');
                stamp = state.position + '@' + text(date);
                if (state.isPlaying && date && !date.isNil()) {
                    state.position -= date.timeIntervalSinceNow * (Number(text(field('PlaybackRate'))) || 1);
                }
            }
            const key = [state.app, state.isPlaying, state.title, state.artist, state.album, state.duration, stamp].join('|');
            if (key !== last) {
                last = key;
                output.writeData($(JSON.stringify(state) + '\\n').dataUsingEncoding($.NSUTF8StringEncoding));
            }
            $.NSThread.sleepForTimeInterval(0.4);
        }
    }
    """

    /// Follows changes until the task reading them is cancelled.
    static func updates() -> AsyncStream<Snapshot> {
        AsyncStream { continuation in
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-l", "JavaScript", "-e", watcher]
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            continuation.onTermination = { _ in if process.isRunning { process.terminate() } }
            do {
                try process.run()
            } catch {
                continuation.finish()
                return
            }
            Task.detached {
                do {
                    for try await line in output.fileHandleForReading.bytes.lines {
                        if let snapshot = try? JSONDecoder().decode(Snapshot.self, from: Data(line.utf8)) { continuation.yield(snapshot) }
                    }
                } catch {}
                continuation.finish()
            }
        }
    }

    static func send(_ command: Command) async {
        let script = load + """
        ObjC.bindFunction('MRMediaRemoteSendCommand', ['bool', ['int', 'id']]);
        ObjC.bindFunction('MRMediaRemoteSetElapsedTime', ['void', ['double']]);
        \(command.script);
        // Delivery is asynchronous, so don't quit before it's gone out.
        $.NSThread.sleepForTimeInterval(0.3);
        """
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-l", "JavaScript", "-e", script]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { _ in continuation.resume() }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume()
            }
        }
    }
}
