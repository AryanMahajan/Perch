import SwiftUI

extension PerchModule {
    static func clipboard(_ store: ClipboardStore) -> PerchModule {
        PerchModule(id: "clipboard", title: "Clipboard", symbol: "doc.on.clipboard", size: CGSize(width: 500, height: 236)) {
            AnyView(ClipboardView(store: store))
        }
    }
}

private struct ClipboardView: View {
    let store: ClipboardStore

    var body: some View {
        Group {
            if !store.isEnabled {
                intro
            } else if store.items.isEmpty {
                VStack(spacing: 6) {
                    Text("Things you copy will show up here").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                    accessHint
                    Button("Turn off") { store.setEnabled(false) }
                        .buttonStyle(.pressable).font(.system(size: 11, weight: .medium))
                }
            } else {
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 8)
        .animation(.smooth(duration: 0.25), value: store.items.map(\.id))
        .animation(.smooth(duration: 0.25), value: store.isEnabled)
        .onAppear { store.check() }
        .onDisappear { store.clearCopiedMark() }
    }

    private var intro: some View {
        VStack(spacing: 10) {
            Text("Keep a history of what you copy?").font(.system(size: 14, weight: .semibold))
            Text("It stays in memory on this Mac and is forgotten when Perch quits.\nItems marked private by password managers are skipped.")
                .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Turn on") { store.setEnabled(true) }
                .buttonStyle(.pressable)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 18)
                .frame(height: 30)
                .background(.white.opacity(0.18), in: .capsule)
        }
    }

    @ViewBuilder private var accessHint: some View {
        if store.access == .alwaysDeny || store.access == .ask {
            Text("Set Perch to Allow in System Settings → Privacy & Security → Paste from Other Apps")
                .font(.system(size: 11)).foregroundStyle(.orange).multilineTextAlignment(.center)
        }
    }

    private var list: some View {
        VStack(spacing: 6) {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(store.items) { ClipboardRow(item: $0, store: store) }
                }
            }
            .scrollIndicators(.never)
            accessHint
            HStack(spacing: 14) {
                Text("Click to copy again").foregroundStyle(.secondary)
                Spacer()
                Button("Turn off") { store.setEnabled(false) }.buttonStyle(.pressable)
                Button("Clear") { store.removeAll() }.buttonStyle(.pressable)
            }
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 10)
        }
    }
}

private struct ClipboardRow: View {
    let item: ClipboardItem
    let store: ClipboardStore
    // Spelled out because the @State macro plugin only ships with full Xcode, not the Command Line Tools.
    private let isHovered = State(initialValue: false)

    init(item: ClipboardItem, store: ClipboardStore) {
        self.item = item
        self.store = store
    }

    private var isCopied: Bool { store.lastCopiedID == item.id }

    var body: some View {
        HStack(spacing: 8) {
            Button { store.copy(item) } label: {
                HStack(spacing: 10) {
                    preview
                    Spacer(minLength: 0)
                    if isCopied {
                        Label("Copied", systemImage: "checkmark").font(.system(size: 11, weight: .medium)).foregroundStyle(.green)
                    } else {
                        Text(item.date, format: .dateTime.hour().minute()).font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)
            if isHovered.wrappedValue {
                Button { store.remove(item.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel("Remove from history")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(.white.opacity(isHovered.wrappedValue ? 0.12 : 0.05), in: .rect(cornerRadius: 9))
        .animation(.easeOut(duration: 0.15), value: isHovered.wrappedValue)
        .animation(.smooth(duration: 0.2), value: isCopied)
        .onHover { isHovered.wrappedValue = $0 }
    }

    @ViewBuilder private var preview: some View {
        switch item.content {
        case .text(let text):
            // Only the start: a huge copied text would slow the row down.
            Text(text.prefix(200).split(whereSeparator: \.isWhitespace).joined(separator: " "))
                .font(.system(size: 12)).lineLimit(1)
        case .image(let data, _):
            if let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 60, maxHeight: 24).clipShape(.rect(cornerRadius: 4))
                Text("Image").font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
    }
}
