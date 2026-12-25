import AppKit
import Observation

struct TrayItem: Identifiable, Equatable {
    let id: UUID
    /// Follows the file if it's renamed or moved.
    let bookmark: Data
    var url: URL
    var isMissing = false
}

/// Files kept in the tray. Only references are stored: Perch never copies, moves or deletes the files.
@Observable
final class TrayStore {
    enum DropZone { case tray, airDrop }

    private struct SavedItem: Codable {
        let id: UUID
        let bookmark: Data
        let path: String
    }

    private(set) var items: [TrayItem] = []
    /// Where a file being dragged over the panel would land.
    var dropZone: DropZone?
    /// Progress or a problem with a conversion.
    private(set) var status: String?
    /// A tray file is being dragged to another app. The panel must stay as it is until the drag ends.
    @ObservationIgnored var isDraggingOut = false

    @ObservationIgnored private let saveURL: URL

    static var defaultSaveURL: URL {
        URL.applicationSupportDirectory.appending(path: "Perch/tray.json")
    }

    init(saveURL: URL = TrayStore.defaultSaveURL) {
        self.saveURL = saveURL
        guard let data = try? Data(contentsOf: saveURL),
              let saved = try? JSONDecoder().decode([SavedItem].self, from: data) else { return }
        items = saved.map { TrayItem(id: $0.id, bookmark: $0.bookmark, url: URL(fileURLWithPath: $0.path)) }
        refresh()
    }

    var availableURLs: [URL] { items.filter { !$0.isMissing }.map(\.url) }

    func add(_ urls: [URL]) {
        refresh()
        for url in urls.map(\.standardizedFileURL) where !items.contains(where: { $0.url == url }) {
            guard let bookmark = try? url.bookmarkData() else { continue }
            items.append(TrayItem(id: UUID(), bookmark: bookmark, url: url))
        }
        save()
    }

    func remove(_ id: TrayItem.ID) {
        items.removeAll { $0.id == id }
        save()
    }

    func removeAll() {
        items = []
        save()
    }

    /// Finds files that were renamed or moved, and marks the ones that are gone.
    func refresh() {
        let updated = items.map { item in
            var item = item
            var isStale = false
            let resolved = try? URL(resolvingBookmarkData: item.bookmark, options: [.withoutUI, .withoutMounting],
                                    bookmarkDataIsStale: &isStale)
            if let resolved { item.url = resolved.standardizedFileURL }
            item.isMissing = !FileManager.default.fileExists(atPath: item.url.path)
            return item
        }
        if updated != items { items = updated }
    }

    func airDrop(_ urls: [URL]) {
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop),
              service.canPerform(withItems: urls) else { return }
        // Perch is a background app, so its AirDrop window would otherwise open behind others.
        NSApp.activate()
        service.perform(withItems: urls)
    }

    /// Adds the converted files to the tray. The original stays as it is.
    func convert(_ url: URL, to format: FileConverter.Format) async {
        status = "Converting to \(format.rawValue)…"
        do {
            add(try await FileConverter.convert(url, to: format))
            status = nil
        } catch {
            status = "Couldn't convert \(url.lastPathComponent)"
            try? await Task.sleep(for: .seconds(4))
            status = nil
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: saveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let saved = items.map { SavedItem(id: $0.id, bookmark: $0.bookmark, path: $0.url.path) }
            try JSONEncoder().encode(saved).write(to: saveURL, options: .atomic)
        } catch {
            NSLog("Perch: couldn't save the tray: %@", error.localizedDescription)
        }
    }
}
