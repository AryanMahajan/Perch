import SwiftUI

extension PerchModule {
    static let trayID = "tray"

    static func tray(_ store: TrayStore) -> PerchModule {
        PerchModule(id: trayID, title: "Tray", symbol: "tray.fill", size: CGSize(width: 540, height: 184)) {
            AnyView(TrayView(store: store))
        }
    }
}

struct TrayView: View {
    /// Width of the strip on the panel's right side where a drop means AirDrop.
    static let airDropWidth: CGFloat = 128

    let store: TrayStore

    var body: some View {
        HStack(spacing: 12) {
            files
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(zoneBackground(isTargeted: store.dropZone == .tray))
            airDropButton
                .frame(width: Self.airDropWidth - 36)
        }
        .padding(.top, 10)
        .animation(.easeOut(duration: 0.12), value: store.dropZone)
        .animation(.smooth(duration: 0.25), value: store.items)
        .onAppear { store.refresh() }
    }

    @ViewBuilder private var files: some View {
        if store.items.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "tray.and.arrow.down").font(.system(size: 22, weight: .medium))
                Text("Drop files here").font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(.secondary)
        } else {
            VStack(spacing: 0) {
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(store.items) {
                            TrayItemView(item: $0, store: store)
                                .transition(.opacity.combined(with: .scale(scale: 0.8)))
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .scrollIndicators(.never)
                .frame(maxHeight: .infinity)
                HStack {
                    Text(store.status ?? "\(store.items.count) \(store.items.count == 1 ? "item" : "items")").foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear") { store.removeAll() }
                        .buttonStyle(.pressable)
                        .help("Empties the tray. Your files stay where they are.")
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            }
        }
    }

    private var airDropButton: some View {
        Button { store.airDrop(store.availableURLs) } label: {
            VStack(spacing: 6) {
                Image(systemName: "dot.radiowaves.up.forward").font(.system(size: 22, weight: .medium))
                Text("AirDrop").font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(store.dropZone == .airDrop || !store.availableURLs.isEmpty ? .primary : .secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(zoneBackground(isTargeted: store.dropZone == .airDrop))
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.pressable)
        .help("Drop files here to AirDrop them, or click to send everything in the tray")
    }

    private func zoneBackground(isTargeted: Bool) -> some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(.white.opacity(isTargeted ? 0.24 : 0.08))
            .strokeBorder(.white.opacity(isTargeted ? 0.8 : 0), lineWidth: 1.5)
    }
}

private struct TrayItemView: View {
    let item: TrayItem
    let store: TrayStore
    // Spelled out because the @State macro plugin only ships with full Xcode, not the Command Line Tools.
    private let isHovered = State(initialValue: false)

    init(item: TrayItem, store: TrayStore) {
        self.item = item
        self.store = store
    }

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable()
                .frame(width: 42, height: 42)
            Text(item.url.lastPathComponent)
                .font(.system(size: 10))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(width: 76, height: 68)
        .opacity(item.isMissing ? 0.35 : 1)
        .background(.white.opacity(isHovered.wrappedValue ? 0.1 : 0), in: .rect(cornerRadius: 10))
        .overlay { FileDragView(item: item, store: store) }
        .overlay(alignment: .topTrailing) {
            if isHovered.wrappedValue {
                Button { store.remove(item.id) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.black, .white)
                }
                .buttonStyle(.pressable)
                .padding(2)
                .accessibilityLabel("Remove \(item.url.lastPathComponent)")
            }
        }
        .animation(.easeOut(duration: 0.15), value: isHovered.wrappedValue)
        .onHover { isHovered.wrappedValue = $0 }
        .help(item.isMissing ? "\(item.url.lastPathComponent) can't be found" : item.url.path)
    }
}
