import SwiftUI

extension PerchModule {
    static func clipboard(_ store: ClipboardStore) -> PerchModule {
        PerchModule(id: "clipboard", title: "Clipboard", symbol: "doc.on.clipboard", size: CGSize(width: 540, height: 272)) {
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
            } else if store.items.isEmpty && store.pinned.isEmpty {
                VStack(spacing: 6) {
                    Text("Things you copy will show up here").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                    accessHint
                    Button("Turn off") { store.setEnabled(false) }
                        .buttonStyle(.quiet).font(.system(size: 11, weight: .medium))
                }
            } else {
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 10)
        .animation(.smooth(duration: 0.25), value: store.results.map(\.id))
        .animation(.smooth(duration: 0.25), value: store.isEnabled)
        .onAppear { store.check() }
        .onDisappear {
            store.clearCopiedMark()
            store.search = ""
        }
    }

    private var intro: some View {
        VStack(spacing: 10) {
            Text("Keep a history of what you copy?").font(.system(size: 14, weight: .semibold))
            Text("It stays in memory on this Mac and is forgotten when Perch quits.\nItems marked private by password managers are skipped."
                + (store.pinned.isEmpty ? "" : "\nYour pinned items are kept, and come back when you turn it on."))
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
            searchField
            if store.results.isEmpty {
                Text("No matches").font(.system(size: 12)).foregroundStyle(.secondary).frame(maxHeight: .infinity)
            }
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(store.results) { ClipboardRow(item: $0, store: store) }
                }
            }
            .scrollIndicators(.never)
            .frame(maxHeight: store.results.isEmpty ? 0 : .infinity)
            accessHint
            HStack(spacing: 14) {
                Text("Click to copy again").foregroundStyle(.secondary)
                Spacer()
                Button("Turn off") { store.setEnabled(false) }.buttonStyle(.quiet)
                Button("Clear") { store.removeAll() }
                    .buttonStyle(.quiet)
                    .disabled(store.items.isEmpty)
                    .help("Forgets everything except what you pinned")
            }
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 10)
        }
    }
}

private extension ClipboardView {
    var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            TextField("", text: Binding(get: { store.search }, set: { store.search = $0 }))
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .onSubmit { if !store.search.isEmpty, let first = store.results.first { store.copy(first) } }
                .accessibilityLabel("Search clipboard history")
                .background(alignment: .leading) {
                    // The built-in placeholder is as bright as typed text here.
                    if store.search.isEmpty {
                        Text("Search, and press Return to copy the first match")
                            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.5)).accessibilityHidden(true)
                    }
                }
            if !store.search.isEmpty {
                Button { store.search = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(.white.opacity(0.13), in: .capsule)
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

    private var isPinned: Bool { store.isPinned(item.id) }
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
            if isHovered.wrappedValue || isPinned {
                Button { store.togglePin(item) } label: {
                    Image(systemName: isPinned ? "pin.fill" : "pin").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isPinned ? .primary : .secondary)
                }
                .buttonStyle(.pressable)
                .help(isPinned ? "Unpin" : "Pin to the top. Pinned items are saved on this Mac.")
                .accessibilityLabel(isPinned ? "Unpin" : "Pin")
            }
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
