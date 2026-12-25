import Foundation
import Observation

struct Todo: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var isDone = false
}

@Observable
final class TodoStore {
    private(set) var items: [Todo] = []
    /// Kept here so half-typed text survives the panel closing.
    var draft = ""

    @ObservationIgnored private let saveURL: URL

    static var defaultSaveURL: URL {
        URL.applicationSupportDirectory.appending(path: "Perch/todos.json")
    }

    init(saveURL: URL = TodoStore.defaultSaveURL) {
        self.saveURL = saveURL
        if let data = try? Data(contentsOf: saveURL), let saved = try? JSONDecoder().decode([Todo].self, from: data) {
            items = saved
        }
    }

    var openCount: Int { items.count { !$0.isDone } }

    func addDraft() {
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        guard !title.isEmpty else { return }
        items.insert(Todo(id: UUID(), title: title), at: 0)
        save()
    }

    func toggle(_ id: Todo.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isDone.toggle()
        save()
    }

    func remove(_ id: Todo.ID) {
        items.removeAll { $0.id == id }
        save()
    }

    func removeDone() {
        items.removeAll(where: \.isDone)
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: saveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(items).write(to: saveURL, options: .atomic)
        } catch {
            NSLog("Perch: couldn't save to-dos: %@", error.localizedDescription)
        }
    }
}
