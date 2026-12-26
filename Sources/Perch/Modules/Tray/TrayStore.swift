import AppKit
import Observation

struct TrayItem: Identifiable, Equatable {
    let id: UUID
    /// Follows the file if it's renamed or moved.
    let bookmark: Data
    var url: URL
    var isMissing = false
    var kind = ""
    var size = 0
    var modified = Date.distantPast

    /// Reads what sorting needs. The tray does this when it opens, not while drawing.
    mutating func readDetails() {
        isMissing = !FileManager.default.fileExists(atPath: url.path)
        let keys: Set<URLResourceKey> = [.localizedTypeDescriptionKey, .fileSizeKey, .contentModificationDateKey]
        guard !isMissing, let values = try? url.resourceValues(forKeys: keys) else { return }
        kind = values.localizedTypeDescription ?? ""
        size = values.fileSize ?? 0
        modified = values.contentModificationDate ?? .distantPast
    }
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

    /// In the order they were added.
    private(set) var items: [TrayItem] = []
    private(set) var selection: Set<TrayItem.ID> = []
    private(set) var sort: TraySort
    private(set) var isReversed: Bool
    /// Where a file being dragged over the panel would land.
    var dropZone: DropZone?
    /// Progress or a problem with a conversion.
    private(set) var status: String?
    /// A tray file is being dragged to another app. The panel must stay as it is until the drag ends.
    @ObservationIgnored var isDraggingOut = false

    /// Where a Shift-click range starts.
    @ObservationIgnored private var anchor: TrayItem.ID?
    /// What was selected before the selection rectangle was drawn.
    @ObservationIgnored private var marqueeBase: Set<TrayItem.ID> = []

    @ObservationIgnored private let saveURL: URL
    @ObservationIgnored private let defaults: UserDefaults

    static var defaultSaveURL: URL {
        URL.applicationSupportDirectory.appending(path: "Perch/tray.json")
    }

    init(saveURL: URL = TrayStore.defaultSaveURL, defaults: UserDefaults = .standard) {
        self.saveURL = saveURL
        self.defaults = defaults
        sort = defaults.string(forKey: "traySort").flatMap(TraySort.init) ?? .added
        isReversed = defaults.bool(forKey: "traySortReversed")
        guard let data = try? Data(contentsOf: saveURL),
              let saved = try? JSONDecoder().decode([SavedItem].self, from: data) else { return }
        items = saved.map { TrayItem(id: $0.id, bookmark: $0.bookmark, url: URL(fileURLWithPath: $0.path)) }
        refresh()
    }

    var availableURLs: [URL] { items.filter { !$0.isMissing }.map(\.url) }

    /// The items in the order they're shown.
    var arranged: [TrayItem] { sort.arrange(items, isReversed: isReversed) }

    /// The selected files, or all of them when nothing is selected.
    var urlsToShare: [URL] {
        selection.isEmpty ? availableURLs : arranged.filter { selection.contains($0.id) && !$0.isMissing }.map(\.url)
    }

    func setSort(_ sort: TraySort, isReversed: Bool = false) {
        self.sort = sort
        self.isReversed = isReversed
        defaults.set(sort.rawValue, forKey: "traySort")
        defaults.set(isReversed, forKey: "traySortReversed")
    }

    // MARK: Selection

    func selectOnly(_ id: TrayItem.ID) {
        selection = [id]
        anchor = id
    }

    func toggleSelection(_ id: TrayItem.ID) {
        selection.formSymmetricDifference([id])
        anchor = id
    }

    /// Selects everything between the last clicked file and this one.
    func extendSelection(to id: TrayItem.ID) {
        let ids = arranged.map(\.id)
        // The last clicked file may have been deselected since.
        let anchor = anchor.flatMap { selection.contains($0) ? $0 : nil } ?? ids.first(where: selection.contains)
        guard let anchor, let from = ids.firstIndex(of: anchor), let to = ids.firstIndex(of: id) else {
            selectOnly(id)
            return
        }
        selection.formUnion(ids[min(from, to)...max(from, to)])
    }

    func selectAll() { selection = Set(items.map(\.id)) }

    func deselectAll() {
        selection = []
        anchor = nil
    }

    func beginMarquee(isAdding: Bool) {
        if !isAdding { deselectAll() }
        marqueeBase = selection
    }

    func updateMarquee(_ rect: CGRect) {
        let shown = arranged
        let touched = TrayGrid.indices(in: rect, count: shown.count).map { shown[$0].id }
        let updated = marqueeBase.union(touched)
        if updated != selection { selection = updated }
    }

    // MARK: Files

    func add(_ urls: [URL]) {
        refresh()
        for url in urls.map(\.standardizedFileURL) where !items.contains(where: { $0.url == url }) {
            guard let bookmark = try? url.bookmarkData() else { continue }
            var item = TrayItem(id: UUID(), bookmark: bookmark, url: url)
            item.readDetails()
            items.append(item)
        }
        save()
    }

    func remove(_ ids: Set<TrayItem.ID>) {
        items.removeAll { ids.contains($0.id) }
        selection.subtract(ids)
        save()
    }

    func removeAll() {
        items = []
        deselectAll()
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
            item.readDetails()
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

    /// Adds the converted files to the tray. The originals stay as they are.
    func convert(_ urls: [URL], to format: FileConverter.Format) async {
        status = "Converting to \(format.rawValue)…"
        var failed: [URL] = []
        for url in urls {
            do { add(try await FileConverter.convert(url, to: format)) } catch { failed.append(url) }
        }
        if let first = failed.first {
            status = failed.count == 1 ? "Couldn't convert \(first.lastPathComponent)" : "Couldn't convert \(failed.count) files"
            try? await Task.sleep(for: .seconds(4))
        }
        status = nil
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
