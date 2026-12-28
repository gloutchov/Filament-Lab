import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers
import FilamentLabAI
import FilamentLabCore
import FilamentLabDocument
import FilamentLabStorage

struct ArticleEntry: Identifiable {
    let model: PrintModel
    let attempt: PrintAttempt
    var id: UUID { attempt.id }
}

@MainActor
struct ArticleEditor: View {
    private struct DraftRevision {
        let article: Article
        let token: UUID
    }

    private enum Panel: Identifiable {
        case photos, sources
        case ai(DraftRevision)
        case correction(StoryCorrection, selectedOnly: Bool, revision: DraftRevision)
        case preview(ArticlePDF)

        var id: String {
            switch self {
            case .photos: "photos"
            case .sources: "sources"
            case .ai: "ai"
            case .correction: "correction"
            case .preview: "preview"
            }
        }
    }

    let entry: ArticleEntry
    let store: PrintStore
    let config: Configuration
    let text: InterfaceText
    @Environment(ArticleAIPreferences.self) private var aiPreferences
    @Environment(\.dismiss) private var dismiss
    @State private var controller: StoryTextController
    @State private var draft: Article
    @State private var editToken = UUID()
    @State private var saved: Article
    @State private var tagReview: Article?
    @State private var storedRevision: UUID?
    @State private var photos: [PrintPhoto] = []
    @State private var displayPhotos: [UUID: StoryPhoto] = [:]
    @State private var selection = StorySelection()
    @State private var loaded = false
    @State private var panel: Panel?
    @State private var issue: String?
    @State private var showDiscard = false
    @State private var editingLink = false
    @State private var link = ""
    @State private var linkRange = NSRange()
    @State private var pdf: ArticlePDF?
    @State private var exporting = false
    @State private var printData = PrintDataSelection()
    @State private var showPDFOptions = false

    init(entry: ArticleEntry, store: PrintStore, config: Configuration, text: InterfaceText) {
        self.entry = entry
        self.store = store
        self.config = config
        self.text = text
        let title = String(entry.model.title.prefix(120))
        let initial = Article(attemptID: entry.id, title: title)
        _draft = State(initialValue: initial)
        _saved = State(initialValue: initial)
        _controller = State(initialValue: StoryTextController(limits: config.editorial))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(text(.article)).font(.headline)
                Spacer()
                if draft != saved {
                    Text(text(.unsaved)).foregroundStyle(.secondary)
                } else if storedRevision != nil {
                    Text(text(.changesSaved)).foregroundStyle(.secondary)
                }
                Button(text(.close), action: close).keyboardShortcut(.cancelAction)
                Button(text(.save), action: save).keyboardShortcut("s").disabled(!loaded)
            }.padding()
            Divider()
            if loaded {
                TextField(text(.title), text: $draft.title)
                    .font(.title2.weight(.semibold))
                    .textFieldStyle(.plain)
                    .padding()
                tagSummary
                toolbar.padding([.horizontal, .bottom])
                Divider()
                ArticleTextView(controller: controller, draft: canvas, label: text(.articleBody)) {
                    story, images in
                    draft.story = story
                    draft.photos = images.map { ArticlePhoto(id: $0.id, caption: $0.caption) }
                } selected: { selection = $0 }
                Divider()
                HStack {
                    Button { showPDFOptions.toggle() } label: {
                        Label(text(.pdfContent), systemImage: "list.bullet.rectangle")
                    }
                    .popover(isPresented: $showPDFOptions, arrowEdge: .bottom) {
                        PDFContentOptions(catalog: printCatalog, text: text, selection: $printData)
                    }
                    if printData.enabled, let sheet = printCatalog.sheet(for: printData) {
                        Text(text.pdfRowCount(sheet.lines.count)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(text(.preview)) { makePDF(preview: true) }
                    Button(text(.exportPDF)) { makePDF(preview: false) }
                }.padding()
            }
        }
        .frame(minWidth: 820, minHeight: 575)
        .interactiveDismissDisabled()
        .task { if !loaded { load() } }
        .onChange(of: draft) { editToken = UUID() }
        .sheet(item: $panel, content: makePanel)
        .sheet(item: $tagReview) { article in
            ArticleTagReview(article: article, store: store, config: config, text: text, onSave: true) { committed in
                if let committed { acceptSave(committed) }
                tagReview = nil
            }
        }
        .alert(text(.insertLink), isPresented: $editingLink) {
            TextField("https://", text: $link)
            Button(text(.cancel), role: .cancel) {}
            Button(text(.apply)) {
                do { try controller.setLink(link, in: linkRange) }
                catch { issue = text.error(error) }
            }
        } message: { Text(text(.linkHelp)) }
        .alert(text(.discardArticle), isPresented: $showDiscard) {
            Button(text(.cancel), role: .cancel) {}
            Button(text(.discard), role: .destructive) { dismiss() }
        }
        .alert(text(.operationFailed), isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button(text(.close)) { issue = nil }
        } message: { Text(issue ?? "") }
        .fileExporter(isPresented: $exporting, document: pdf, contentType: .pdf,
                      defaultFilename: text(.article)) { result in
            pdf = nil
            if case .failure = result { issue = text(.pdfFailed) }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 9) {
            styleButton(.bold, icon: "bold", property: \.bold)
            styleButton(.italic, icon: "italic", property: \.italic)
            styleButton(.underline, icon: "underline", property: \.underline)
            Menu {
                ForEach([10, 12, config.editorial.defaultFontSize, 18, 24, 32, 48].uniqued(), id: \.self) { size in
                    Button(size.formatted()) { controller.formatSelection { $0.fontSize = size } }
                }
            } label: { Text((selection.style.fontSize ?? config.editorial.defaultFontSize).formatted()) }
            .fixedSize()
            .help(text(.fontSize))
            Menu {
                ForEach(StoryAlignment.allCases, id: \.self) { alignment in
                    Button(text.alignment(alignment)) { controller.formatParagraphs { $0.alignment = alignment } }
                }
            } label: { Image(systemName: "text.alignleft") }
            .fixedSize()
            .help(text(.alignment))
            icon(.insertLink, "link") {
                linkRange = controller.selection.range
                link = controller.selection.style.link ?? ""
                editingLink = true
            }.disabled(!selection.hasText)
            Menu {
                Button(text(.proofreadSelection)) { beginCorrection(selectedOnly: true) }.disabled(!selection.hasText)
                Button(text(.proofreadAll)) { beginCorrection(selectedOnly: false) }
                    .disabled(draft.story.plainText.allSatisfy(\.isWhitespace))
            } label: { Image(systemName: "text.badge.checkmark") }
                .fixedSize()
                .accessibilityLabel(text(.proofread))
                .help(text(.proofread))
            Spacer()
            Button { panel = .photos } label: { Label(text(.photos), systemImage: "photo.on.rectangle") }
                .disabled(photos.isEmpty)
            Button { panel = .sources } label: { Label(text(.articleSources), systemImage: "books.vertical") }
            Button { panel = .ai(currentRevision) } label: { Label(text(.draftWithAI), systemImage: "sparkles") }
        }
    }

    private func icon(_ key: EditorialKey, _ image: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: image) }
            .help(text(key)).accessibilityLabel(text(key))
    }

    private func styleButton(_ key: EditorialKey, icon image: String,
                             property: WritableKeyPath<StoryStyle, Bool>) -> some View {
        icon(key, image) {
            let value = !controller.selection.style[keyPath: property]
            controller.formatSelection { $0[keyPath: property] = value }
        }.foregroundStyle(selection.style[keyPath: property] ? Color.accentColor : Color.primary)
    }

    private var canvas: ArticleCanvasDraft {
        let images = draft.photos.compactMap { decorated($0.id, caption: $0.caption) }
        return ArticleCanvasDraft(title: draft.title, story: draft.story, images: images)
    }

    private var printCatalog: PrintDataCatalog {
        PrintDataCatalog(attempt: entry.attempt, locale: text.language.locale)
    }

    private func decorated(_ id: UUID, caption: String) -> StoryPhoto? {
        var photo = displayPhotos[id]
        photo?.caption = caption
        return photo
    }

    @ViewBuilder private func makePanel(_ panel: Panel) -> some View {
        switch panel {
        case .photos:
            ArticlePhotoPanel(photos: photos, placed: draft.photos, story: draft.story, text: text) {
                id, caption, placement, action in
                guard let photo = decorated(id, caption: caption) else { return }
                if action == .add { controller.insertImage(photo, at: controller.selection.range.location) }
                if action == .move { controller.moveImage(photo, to: controller.selection.range.location) }
                if action == .change { controller.updateImage(photo) }
                controller.setPlacement(placement, of: photo)
            }
        case .sources:
            ArticleSourcesPanel(sources: $draft.sources, text: text)
        case let .ai(revision):
            ArticleAIPanel(job: .draft(entry, revision.article), config: config, text: text) { result in
                guard case let .draft(proposal) = result else { throw DraftAIError.invalidDraft }
                try checkRevision(revision)
                guard try store.contents().attempts.first(where: { $0.id == entry.id }) == entry.attempt else {
                    throw ArticleError.staleRevision
                }
                var replacement = draft
                replacement.title = proposal.title
                replacement.story = draft.story.replacingProse(with: proposal.story)
                try validate(replacement)
                draft = replacement
                controller.replaceDocument(canvas)
            }
        case let .correction(snapshot, selectedOnly, revision):
            ArticleAIPanel(job: .correction(snapshot.fragments, selectedOnly: selectedOnly),
                           config: config, text: text) { result in
                guard case let .correction(revised) = result else { throw DraftAIError.invalidDraft }
                try checkRevision(revision)
                try controller.applyCorrection(revised, to: snapshot)
            }
        case let .preview(document):
            VStack(spacing: 0) {
                HStack {
                    Text(text(.preview)).font(.headline)
                    Spacer()
                    Button(text(.close)) { self.panel = nil }
                        .keyboardShortcut(.cancelAction)
                }.padding()
                ArticlePDFView(bytes: document.bytes) { url in
                    do {
                        try aiPreferences.onlineAccess.check()
                        if let url = StoryWebLink.url(url.absoluteString) { NSWorkspace.shared.open(url) }
                    } catch { issue = text.onlineDisabled }
                }
            }.frame(minWidth: 720, minHeight: 610)
        }
    }

    private var currentRevision: DraftRevision { DraftRevision(article: draft, token: editToken) }

    private func beginCorrection(selectedOnly: Bool) {
        guard let snapshot = controller.correction(selectedOnly: selectedOnly) else {
            issue = text(.noEditableText)
            return
        }
        panel = .correction(snapshot, selectedOnly: selectedOnly, revision: currentRevision)
    }

    private func checkRevision(_ revision: DraftRevision) throws {
        guard revision.token == editToken, revision.article == draft,
              try store.article(for: entry.id)?.revision == storedRevision else { throw ArticleError.staleRevision }
    }

    private var tagSummary: some View {
        HStack {
            if draft.story.manualTags.isEmpty, let generated = draft.generatedTags, !generated.isEmpty {
                Text(generated.map { "#" + $0 }.joined(separator: "  "))
                    .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                Button {
                    draft.generatedTags = nil
                } label: {
                    Image(systemName: "xmark.circle")
                }
                .buttonStyle(.borderless)
                .help(text.local("Rimuovi i tag suggeriti", "Remove suggested tags"))
                .accessibilityLabel(text.local("Rimuovi i tag suggeriti", "Remove suggested tags"))
            } else if draft.tags.isEmpty {
                Text(text.local("Digita #parola nel testo per aggiungere un tag.",
                                "Type #word in the text to add a tag."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal)
        .padding(.bottom, 6)
    }

    private func load() {
        do {
            if let article = try store.article(for: entry.id) {
                draft = article
                saved = article
                storedRevision = article.revision
            }
            photos = try store.photos(for: entry.id)
            displayPhotos = try Dictionary(uniqueKeysWithValues: photos.map { photo in
                guard let image = photo.thumbnail(maxSize: config.imageLimits.maxSide),
                      let display = NSBitmapImageRep(cgImage: image).representation(using: .jpeg,
                                                                                   properties: [.compressionFactor: 0.88])
                else { throw ArchiveError.invalidPhoto }
                return (photo.id, StoryPhoto(id: photo.id, data: display))
            })
            loaded = true
        } catch { issue = text.error(error) }
    }

    private func validate(_ article: Article) throws {
        try article.validate(attemptPhotoIDs: Set(photos.map(\.id)), limits: config.editorial)
    }

    private func save() {
        do {
            var pending = draft
            if !pending.story.manualTags.isEmpty { pending.generatedTags = nil }
            let committed = try store.saveArticle(pending, previousRevision: storedRevision)
            acceptSave(committed)
            if committed.tags.isEmpty, aiPreferences.automaticallyTags { tagReview = committed }
        } catch { issue = text.error(error) }
    }

    private func acceptSave(_ article: Article) {
        storedRevision = article.revision
        draft = article
        saved = article
    }

    private func close() {
        if draft == saved { dismiss() } else { showDiscard = true }
    }

    private func makePDF(preview: Bool) {
        do {
            try validate(draft)
            let sheet = printCatalog.sheet(for: printData)
            let document = ArticlePDF(bytes: try StoryPrintDocument.pdf(for: canvas, sheet: sheet,
                                                                         limits: config.editorial,
                                                                         locale: text.language.locale))
            if preview {
                panel = .preview(document)
            } else {
                pdf = document
                exporting = true
            }
        } catch { issue = text.error(error) }
    }
}

private struct ArticleTextView: NSViewRepresentable {
    let controller: StoryTextController
    let draft: ArticleCanvasDraft
    let label: String
    let changed: (StoryDocument, [StoryPhoto]) -> Void
    let selected: (StorySelection) -> Void

    func makeNSView(context: Context) -> NSScrollView {
        controller.changed = changed
        controller.selectionChanged = selected
        return controller.makeView(draft: draft, editable: true, label: label)
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        controller.changed = changed
        controller.selectionChanged = selected
        controller.setEditable(true, label: label)
    }
}

private struct ArticlePDFView: NSViewRepresentable {
    let bytes: Data
    let openLink: (URL) -> Void

    func makeCoordinator() -> LinkDelegate { LinkDelegate(openLink: openLink) }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.document = PDFDocument(data: bytes)
        view.delegate = context.coordinator
        view.autoScales = true
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {}

    final class LinkDelegate: NSObject, PDFViewDelegate {
        let openLink: (URL) -> Void

        init(openLink: @escaping (URL) -> Void) { self.openLink = openLink }

        func pdfViewWillClick(onLink sender: PDFView, with url: URL) { openLink(url) }
    }
}

private struct ArticlePDF: FileDocument {
    static let readableContentTypes: [UTType] = [.pdf]
    let bytes: Data

    init(bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw ArticleError.exportFailed }
        self.init(bytes: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> Self {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}
