import SwiftUI
import AppKit
import FilamentLabCore
import FilamentLabStorage

struct LibraryView: View {
    let library: LibraryState
    let text: InterfaceText
    let requestedSearch: Bool
    @Environment(ArticleAIPreferences.self) private var aiPreferences
    @State private var filter = ArchiveFilter()
    @FocusState private var archiveSearchFocused: Bool
    @State private var selectedID: UUID?
    @State private var sheet: EntrySheet?
    @State private var importing = false
    @State private var validatingBackup = false
    @State private var pendingRestore: RestorePreview?
    @State private var confirmingRestore = false
    @State private var pendingDeletion: ModelDeletion?
    @State private var confirmingDeletion = false
    @State private var editingModel: PrintModel?
    @State private var comparingModel: PrintModel?
    @State private var showingChat = false
    @State private var chats = MemoryChats()
    @State private var map: MapSelection?
    @State private var jump: AttemptJump?
    @State private var startupPosts: [Article] = []
    @State private var startupReview: Article?
    @State private var checkedTags = false

    private struct MapSelection: Identifiable {
        let id = UUID()
        let graph: MemoryGraph
    }
    @State private var editingArticle: ArticleEntry?
    @State private var queuedArticle: ArticleEntry?
    @State private var showingBlog = false

    private var groupedAttempts: [UUID: [PrintAttempt]] {
        Dictionary(grouping: library.attempts, by: \.modelID)
    }

    private var archiveInteractionInProgress: Bool {
        sheet != nil || editingArticle != nil || queuedArticle != nil || showingBlog
            || editingModel != nil || comparingModel != nil || map != nil || startupReview != nil
            || importing || validatingBackup || confirmingRestore || confirmingDeletion
    }

    var body: some View {
        Group {
            if let error = library.startupError {
                ContentUnavailableView {
                    Label(text(.archiveUnavailable), systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text(text.error(error))
                } actions: {
                    Button(text.local("Riprova", "Try again")) { library.reopenArchive() }
                    SettingsLink { Text(text.local("Apri Impostazioni", "Open Settings")) }
                }
                    .frame(minWidth: 480, minHeight: 300)
            } else {
                navigation
            }
        }
        .frame(minWidth: 780, minHeight: 570)
        .disabled(library.relocatingArchive)
        .onChange(of: archiveInteractionInProgress, initial: true) { _, busy in
            library.archiveInUse = busy
        }
        .onChange(of: requestedSearch) { archiveSearchFocused = true }
        .sheet(item: $sheet, onDismiss: {
            editingArticle = queuedArticle
            queuedArticle = nil
        }) { entry in
            if let store = library.store {
                AttemptEditor(entry: entry, models: library.models.filter { !$0.archived }, text: text,
                              configuration: library.config, stage: store.importStaging) { model, attempt, photos, attachments in
                    try library.save(model, attempt, photos, attachments)
                    filter = ArchiveFilter()
                    if model.archived || attempt.archived { filter.scope = .all }
                    selectedID = model.id
                    if entry.attempt == nil {
                        let saved = library.attempts.first { $0.id == attempt.id } ?? attempt
                        queuedArticle = ArticleEntry(model: model, attempt: saved)
                    }
                }
            }
        }
        .sheet(item: $editingArticle) { entry in
            if let store = library.store {
                ArticleEditor(entry: entry, store: store, config: library.config, text: text)
            }
        }
        .sheet(isPresented: $showingBlog) {
            if let store = library.store {
                BlogView(store: store, config: library.config, text: text)
            }
        }
        .sheet(item: $editingModel) { model in
            ModelEditor(model: model, text: text) { changed in
                guard let store = library.store else { throw ArchiveError.unavailable }
                try store.update(changed)
                try library.reload()
                library.activity = .saved
            }
        }
        .sheet(item: $comparingModel) { model in
            if let store = library.store {
                ComparisonView(model: model, attempts: groupedAttempts[model.id] ?? [], store: store, text: text)
            }
        }
        .sheet(item: $map) { map in
            MemoryMap(graph: map.graph, text: text,
                      open: { openPrint($0); self.map = nil }, close: { self.map = nil })
        }
        .sheet(item: $startupReview, onDismiss: nextStartupReview) { article in
            if let store = library.store {
                ArticleTagReview(article: article, store: store, config: library.config, text: text,
                                 skipAll: { startupPosts.removeAll(); startupReview = nil }) { _ in
                    startupReview = nil
                }
            }
        }
        .task {
            guard !checkedTags, let store = library.store else { return }
            checkedTags = true
            for mode in ArticleAIMode.allCases where aiPreferences.isEnabled(mode) {
                aiPreferences.refreshKey(aiPreferences.provider(mode))
            }
            guard aiPreferences.automaticallyTags else { return }
            library.record {
                startupPosts = try store.articles().filter { $0.tags.isEmpty }
                    .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                nextStartupReview()
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [BackupFile.type, .data], onCompletion: prepare)
        .alert(text(.restoreArchiveTitle), isPresented: $confirmingRestore,
               presenting: pendingRestore) { preview in
            Button(text(.cancel), role: .cancel) { pendingRestore = nil }
            Button(text(.restore), role: .destructive) {
                library.record {
                    guard let store = library.store else { throw ArchiveError.unavailable }
                    try store.restore(preview)
                    try library.reload()
                    selectedID = nil
                    chats.reset()
                    filter = ArchiveFilter()
                    library.activity = .restored
                }
                pendingRestore = nil
            }
        } message: { preview in
            Text(text(.restoreConfirmation))
            + Text("\n\(preview.models) " + text(.models)
                   + " · \(preview.attempts) " + text(.attempts)
                   + " · \(preview.photos) " + text(.photoCountUnit)
                   + " · \(preview.attachments) " + text(.attachmentCountUnit)
                   + " · \(preview.comparisonNotes) " + text.comparison(.notesCount))
        }
        .alert(text(.deleteModelTitle), isPresented: $confirmingDeletion, presenting: pendingDeletion) { deletion in
            Button(text(.cancel), role: .cancel) { pendingDeletion = nil }
            Button(text(.deleteModel), role: .destructive) {
                library.record {
                    guard let store = library.store else { throw ArchiveError.unavailable }
                    try store.deleteModel(deletion)
                    try library.reload()
                    if selectedID == deletion.model.id { selectedID = nil }
                    library.activity = .deleted
                }
                pendingDeletion = nil
            }
        } message: { deletion in
            Text(text.modelDeletionMessage(deletion.model.title, attempts: deletion.attemptCount))
            if deletion.hasComparisonNote { Text(text.comparison(.deleteNote)) }
        }
        .alert(text(.operationFailed), isPresented: Binding(
            get: { library.issue != nil }, set: { if !$0 { library.issue = nil } }
        )) {
            Button(text(.close)) { library.issue = nil }
        } message: {
            if let error = library.issue { Text(text.error(error)) }
        }
    }

    private var navigation: some View {
        let groups = groupedAttempts
        let shownModels = filter.orderedModels(library.models, attemptsByModel: groups)
        return NavigationSplitView {
            VStack(spacing: 0) {
                Picker(text(.archive), selection: $filter.scope) {
                    ForEach(ArchiveScope.allCases) { scope in Text(text.scope(scope)).tag(scope) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .padding(10)

                ArchiveSearchField(query: $filter.query, text: text, focus: $archiveSearchFocused)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)

                List(selection: $selectedID) {
                    ForEach(shownModels) { model in
                        Label(model.title, systemImage: model.archived ? "archivebox" : "cube")
                            .tag(model.id)
                    }
                }
                .listStyle(.sidebar)
                .onExitCommand { selectedID = nil }
                Divider()
                HStack {
                    Text(shownModels.count.formatted() + " " + text(.visibleModels))
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if selectedID != nil {
                        Button { selectedID = nil } label: { Image(systemName: "xmark.circle") }
                            .buttonStyle(.borderless)
                            .help(text.local("Deseleziona la stampa", "Clear print selection"))
                    }
                }
                .padding(10)
            }
            .navigationTitle(text(.archive))
            .navigationSplitViewColumnWidth(min: 200, ideal: 246)
        } detail: {
            HSplitView {
                VStack(spacing: 0) {
                    if let model = shownModels.first(where: { $0.id == selectedID }) {
                        ModelDetail(model: model, attempts: filter.visible(groups[model.id] ?? [], for: model),
                                    library: library, text: text, jump: jump,
                                    compare: { comparingModel = model },
                                    add: { sheet = EntrySheet(modelID: model.id) },
                                    editModel: { editingModel = model },
                                    deleteModel: { requestDeletion(model) },
                                    editArticle: { editingArticle = ArticleEntry(model: model, attempt: $0) },
                                    editAttempt: { attempt in
                            library.record {
                                let photos = try library.store?.photos(for: attempt.id) ?? []
                                sheet = EntrySheet(modelID: model.id, model: model, attempt: attempt, photos: photos)
                            }
                        })
                    } else {
                        landing(hasVisibleModels: !shownModels.isEmpty)
                    }
                    if library.usedFallback {
                        Text(text(.configurationFallback))
                            .foregroundStyle(.secondary).font(.caption).padding(8)
                    }
                    if validatingBackup {
                        ProgressView(text(.checkingTheBackup))
                            .controlSize(.small).padding(10)
                    }
                    if let activity = library.activity {
                        Divider()
                        activityMessage(activity).frame(maxWidth: .infinity, alignment: .leading).padding(10)
                    }
                }
                .frame(minWidth: 350)
                if showingChat, let store = library.store {
                    MemoryChat(chats: chats, store: store, config: library.config, text: text,
                               open: openPrint, close: { showingChat = false })
                }
            }
            .navigationTitle("Filament Lab")
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Toggle(isOn: $showingChat) {
                        Label(text.local("Chat AI", "AI chat"), systemImage: "sidebar.right")
                    }
                    .toggleStyle(.button)
                    .help(text.local("Apri o chiudi la chat AI", "Show or hide AI chat"))
                }
                ToolbarItem {
                    Button { sheet = EntrySheet(modelID: nil) } label: {
                        Label(text(.newPrint), systemImage: "plus")
                    }
                    .keyboardShortcut("n")
                    .help(text(.newPrint))
                }
                ToolbarItem {
                    Menu {
                        Button(text(.exportBackup)) { exportBackup() }
                        Button(text(.restoreFromBackup)) { importing = true }
                    } label: {
                        Label(text(.backup), systemImage: "externaldrive")
                    }
                    .disabled(validatingBackup)
                }
                ToolbarItem {
                    Button(action: showMap) {
                        Label(text.local("Memoria 3D", "3D memory"), systemImage: "point.3.connected.trianglepath.dotted")
                    }
                    .help(text.local("Memoria 3D", "3D memory"))
                }
                ToolbarItem {
                    Button { showingBlog = true } label: {
                        Label(text.blog(.blog), systemImage: "globe")
                    }
                    .help(text.blog(.blog))
                }
                ToolbarItem { filters }
            }
        }
    }

    private func nextStartupReview() {
        guard startupReview == nil, !startupPosts.isEmpty else { return }
        startupReview = startupPosts.removeFirst()
    }

    private func showMap() {
        library.record {
            guard let store = library.store else { throw ArchiveError.unavailable }
            map = MapSelection(graph: MemoryGraph(sources: try store.memorySources()))
        }
    }

    private func openPrint(_ source: WikiSource) {
        guard let attempt = library.attempts.first(where: { $0.id == source.record.attemptID }) else {
            library.issue = ArchiveError.invalidEntry
            return
        }
        filter = ArchiveFilter()
        filter.scope = .all
        selectedID = attempt.modelID
        jump = AttemptJump(attemptID: attempt.id)
    }

    private func landing(hasVisibleModels: Bool) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "shippingbox")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(library.models.isEmpty ? text(.addYourFirstPrint) :
                    text(.selectAModel))
                .font(.title2.weight(.semibold))
            if library.models.isEmpty {
                Button(text(.newPrint)) { sheet = EntrySheet(modelID: nil) }
                    .buttonStyle(.borderedProminent)
            } else if !hasVisibleModels {
                Text(text(.noModelsMatchTheseFilters))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var filters: some View {
        FilterButton(filter: $filter, text: text)
    }

    private func activityMessage(_ activity: LibraryState.Activity) -> some View {
        let label = switch activity {
        case .saved: text(.changesSaved)
        case .exported: text(.backupExported)
        case .restored: text(.archiveRestored)
        case .deleted: text(.modelDeleted)
        case .attemptDeleted: text(.attemptDeleted)
        }
        return Label(label, systemImage: "checkmark.circle").font(.caption).foregroundStyle(.secondary)
    }

    private func requestDeletion(_ model: PrintModel) {
        library.record {
            guard let store = library.store else { throw ArchiveError.unavailable }
            pendingDeletion = try store.prepareModelDeletion(model.id)
            confirmingDeletion = true
        }
    }

    private func exportBackup() {
        library.record {
            guard let store = library.store else { throw ArchiveError.unavailable }
            // Select a directory so the sandbox grants access to the adjacent staging
            // file as well as the final backup. A dated filename avoids replacement.
            let panel = NSOpenPanel()
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false
            panel.prompt = text.local("Esporta qui", "Export here")
            panel.message = text.local("Scegli una cartella privata per il backup.", "Choose a private folder for the backup.")
            guard panel.runModal() == .OK, let directory = panel.url else { return }
            let scoped = directory.startAccessingSecurityScopedResource()
            defer { if scoped { directory.stopAccessingSecurityScopedResource() } }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
            let url = directory.appendingPathComponent("Filament-Lab-\(formatter.string(from: .now)).filamentbackup")
            try store.writeBackup(to: url)
            library.activity = .exported
        }
    }

    private func prepare(_ result: Result<URL, Error>) {
        library.record {
            let url = try result.get()
            let config = library.config
            validatingBackup = true
            Task {
                defer { validatingBackup = false }
                do {
                    pendingRestore = try await Task.detached {
                        try RestorePreview.read(url, configuration: config)
                    }.value
                    confirmingRestore = true
                } catch { library.issue = error }
            }
        }
    }
}

private struct FilterButton: View {
    @Binding var filter: ArchiveFilter
    let text: InterfaceText
    @State private var show = false

    var body: some View {
        Button { show.toggle() } label: {
            Label(text(.filters), systemImage: "line.3.horizontal.decrease")
        }
        .popover(isPresented: $show) {
            Form {
                TextField(text(.printer), text: $filter.printer)
                TextField(text(.material), text: $filter.material)
                Picker(text(.outcome), selection: $filter.outcome) {
                    Text(text(.any)).tag(nil as PrintOutcome?)
                    ForEach(PrintOutcome.allCases) { value in Text(text.outcome(value)).tag(Optional(value)) }
                }
                Button(text(.clearTheseFilters)) {
                    filter.printer = ""
                    filter.material = ""
                    filter.outcome = nil
                }
            }
            .padding(18).frame(width: 320)
        }
    }
}
