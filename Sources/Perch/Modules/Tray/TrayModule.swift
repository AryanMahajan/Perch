import SwiftUI

extension PerchModule {
    static let trayID = "tray"

    static func tray(_ store: TrayStore) -> PerchModule {
        PerchModule(id: trayID, title: "Tray", symbol: "tray.fill", size: CGSize(width: 540, height: 244)) {
            AnyView(TrayView(store: store))
        }
    }
}

struct TrayView: View {
    /// Width of the strip on the panel's right side where a drop means AirDrop.
    static let airDropWidth: CGFloat = 128

    let store: TrayStore
    // Spelled out because the @State macro plugin only ships with full Xcode, not the Command Line Tools.
    private let marquee = State<CGRect?>(initialValue: nil)

    init(store: TrayStore) { self.store = store }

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
        .animation(.smooth(duration: 0.25), value: store.arranged.map(\.id))
        .onAppear { store.refresh() }
        .onDisappear { store.deselectAll() }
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
                GeometryReader { area in
                    ScrollView { grid(minHeight: area.size.height) }
                        .scrollIndicators(.automatic)
                }
                footer
            }
        }
    }

    private func grid(minHeight: CGFloat) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(TrayGrid.tile.width), spacing: TrayGrid.spacing), count: TrayGrid.columns),
                  spacing: TrayGrid.spacing) {
            ForEach(store.arranged) {
                TrayItemView(item: $0, store: store)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
        .padding(.horizontal, TrayGrid.padding.width)
        .padding(.vertical, TrayGrid.padding.height)
        .frame(minHeight: minHeight, alignment: .top)
        .background {
            MarqueeArea(
                onBegin: { store.beginMarquee(isAdding: $0) },
                onChange: {
                    marquee.wrappedValue = $0
                    store.updateMarquee($0)
                },
                onEnd: { marquee.wrappedValue = nil }
            )
        }
        .overlay(alignment: .topLeading) {
            if let rect = marquee.wrappedValue {
                Rectangle()
                    .fill(.white.opacity(0.14))
                    .strokeBorder(.white.opacity(0.6), lineWidth: 1)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                    .allowsHitTesting(false)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Text(store.status ?? countText).foregroundStyle(.secondary).lineLimit(1)
            Spacer()
            if store.items.count > 1 {
                sortMenu
                if store.selection.isEmpty {
                    Button("Select All") { store.selectAll() }.buttonStyle(.quiet)
                } else {
                    Button("Deselect") { store.deselectAll() }.buttonStyle(.quiet)
                }
            }
            Button(store.selection.isEmpty ? "Clear" : "Remove") {
                if store.selection.isEmpty { store.removeAll() } else { store.remove(store.selection) }
            }
            .buttonStyle(.quiet)
            .help(store.selection.isEmpty ? "Empties the tray. Your files stay where they are."
                : "Takes the selected files out of the tray. They stay where they are.")
        }
        .font(.system(size: 11, weight: .medium))
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    private var countText: String {
        if !store.selection.isEmpty { return "\(store.selection.count) of \(store.items.count) selected" }
        return "\(store.items.count) \(store.items.count == 1 ? "item" : "items")"
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort by", selection: Binding(get: { store.sort }, set: { store.setSort($0) })) {
                ForEach(TraySort.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            Toggle("Reverse Order", isOn: Binding(get: { store.isReversed }, set: { store.setSort(store.sort, isReversed: $0) }))
        } label: {
            Label("Sort", systemImage: "arrow.up.arrow.down")
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.quiet)
        .fixedSize()
        .help("Sorted by \(store.sort.title)")
    }

    private var airDropButton: some View {
        Button { store.airDrop(store.urlsToShare) } label: {
            VStack(spacing: 6) {
                Image(systemName: "dot.radiowaves.up.forward").font(.system(size: 22, weight: .medium))
                Text(store.selection.isEmpty ? "AirDrop" : "AirDrop \(store.urlsToShare.count)").font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(store.dropZone == .airDrop || !store.urlsToShare.isEmpty ? .primary : .secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(zoneBackground(isTargeted: store.dropZone == .airDrop))
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.pressable)
        .help("Drop files here to AirDrop them, or click to send the selected files, or everything if none are selected")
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

    private var isSelected: Bool { store.selection.contains(item.id) }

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
        .frame(width: TrayGrid.contentWidth, height: TrayGrid.tile.height)
        .opacity(item.isMissing ? 0.35 : 1)
        .background {
            RoundedRectangle(cornerRadius: 10)
                .fill(.white.opacity(isSelected ? 0.24 : isHovered.wrappedValue ? 0.1 : 0))
                .strokeBorder(.white.opacity(isSelected ? 0.6 : 0), lineWidth: 1)
        }
        .overlay { FileDragView(item: item, store: store) }
        .overlay(alignment: .topTrailing) {
            if isHovered.wrappedValue {
                Button { store.remove([item.id]) } label: {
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
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { isHovered.wrappedValue = $0 }
        .help(item.isMissing ? "\(item.url.lastPathComponent) can't be found" : item.url.path)
    }
}
