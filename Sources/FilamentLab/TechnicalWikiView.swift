import SwiftUI
import UniformTypeIdentifiers
import FilamentLabCore
import FilamentLabStorage
import FilamentLabAI

struct TechnicalWikiView: View {
    private enum Pane: String, CaseIterable {
        case pages, chat, sources, notes, log

        var label: WikiKey {
            switch self {
            case .pages: .pages
            case .chat: .chat
            case .sources: .sources
            case .notes: .notes
            case .log: .log
            }
        }
    }

    private struct Approval: Identifiable {
        let id = UUID()
        let profile: ArticleAIProfile
        let request: WikiAIRequest
        let turnID: UUID
    }

    let text: InterfaceText
    let configuration: Configuration
    @Environment(\.dismiss) private var dismiss
    @Environment(ArticleAIPreferences.self) private var preferences
    @State private var workspace: TechnicalWikiWorkspace
    @State private var pane = Pane.pages
    @State private var question = ""
    @State private var issue: String?
    @State private var gathering = false
    @State private var viewingSource: WikiSource?
    @State private var editingNote: WikiNote?
    @State private var deletingNote: WikiNote?
    @State private var confirmation = false
    @State private var approval: Approval?
    @State private var working: Task<Void, Never>?
    @State private var export: TechnicalWikiFiles?
    @State private var exporting = false

    init(model: PrintModel, store: PrintStore, configuration: Configuration, text: InterfaceText) {
        self.init(workspace: TechnicalWikiWorkspace(model: model, store: store, limits: configuration.wikiLimits),
                  configuration: configuration, text: text)
    }

    init(workspace: TechnicalWikiWorkspace, configuration: Configuration, text: InterfaceText) {
        self.text = text
        self.configuration = configuration
        _workspace = State(initialValue: workspace)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            Picker(text.wiki(.title), selection: $pane) {
                ForEach(Pane.allCases, id: \.self) { Text(text.wiki($0.label)).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            Divider()
            ScrollView {
                paneContent
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(22)
            }
            if let issue {
                Divider()
                Label(issue, systemImage: "exclamationmark.circle")
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .frame(minWidth: 760, idealWidth: 900, minHeight: 540, idealHeight: 640)
        .onAppear {
            perform { try workspace.load() }
            preferences.refreshKey(preferences.provider(.local))
        }
        .onDisappear { working?.cancel() }
        .sheet(isPresented: $gathering) {
            WikiIngestView(sources: workspace.uncollected, text: text) { selected in
                perform { try workspace.ingest(selected) }
            }
        }
        .sheet(item: $viewingSource) { source in
            WikiSourceDetail(source: source, status: workspace.status(source), text: text)
        }
        .sheet(item: $editingNote) { note in
            WikiNoteEditor(note: note, sources: workspace.citationSources,
                           saved: Set(workspace.journal.sources.map(\.reference)), text: text) { value in
                try workspace.save(value)
            }
        }
        .sheet(item: $approval) { value in
            WikiRequestReview(destination: value.profile.destination, model: value.profile.model,
                              request: value.request, text: text) { send(value) }
        }
        .confirmationDialog(text.wiki(.deleteNote), isPresented: $confirmation, presenting: deletingNote) { note in
            Button(text.wiki(.deleteNote), role: .destructive) { perform { try workspace.delete(note) } }
            Button(text(.cancel), role: .cancel) {}
        } message: { note in
            Text(note.title)
        }
        .fileExporter(isPresented: $exporting, document: export, contentType: .folder,
                      defaultFilename: "Filament-Lab-Wiki") { result in
            perform { _ = try result.get() }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Label(text.wiki(.title), systemImage: "book.closed")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(workspace.model.title).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button(text.wiki(.ingest)) { perform { try workspace.reloadCurrent(); gathering = true } }
                .disabled(!workspace.ready)
            Button(text.wiki(.verify)) { perform { try workspace.verify() } }
                .disabled(workspace.journal.sources.isEmpty)
            Button(text.wiki(.export), action: exportWiki)
                .disabled(!workspace.ready)
            Divider().frame(height: 22)
            Button(text(.close)) { dismiss() }.keyboardShortcut(.cancelAction)
        }
        .padding(20)
    }

    @ViewBuilder private var paneContent: some View {
        switch pane {
        case .pages:
            TechnicalWikiPages(wiki: workspace.journal, current: workspace.current, text: text, open: openSource)
        case .chat: chat
        case .sources:
            VStack(alignment: .leading, spacing: 8) {
                if workspace.journal.sources.isEmpty { Text(text.wiki(.empty)).foregroundStyle(.secondary) }
                ForEach(workspace.journal.sources.reversed()) { source in
                    WikiSourceButton(source: source, status: workspace.status(source), text: text) { openSource(source) }
                }
            }
        case .notes: notes
        case .log:
            VStack(alignment: .leading, spacing: 12) {
                if workspace.journal.events.isEmpty { Text(text.wiki(.noEvents)).foregroundStyle(.secondary) }
                ForEach(workspace.journal.events.reversed()) { event in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(text.wikiEvent(event.kind)).font(.headline)
                        Text(event.date.formatted(.dateTime.year().month().day().hour().minute().locale(text.language.locale)))
                            .foregroundStyle(.secondary)
                        references(event.sources)
                    }
                    Divider()
                }
            }
        }
    }

    private var chat: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(text.wiki(.queryHelp)).foregroundStyle(.secondary)
            HStack {
                TextField(text.wiki(.question), text: $question)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { search() }
                Button(text.wiki(.search), action: search)
                    .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || working != nil)
                if working != nil {
                    ProgressView().controlSize(.small)
                    Button(text(.cancel)) { working?.cancel() }
                }
            }
            if preferences.activeProfile(.local) == nil {
                Text(text.wiki(.noAI)).font(.callout).foregroundStyle(.secondary)
            }
            if workspace.turns.isEmpty && workspace.available.allSatisfy({ $0.record.archived }) {
                Text(text.wiki(.noActiveEvidence)).foregroundStyle(.secondary)
            }
            ForEach(workspace.turns.reversed()) { turn in
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text(turn.question).font(.headline).textSelection(.enabled)
                        Spacer()
                        Button(text.wiki(.ask)) { prepare(turn) }
                            .disabled(turn.result.hits.isEmpty || working != nil || preferences.activeProfile(.local) == nil)
                        Button(text.wiki(.addNote)) {
                            let hits = turn.selected?.isEmpty == false ? turn.selected ?? [] : turn.result.hits
                            var seen = Set<WikiReference>()
                            let references = hits.map { $0.source.reference }.filter { seen.insert($0).inserted }
                            editingNote = WikiNote(title: "", body: "", sources: references)
                        }
                    }
                    if turn.result.hits.isEmpty {
                        Text(text.wiki(turn.result.hasActiveEvidence ? .noMatch : .noActiveEvidence))
                            .foregroundStyle(.secondary)
                    }
                    if turn.selected?.isEmpty == true { Text(text.wiki(.noSelection)).foregroundStyle(.secondary) }
                    if turn.result.limited || turn.generationLimited { Text(text.wiki(.budget)).foregroundStyle(.secondary) }
                    if !turn.result.differingTopics.isEmpty {
                        Text(text.wiki(.differing)).font(.callout).foregroundStyle(.secondary)
                    }
                    let preferred = turn.selected ?? []
                    let remaining = turn.result.hits.filter { !preferred.contains($0) }
                    ForEach(preferred + remaining) { hit in
                        VStack(alignment: .leading, spacing: 3) {
                            WikiFactRow(fact: hit.fact, text: text, highlighted: preferred.contains(hit))
                            Button {
                                openSource(hit.source)
                            } label: {
                                Label(WikiSourceButton.label(hit.source, text: text), systemImage: "link")
                            }.buttonStyle(.borderless)
                            if workspace.status(hit.source) != .current {
                                Text(text.wikiStatus(workspace.status(hit.source))).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Divider()
            }
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(text.wiki(.addNote)) { editingNote = WikiNote(title: "", body: "", sources: []) }
            if workspace.journal.notes.isEmpty { Text(text.wiki(.noNotes)).foregroundStyle(.secondary) }
            ForEach(workspace.journal.notes) { note in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(note.title).font(.headline)
                        Spacer()
                        Button(text.wiki(.editNote)) { editingNote = note }
                        Button(text.wiki(.deleteNote), role: .destructive) {
                            deletingNote = note
                            confirmation = true
                        }
                    }
                    Text(verbatim: note.body).textSelection(.enabled)
                    references(note.sources)
                }
                Divider()
            }
        }
    }

    private func references(_ references: [WikiReference]) -> some View {
        ForEach(references, id: \.self) { reference in
            if let source = workspace.journal.sources.first(where: { $0.reference == reference }) {
                WikiSourceButton(source: source, status: workspace.status(source), text: text) { openSource(source) }
            }
        }
    }

    private func openSource(_ source: WikiSource) {
        perform { try workspace.reloadCurrent(); viewingSource = source }
    }

    private func search() {
        guard working == nil, !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        perform {
            try workspace.search(question)
            question = ""
        }
    }

    private func prepare(_ turn: TechnicalWikiWorkspace.Turn) {
        perform {
            guard let profile = preferences.activeProfile(.local) else { throw LocalAIError.modelUnavailable }
            try workspace.requireCurrent(turn.result.hits)
            let request = try WikiAIRequest(question: turn.question, result: turn.result, limits: workspace.limits,
                                           italian: text.language.usesItalian)
            approval = Approval(profile: profile, request: request, turnID: turn.id)
        }
    }

    private func send(_ value: Approval) {
        guard working == nil else { return }
        working = Task {
            defer { working = nil }
            do {
                guard preferences.activeProfile(.local) == value.profile else { throw WikiWorkspaceError.stale }
                try workspace.requireCurrent(value.request.hits)
                let provider = value.profile.provider
                let key = provider == .ollama ? nil : try ArticleAICredentials.key(provider)
                let hits = try await DraftService(limits: configuration.aiLimits)
                    .selectWikiEvidence(value.request, provider: provider, port: value.profile.port,
                                        model: value.profile.model, key: key)
                try Task.checkCancellation()
                try workspace.applySelection(hits, for: value.turnID, request: value.request)
            } catch is CancellationError {
                return
            } catch { present(error) }
        }
    }

    private func exportWiki() {
        perform {
            try workspace.reloadCurrent()
            export = TechnicalWikiFiles(model: workspace.model, wiki: workspace.journal, current: workspace.current, text: text)
            exporting = true
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { issue = nil; try action() }
        catch { present(error) }
    }

    private func present(_ error: Error) {
        if error is WikiWorkspaceError { issue = text.wiki(.stale) }
        else if let error = error as? WikiAssistantError {
            issue = error == .emptyEvidence ? text.wiki(.budget) : text(.aiInvalidResponse)
        } else if error is ArchiveError { issue = text.error(error) }
        else { issue = text.aiError(error) }
    }
}
