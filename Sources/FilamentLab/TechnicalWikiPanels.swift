import SwiftUI
import FilamentLabCore
import FilamentLabAI

struct TechnicalWikiPages: View {
    let wiki: TechnicalWiki
    let current: [UUID: WikiSource]
    let text: InterfaceText
    let open: (WikiSource) -> Void

    var body: some View {
        let active = wiki.sources.filter { WikiSourceStatus(source: $0, current: current[$0.record.attemptID]) == .current }
        VStack(alignment: .leading, spacing: 16) {
            if wiki.sources.isEmpty { Text(text.wiki(.empty)).foregroundStyle(.secondary) }
            ForEach(WikiCategory.allCases) { category in
                VStack(alignment: .leading, spacing: 9) {
                    Text(category.title(text)).font(.headline).accessibilityAddTraits(.isHeader)
                    let matches = category.sources(in: active)
                    if matches.isEmpty { Text(text.wiki(.noSources)).foregroundStyle(.secondary) }
                    ForEach(matches) { source in
                        VStack(alignment: .leading, spacing: 4) {
                            WikiSourceButton(source: source, status: .current, text: text) { open(source) }
                            let overview = category.overview(source).prefix(2).map {
                                text.wikiTopic($0.topic) + " · " + text.wikiValue($0) + " (" + text.wikiBasis($0.basis) + ")"
                            }
                            if !overview.isEmpty {
                                Text(overview.joined(separator: "  ·  "))
                                    .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.35), in: .rect(cornerRadius: 12))
            }
        }
    }
}

struct WikiSourceButton: View {
    let source: WikiSource
    let status: WikiSourceStatus
    let text: InterfaceText
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "doc.text")
                Text(Self.label(source, text: text)).lineLimit(1)
                Spacer(minLength: 10)
                Text(text.wikiStatus(status)).font(.caption).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
        }.buttonStyle(.plain)
    }

    static func label(_ source: WikiSource, text: InterfaceText) -> String {
        let printer = source.record.facts.first(where: { $0.topic == .printer })?.value ?? text(.unknownPrinter)
        return [printer, text.printDate(source.record.date), String(source.revision.prefix(8))].joined(separator: " · ")
    }
}

struct WikiFactRow: View {
    let fact: WikiFact
    let text: InterfaceText
    var highlighted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                if highlighted { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                Text(text.wikiTopic(fact.topic)).fontWeight(.semibold)
                Text(text.wikiValue(fact)).textSelection(.enabled)
            }
            Text([text.wikiBasis(fact.basis), fact.origin?.scope].compactMap { $0 }.filter { !$0.isEmpty }
                .joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct WikiSourceDetail: View {
    let source: WikiSource
    let status: WikiSourceStatus
    let text: InterfaceText
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(source.record.modelTitle).font(.title2.bold())
                    Text(WikiSourceButton.label(source, text: text)).foregroundStyle(.secondary)
                    Text(text.wikiStatus(status)).font(.callout)
                }
                Spacer()
                Button(text(.close)) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(source.record.attemptID.uuidString).font(.caption.monospaced()).textSelection(.enabled)
                    if let context = source.record.context {
                        ForEach(ComparisonDimension.allCases) { dimension in
                            let value = dimensionValue(dimension, context: context)
                            if !value.isEmpty { LabeledContent(text.comparisonDimension(dimension), value: value) }
                        }
                    }
                    ForEach(Array(source.record.facts.enumerated()), id: \.offset) { _, fact in
                        WikiFactRow(fact: fact, text: text)
                        if let origin = fact.origin {
                            Text([origin.format.rawValue, origin.attachmentID.uuidString, origin.observationID]
                                .joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                            if origin.corrected { Text(text.local("Lettura corretta", "Corrected reading")).font(.caption) }
                        }
                        Divider()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.padding(20).frame(width: 640, height: 480)
    }

    private func dimensionValue(_ dimension: ComparisonDimension, context: PrintComparisonContext) -> String {
        switch dimension {
        case .revision: context.revision
        case .part: context.part
        case .plate: context.plate
        case .profile: context.profile
        }
    }
}

struct WikiIngestView: View {
    let sources: [WikiSource]
    let text: InterfaceText
    let save: (Set<WikiReference>) -> Void
    @State private var selected = Set<WikiReference>()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text.wiki(.ingest)).font(.headline)
            Text(text.wiki(.selectionHelp)).foregroundStyle(.secondary)
            if sources.isEmpty { Text(text.wiki(.noSources)).foregroundStyle(.secondary) }
            List(sources) { source in
                Toggle(isOn: Binding(get: { selected.contains(source.reference) }, set: {
                    if $0 { selected.insert(source.reference) } else { selected.remove(source.reference) }
                })) {
                    VStack(alignment: .leading) {
                        Text(WikiSourceButton.label(source, text: text))
                        if source.record.archived {
                            Text(text.wiki(.archived)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            HStack {
                Spacer()
                Button(text(.cancel)) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(text(.save)) { save(selected); dismiss() }.keyboardShortcut(.defaultAction)
                    .disabled(selected.isEmpty)
            }
        }.padding(18).frame(width: 580, height: 350)
    }
}

struct WikiNoteEditor: View {
    let note: WikiNote
    let sources: [WikiSource]
    let saved: Set<WikiReference>
    let text: InterfaceText
    let save: (WikiNote) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var bodyText: String
    @State private var selected: Set<WikiReference>
    @State private var failure: String?

    init(note: WikiNote, sources: [WikiSource], saved: Set<WikiReference>, text: InterfaceText,
         save: @escaping (WikiNote) throws -> Void) {
        self.note = note
        self.sources = sources
        self.saved = saved
        self.text = text
        self.save = save
        _title = State(initialValue: note.title)
        _bodyText = State(initialValue: note.body)
        _selected = State(initialValue: Set(note.sources))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(text.wiki(.noteTitle), text: $title)
            TextEditor(text: $bodyText)
                .font(.body.monospaced())
                .accessibilityLabel(text.wiki(.noteBody))
                .frame(minHeight: 125)
            Text(text.wiki(.sources)).font(.headline)
            List(sources.reversed()) { source in
                Toggle(WikiSourceButton.label(source, text: text), isOn: Binding(
                    get: { selected.contains(source.reference) },
                    set: { if $0 { selected.insert(source.reference) } else { selected.remove(source.reference) } }
                ))
            }.frame(height: 130)
            if let failure { Text(failure).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button(text(.cancel)) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(selected.isSubset(of: saved) ? text(.save) : text.wiki(.saveSources)) { commit() }
                    .keyboardShortcut(.defaultAction)
            }
        }.padding(18).frame(width: 560, height: 420)
    }

    private func commit() {
        do {
            try save(WikiNote(id: note.id, title: title, body: bodyText,
                              sources: sources.map(\.reference).filter(selected.contains)))
            dismiss()
        } catch {
            failure = error is WikiWorkspaceError ? text.wiki(.stale) : text.error(error)
        }
    }
}

struct WikiRequestReview: View {
    let destination: String
    let model: String
    let request: WikiAIRequest
    let text: InterfaceText
    let send: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text.wiki(.outgoing)).font(.headline)
            Text(destination + " · " + model).textSelection(.enabled)
            ScrollView {
                Text(verbatim: request.instructions + "\n\n" + request.input)
                    .font(.callout.monospaced()).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button(text(.cancel)) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(text.wiki(.send)) { dismiss(); send() }
            }
        }.padding(18).frame(width: 640, height: 390)
    }
}
