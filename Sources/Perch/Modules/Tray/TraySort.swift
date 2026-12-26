import Foundation

/// How the tray is arranged. The names are saved in the settings.
enum TraySort: String, CaseIterable {
    case added, name, kind, size, modified

    var title: String {
        switch self {
        case .added: "Date Added"
        case .name: "Name"
        case .kind: "Kind"
        case .size: "Size"
        case .modified: "Date Modified"
        }
    }

    /// Expects items in the order they were added. Newest and largest come first, names run from A to Z.
    func arrange(_ items: [TrayItem], isReversed: Bool) -> [TrayItem] {
        let sorted: [TrayItem] = switch self {
        case .added: items.reversed()
        case .name: items.sorted(by: Self.byName)
        case .kind: items.sorted { a, b in
            let order = a.kind.localizedStandardCompare(b.kind)
            return order == .orderedSame ? Self.byName(a, b) : order == .orderedAscending
        }
        case .size: items.sorted { $0.size == $1.size ? Self.byName($0, $1) : $0.size > $1.size }
        case .modified: items.sorted { $0.modified == $1.modified ? Self.byName($0, $1) : $0.modified > $1.modified }
        }
        return isReversed ? sorted.reversed() : sorted
    }

    private static func byName(_ a: TrayItem, _ b: TrayItem) -> Bool {
        a.url.lastPathComponent.localizedStandardCompare(b.url.lastPathComponent) == .orderedAscending
    }
}
