import SwiftUI

extension PerchModule {
    static let notesID = "notes"

    static func notes(_ store: NotesStore) -> PerchModule {
        PerchModule(id: notesID, title: "Notes", symbol: "note.text", size: CGSize(width: 540, height: 244)) {
            AnyView(NotesView(store: store))
        }
    }
}

private struct NotesView: View {
    let store: NotesStore

    var body: some View {
        Group {
            if store.isUnreadable {
                Text("Your notes couldn't be read, so they've been left as they are.\nThey're in Library/Application Support/Perch/notes.txt")
                    .font(.system(size: 12)).foregroundStyle(.orange).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                editor
            }
        }
        .padding(.top, 10)
        .onDisappear { store.save() }
    }

    private var editor: some View {
        TextEditor(text: Binding(get: { store.text }, set: { store.text = $0 }))
            .font(.system(size: 13))
            .scrollContentBackground(.hidden)
            .scrollIndicators(.automatic)
            .accessibilityLabel("Notes")
            .background(alignment: .topLeading) {
                if store.text.isEmpty {
                    Text("Jot something down. It's saved on this Mac.")
                        .font(.system(size: 13)).foregroundStyle(.white.opacity(0.5))
                        // Lines up with the editor's own margin.
                        .padding(.leading, 5)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: 16))
    }
}
