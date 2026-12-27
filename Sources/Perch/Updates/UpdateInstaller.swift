import CryptoKit
import Foundation
import Security

/// Downloads a release, checks it, and puts it in place of the running app.
nonisolated enum UpdateInstaller {
    enum Failure: LocalizedError {
        case notInstalled, noDownload, badDownload, badApp, noAccess

        var errorDescription: String? {
            switch self {
            case .notInstalled: "Move Perch to your Applications folder and open it from there first."
            case .noDownload: "The new version couldn't be downloaded. If it has only just come out, GitHub may need another minute. Nothing was changed."
            case .badDownload: "The download was incomplete or doesn't match the published version. Nothing was changed."
            case .badApp: "The downloaded app didn't pass its checks. Nothing was changed."
            case .noAccess: "macOS didn't let Perch replace itself. You can download the new version and drag it to Applications."
            }
        }
    }

    @concurrent static func install(_ release: Release, replacing app: URL) async throws {
        try checkLocation(app)
        let file = try await download(release.download)
        defer { try? FileManager.default.removeItem(at: file) }
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe),
              SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == release.checksum else { throw Failure.badDownload }
        try install(diskImage: file, version: release.version, replacing: app)
    }

    /// For the first moments after a release, GitHub lists the file but answers "not found" when asked for it.
    /// So a failed download is tried again for about 40 seconds before giving up.
    @concurrent static func download(_ url: URL, configuration: URLSessionConfiguration = .ephemeral,
                                     retryDelays: [Duration] = [.seconds(3), .seconds(6), .seconds(12), .seconds(20)]) async throws -> URL {
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        for delay in retryDelays.map(Optional.some) + [nil] {
            if let (file, response) = try? await session.download(from: url) {
                if (response as? HTTPURLResponse)?.statusCode == 200 { return file }
                try? FileManager.default.removeItem(at: file)
            }
            if let delay { try await Task.sleep(for: delay) }
        }
        throw Failure.noDownload
    }

    /// Everything is checked before the old app is touched, and the swap happens in one step.
    static func install(diskImage: URL, version: String, replacing app: URL) throws {
        try checkLocation(app)
        let files = FileManager.default
        let mount = files.temporaryDirectory.appending(path: "Perch-update-\(UUID().uuidString)")
        try files.createDirectory(at: mount, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: mount) }
        guard run("/usr/bin/hdiutil", ["attach", "-quiet", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path, diskImage.path]) else { throw Failure.badDownload }
        defer { _ = run("/usr/bin/hdiutil", ["detach", "-quiet", "-force", mount.path]) }

        // On the same disk as the app, so the swap is a rename.
        guard let staging = try? files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true) else { throw Failure.noAccess }
        defer { try? files.removeItem(at: staging) }
        let new = staging.appending(path: app.lastPathComponent)
        guard run("/usr/bin/ditto", [mount.appending(path: "Perch.app").path, new.path]) else { throw Failure.badApp }
        try check(new, version: version, against: app)
        do {
            _ = try files.replaceItemAt(app, withItemAt: new)
        } catch {
            NSLog("Perch couldn't replace itself: %@", error.localizedDescription)
            throw Failure.noAccess
        }
    }

    /// Opened straight from the disk image or Downloads, macOS runs a read-only copy that can't be replaced.
    private static func checkLocation(_ app: URL) throws {
        guard app.pathExtension == "app", !app.path.contains("/AppTranslocation/"), !app.path.hasPrefix("/Volumes/") else { throw Failure.notInstalled }
    }

    private static func check(_ new: URL, version: String, against old: URL) throws {
        func info(_ app: URL) -> NSDictionary? { NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist")) }
        guard let newInfo = info(new), let oldInfo = info(old),
              newInfo["CFBundleIdentifier"] as? String == oldInfo["CFBundleIdentifier"] as? String,
              newInfo["CFBundleShortVersionString"] as? String == version else { throw Failure.badApp }
        var code: SecStaticCode?
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        guard SecStaticCodeCreateWithPath(new as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, flags, nil) == errSecSuccess else { throw Failure.badApp }
    }

    private static func run(_ tool: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
