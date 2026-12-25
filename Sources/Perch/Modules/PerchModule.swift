import SwiftUI

/// One tab in the expanded notch. Its view only exists while the tab is visible.
struct PerchModule: Identifiable {
    let id: String
    let title: String
    let symbol: String
    /// Size of the open panel while this tab is selected, including the notch-height header.
    let size: CGSize
    let content: () -> AnyView
}
