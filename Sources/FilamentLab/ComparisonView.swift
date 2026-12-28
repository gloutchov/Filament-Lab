import SwiftUI
import FilamentLabCore
import FilamentLabStorage

struct ComparisonView: View {
    let model: PrintModel
    let attempts: [PrintAttempt]
    let store: PrintStore
    let text: InterfaceText
    @Environment(\.dismiss) private var dismiss
    @State private var filters: [ComparisonDimension: ComparisonFilter] = [:]
    @State private var selected: [UUID] = []
    @State private var note = ""
    @State private var noteReady = false
    @State private var showingNote = false
    @State private var saved = false
    @State private var error: Error?

    private let filterDimensions: [ComparisonDimension] = [.revision, .part, .plate]

    private var ordered: [PrintAttempt] { PrintComparison.attempts(for: model.id, in: attempts) }

    private var matching: [PrintAttempt] {
        ordered.filter { attempt in
            filterDimensions.allSatisfy { field in
                (filters[field] ?? .all).includes(field.value(in: attempt))
            }
        }
    }

    private var visibleIDs: [UUID] {
        let matches = matching
        let available = Set(matches.map(\.id))
        let chosen = selected.filter(available.contains)
        return chosen.isEmpty ? Array(matches.prefix(3).map(\.id)) : chosen
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                header
                HStack(spacing: 16) {
                    ForEach(filterDimensions, content: filterPicker)
                }
                attemptControls
                Text(text.comparison(.comparisonHelp)).font(.caption).foregroundStyle(.secondary)
            }
            .padding(18)
            Divider()
            comparison
            Divider()
            footer.padding(14)
        }
        .frame(minWidth: 700, idealWidth: 960, minHeight: 510, idealHeight: 700)
        .environment(\.locale, text.language.locale)
        .task { loadNote() }
        .sheet(isPresented: $showingNote) {
            ComparisonNoteEditor(initialText: note, text: text) { updated in
                let value = ComparisonNote(modelID: model.id, attemptIDs: visibleIDs, text: updated)
                try store.saveComparisonNote(value)
                note = try store.comparisonNote(for: model.id)?.text ?? ""
                saved = true
            }
        }
        .alert(text(.operationFailed), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } }
        )) {
            Button(text(.close)) { error = nil }
        } message: {
            if let error { Text(text.error(error)) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(text.comparison(.open), systemImage: "rectangle.split.3x1")
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Text(model.title).foregroundStyle(.secondary).textSelection(.enabled)
        }
    }

    private func filterPicker(_ dimension: ComparisonDimension) -> some View {
        let options = Set(ordered.map { dimension.value(in: $0) }.filter { !$0.isEmpty })
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return Picker(text.comparisonDimension(dimension), selection: Binding(
            get: { filters[dimension] ?? .all },
            set: { filters[dimension] = $0 }
        )) {
            Text(text(.all)).tag(ComparisonFilter.all)
            Text(text.comparison(.unspecified)).tag(ComparisonFilter.unspecified)
            ForEach(options, id: \.self) { Text($0).tag(ComparisonFilter.value($0)) }
        }
        .frame(maxWidth: .infinity)
    }

    private var attemptControls: some View {
        let shown = visibleIDs
        let records = matching
        return HStack(spacing: 16) {
            Menu {
                ForEach(records) { attempt in
                    let included = shown.contains(attempt.id)
                    Button {
                        selected = included ? shown.filter { $0 != attempt.id } : shown + [attempt.id]
                    } label: {
                        if included { Label(attemptLabel(attempt), systemImage: "checkmark") }
                        else { Text(attemptLabel(attempt)) }
                    }
                    .disabled(included && shown.count == 1)
                }
            } label: {
                Label(text.comparison(.chooseAttempts) + " (\(shown.count))", systemImage: "checklist")
            }
            .fixedSize()
            .disabled(records.isEmpty)
            if let initial = shown.first {
                Picker(text.comparison(.reference), selection: Binding(
                    get: { visibleIDs.first ?? initial },
                    set: { id in selected = [id] + visibleIDs.filter { $0 != id } }
                )) {
                    ForEach(records.filter { shown.contains($0.id) }) {
                        Text(attemptLabel($0)).tag($0.id)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var comparison: some View {
        let indexed = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($0.element.id, $0.offset + 1) })
        let records = Dictionary(uniqueKeysWithValues: matching.map { ($0.id, $0) })
        let columns = visibleIDs.compactMap { records[$0].map(ComparisonColumn.init) }
        if columns.isEmpty {
            ContentUnavailableView(text.comparison(ordered.isEmpty ? .noAttempts : .noMatchingAttempts),
                                   systemImage: "rectangle.split.3x1")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ComparisonTable(columns: columns, attemptNumbers: indexed, store: store, text: text)
        }
    }

    private var footer: some View {
        HStack {
            Button {
                saved = false
                showingNote = true
            } label: {
                Label(text.comparison(.note), systemImage: note.isEmpty ? "note.text" : "note.text.badge.checkmark")
            }
            .disabled(!noteReady)
            if saved { Text(text.comparison(.saved)).foregroundStyle(.secondary) }
            Spacer()
            Button(text(.close)) { dismiss() }.keyboardShortcut(.cancelAction)
        }
    }

    private func attemptLabel(_ attempt: PrintAttempt) -> String {
        let rank = ordered.firstIndex { $0.id == attempt.id }.map { $0 + 1 } ?? 0
        let printer = attempt.printer.isEmpty ? text(.unknownPrinter) : attempt.printer
        return "#\(rank) · \(printer) · " + text.printDate(attempt.date)
    }

    private func loadNote() {
        do {
            let existing = try store.comparisonNote(for: model.id)
            note = existing?.text ?? ""
            selected = existing?.attemptIDs ?? []
            noteReady = true
        } catch { self.error = error }
    }
}

private struct ComparisonNoteEditor: View {
    let text: InterfaceText
    let save: (String) throws -> Void
    let hasNote: Bool
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var draft: String
    @State private var error: Error?
    @State private var confirmingRemoval = false

    init(initialText: String, text: InterfaceText, save: @escaping (String) throws -> Void) {
        self.text = text
        self.save = save
        hasNote = !initialText.isEmpty
        _draft = State(initialValue: initialText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text.comparison(.note)).font(.title2.bold())
            Text(text.comparison(.noteHelp)).foregroundStyle(.secondary)
            TextEditor(text: $draft)
                .font(.body)
                .focused($focused)
                .accessibilityLabel(text.comparison(.note))
                .border(Color.secondary.opacity(0.35))
            HStack {
                if let error { Text(text.error(error)).foregroundStyle(.red) }
                Spacer()
                Button(text(.cancel), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(text(.save)) {
                    if hasNote && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        confirmingRemoval = true
                    } else { persist() }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!hasNote && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 500, height: 330)
        .defaultFocus($focused, true)
        .alert(text.comparison(.removeNote), isPresented: $confirmingRemoval) {
            Button(text(.cancel), role: .cancel) {}
            Button(text.comparison(.removeNote), role: .destructive, action: persist)
        }
    }

    private func persist() {
        do { try save(draft); dismiss() }
        catch { self.error = error }
    }
}
