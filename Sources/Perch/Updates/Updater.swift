import AppKit

/// Looks for a new version on GitHub once a day, and installs it when you say so.
///
/// This is the only part of Perch that uses the network. The request says nothing about you beyond what any web request does.
final class Updater {
    private static let interval: TimeInterval = 24 * 60 * 60

    private(set) var available: Release?
    private(set) var isBusy = false
    var onChange: () -> Void = {}

    private let defaults: UserDefaults
    private var schedule: Task<Void, Never>?
    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: ["checksForUpdates": true])
    }

    var isAutomatic: Bool { defaults.bool(forKey: "checksForUpdates") }

    func toggleAutomatic() {
        defaults.set(!isAutomatic, forKey: "checksForUpdates")
        start()
    }

    func start() {
        schedule?.cancel()
        guard isAutomatic else { return }
        schedule = Task { [weak self] in
            // Leaves the Mac alone while it's still starting up.
            try? await Task.sleep(for: .seconds(15))
            while !Task.isCancelled {
                await self?.checkIfDue()
                try? await Task.sleep(for: .seconds(60 * 60), tolerance: .seconds(10 * 60))
            }
        }
    }

    private func checkIfDue() async {
        let last = defaults.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
        // After a restart, looks again so that a known update is still offered.
        guard available == nil, abs(last.timeIntervalSinceNow) > Self.interval || defaults.string(forKey: "knownUpdate").map(isNewer) == true else { return }
        // Fails quietly, and tries again in an hour.
        if let release = try? await fetch() { found(release) }
    }

    private func isNewer(_ version: String) -> Bool { version.compare(currentVersion, options: .numeric) == .orderedDescending }

    private func found(_ release: Release) {
        defaults.set(Date.now, forKey: "lastUpdateCheck")
        available = release.isNewer(than: currentVersion) ? release : nil
        defaults.set(available?.version, forKey: "knownUpdate")
        onChange()
    }

    private func fetch() async throws -> Release {
        var request = URLRequest(url: Release.latestURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, _) = try await URLSession(configuration: .ephemeral).data(for: request)
        guard let release = Release(json: data) else { throw URLError(.badServerResponse) }
        return release
    }

    /// From the menu: always says how it went.
    func checkNow() async {
        guard !isBusy else { return }
        if available == nil {
            setBusy(true)
            let release = try? await fetch()
            setBusy(false)
            guard let release else {
                showProblem("Couldn't check for updates", "Check your internet connection and try again.")
                return
            }
            found(release)
        }
        if let available { offer(available) } else { show("Perch is up to date", "You have version \(currentVersion).", buttons: ["OK"]) }
    }

    private func offer(_ release: Release) {
        let answer = show("Perch \(release.version) is available",
                          "You have version \(currentVersion). Perch will download it, replace itself and reopen.\n\nmacOS may ask for permissions again afterwards.",
                          buttons: ["Install and Reopen", "What's New", "Later"])
        switch answer {
        case .alertFirstButtonReturn: Task { await install(release) }
        case .alertSecondButtonReturn: NSWorkspace.shared.open(release.page)
        default: break
        }
    }

    private func install(_ release: Release) async {
        guard !isBusy else { return }
        setBusy(true)
        do {
            try await UpdateInstaller.install(release, replacing: Bundle.main.bundleURL)
            reopen()
        } catch {
            setBusy(false)
            showProblem("Couldn't install the update", error.localizedDescription)
        }
    }

    /// A small script outlives Perch and opens the new version once this one has quit.
    private func reopen() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; exec /usr/bin/open \"$2\"", "sh",
                             String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath]
        do {
            try process.run()
            NSApp.terminate(nil)
        } catch {
            setBusy(false)
            showProblem("The update is installed", "Quit Perch and open it again to use the new version.")
        }
    }

    private func setBusy(_ busy: Bool) {
        isBusy = busy
        onChange()
    }

    private func showProblem(_ title: String, _ text: String) {
        if show(title, text, buttons: ["OK", "Open Download Page"]) == .alertSecondButtonReturn {
            NSWorkspace.shared.open(Release.downloadsPage)
        }
    }

    @discardableResult
    private func show(_ title: String, _ text: String, buttons: [String]) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        buttons.forEach { alert.addButton(withTitle: $0) }
        NSApp.activate()
        return alert.runModal()
    }
}
