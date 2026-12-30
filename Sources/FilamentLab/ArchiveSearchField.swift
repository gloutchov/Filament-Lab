import SwiftUI

struct ArchiveSearchField: View {
    @Binding var query: String
    let text: InterfaceText
    let focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(text(.searchArchive), text: $query)
                .textFieldStyle(.plain)
                .focused(focus)
                .onExitCommand {
                    if query.isEmpty { focus.wrappedValue = false } else { query = "" }
                }
            if !query.isEmpty {
                let label = text.local("Cancella ricerca", "Clear search")
                Button {
                    query = ""
                    focus.wrappedValue = true
                } label: {
                    Label(label, systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help(label)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(focus.wrappedValue ? Color.accentColor : Color.clear)
                .allowsHitTesting(false)
        }
    }
}

struct ArchiveSearchCommands: Commands {
    let text: InterfaceText
    let focusSearch: () -> Void

    var body: some Commands {
        CommandGroup(after: .textEditing) {
            Button(text(.searchArchive), action: focusSearch)
                .keyboardShortcut("f", modifiers: .command)
        }
    }
}
