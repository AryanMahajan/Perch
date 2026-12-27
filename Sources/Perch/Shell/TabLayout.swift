import Foundation
import Observation

/// Which tabs are shown, and in what order. At least one always stays visible.
@Observable
final class TabLayout {
    private var order: [String]
    private var hidden: Set<String>
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        order = defaults.stringArray(forKey: "tabOrder") ?? []
        hidden = Set(defaults.stringArray(forKey: "hiddenTabs") ?? [])
    }

    /// Every tab in the chosen order. Tabs added by an update go at the end.
    func arranged(_ modules: [PerchModule]) -> [PerchModule] {
        let known = order.compactMap { id in modules.first { $0.id == id } }
        return known + modules.filter { !order.contains($0.id) }
    }

    func visible(_ modules: [PerchModule]) -> [PerchModule] {
        let shown = arranged(modules).filter { !hidden.contains($0.id) }
        return shown.isEmpty ? Array(modules.prefix(1)) : shown
    }

    func isVisible(_ id: String, in modules: [PerchModule]) -> Bool { visible(modules).contains { $0.id == id } }

    func toggle(_ id: String, in modules: [PerchModule]) {
        if hidden.contains(id) {
            hidden.remove(id)
        } else if visible(modules).count > 1 {
            hidden.insert(id)
        }
        save()
    }

    /// Swaps the tab with the next visible one on that side.
    func move(_ id: String, by step: Int, in modules: [PerchModule]) {
        let shown = visible(modules).map(\.id)
        guard let index = shown.firstIndex(of: id), shown.indices.contains(index + step) else { return }
        var ids = arranged(modules).map(\.id)
        guard let from = ids.firstIndex(of: id), let to = ids.firstIndex(of: shown[index + step]) else { return }
        ids.swapAt(from, to)
        order = ids
        save()
    }

    func reset() {
        order = []
        hidden = []
        save()
    }

    private func save() {
        defaults.set(order, forKey: "tabOrder")
        defaults.set(hidden.sorted(), forKey: "hiddenTabs")
    }
}
