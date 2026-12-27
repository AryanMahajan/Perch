import Foundation
import Observation

/// One page of plain text, saved shortly after you stop typing.
@Observable
final class NotesStore {
    var text: String {
        didSet { if text != oldValue { saveSoon() } }
    }
    /// The file is there but can't be read. Typing is blocked so that saving doesn't replace it.
    let isUnreadable: Bool

    @ObservationIgnored private let saveURL: URL
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    static var defaultSaveURL: URL { URL.applicationSupportDirectory.appending(path: "Perch/notes.txt") }

    init(saveURL: URL = NotesStore.defaultSaveURL) {
        self.saveURL = saveURL
        let saved = try? String(contentsOf: saveURL, encoding: .utf8)
        text = saved ?? ""
        isUnreadable = saved == nil && FileManager.default.fileExists(atPath: saveURL.path)
    }

    private func saveSoon() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { self?.save() }
        }
    }

    /// Saves straight away if anything is waiting. Called when the tab closes and when Perch quits.
    func save() {
        guard pendingSave != nil, !isUnreadable else { return }
        pendingSave?.cancel()
        pendingSave = nil
        do {
            try FileManager.default.createDirectory(at: saveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: saveURL, options: .atomic)
        } catch {
            NSLog("Perch: couldn't save notes: %@", error.localizedDescription)
        }
    }
}
