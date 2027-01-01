import SwiftUI
import FilamentLabCore
import FilamentLabStorage
import FilamentLabPublishing

struct BlogView: View {
    let text: InterfaceText
    @State private var workspace: BlogWorkspace
    private enum Year: Hashable {
        case all, dated(Int), unknown
    }

    private var preferences = BlogPreferences()
    @State private var year: Year = .all
    @State private var focused: UUID?
    @State private var busy = false
    @State private var issue: String?
    @State private var pages = false
    @State private var operation: Task<Void, Never>?
    @State private var progress: (done: Int, total: Int)?
    @State private var exporting = false
    @State private var exported = false
    @Environment(\.dismiss) private var dismiss

    init(store: PrintStore, config: Configuration, text: InterfaceText) {
        self.text = text
        _workspace = State(initialValue: BlogWorkspace(store: store, limits: config.blogLimits))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(text.blog(.blog)).font(.title2.bold())
                Spacer()
                Button(text(.close)) { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
            }
            .padding()
            Divider()
            HSplitView {
                composition.frame(minWidth: 270, idealWidth: 335, maxWidth: 410)
                    .disabled(busy)
                preview.frame(minWidth: 390, maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            controls.padding()
        }
        .frame(minWidth: ResizableBlogSheet.minimum.width, idealWidth: 1040, maxWidth: .infinity,
               minHeight: ResizableBlogSheet.minimum.height, idealHeight: 730, maxHeight: .infinity)
        .background(ResizableBlogSheet())
        .interactiveDismissDisabled(busy)
        .onAppear {
            do {
                try workspace.load()
                focused = workspace.drafts.first?.id
            } catch { issue = text.error(error) }
        }
        .onChange(of: preferences.editionOptions) { _, _ in workspace.invalidate() }
        .onChange(of: text.language) { _, _ in workspace.invalidate() }
        .onChange(of: year) { _, _ in
            if !visibleDrafts.contains(where: { $0.id == focused }) { focused = visibleDrafts.first?.id }
        }
        .sheet(isPresented: $pages) { BlogPagesView(workspace: workspace, text: text) }
        .onDisappear { operation?.cancel() }
        .alert(text(.operationFailed), isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button(text(.close)) { issue = nil }
        } message: { Text(issue ?? "") }
    }

    private var visibleDrafts: [BlogPost] {
        switch year {
        case .all: workspace.drafts
        case let .dated(value): workspace.drafts.filter { $0.year == value }
        case .unknown: workspace.drafts.filter { $0.year == nil }
        }
    }

    private var availableYears: [Int] { Set(workspace.drafts.compactMap(\.year)).sorted(by: >) }

    private var composition: some View {
        VSplitView {
            if workspace.drafts.isEmpty {
                ContentUnavailableView(text.blog(.noArticles), systemImage: "doc.text")
                    .frame(minHeight: 140)
            } else {
                VStack(spacing: 0) {
                    Picker(text.blog(.year), selection: $year) {
                        Text(text.blog(.allYears)).tag(Year.all)
                        ForEach(availableYears, id: \.self) { value in
                            Text(String(value)).tag(Year.dated(value))
                        }
                        if workspace.drafts.contains(where: { $0.year == nil }) {
                            Text(text.blog(.undated)).tag(Year.unknown)
                        }
                    }.padding([.horizontal, .top])
                    Toggle(text.blog(.selectAll), isOn: Binding(
                        get: { !visibleDrafts.isEmpty && visibleDrafts.allSatisfy { workspace.choices[$0.id] != nil } },
                        set: { select in
                            workspace.select(visibleDrafts.map(\.id), include: select)
                            exported = false
                        }
                    ))
                    .toggleStyle(.checkbox)
                    .frame(maxWidth: .infinity, alignment: .leading).padding()
                    Toggle(isOn: Binding(
                        get: { workspace.batchPrintData },
                        set: { include in
                            workspace.setBatchPrintData(include)
                            exported = false
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(text.local("Dati di stampa per tutti i post", "Print data for all posts"))
                            Text(text.local("Applica ai post selezionati e alle nuove selezioni. Puoi poi escludere singoli campi o post.",
                                            "Applies to selected posts and new selections. You can then exclude individual fields or posts."))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.horizontal, .bottom])
                    List(selection: $focused) {
                        ForEach(visibleDrafts) { draft in
                            Toggle(draft.article.title, isOn: Binding(
                                get: { workspace.choices[draft.id] != nil },
                                set: { include in
                                    workspace.select([draft.id], include: include)
                                    focused = draft.id
                                    exported = false
                                }
                            ))
                            .toggleStyle(.checkbox)
                            .tag(draft.id)
                        }
                    }
                }
                .frame(minHeight: 190)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if workspace.canIncludePrevious {
                        @Bindable var workspace = workspace
                        Toggle(isOn: $workspace.includePrevious) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(text.local("Includi vecchi tentativi", "Include previous attempts"))
                                Text(text.local(
                                    "Per ogni modello selezionato, pubblica gli articoli salvati e collegali dal più recente. La scheda tecnica segue le opzioni dell’articolo selezionato.",
                                    "For each selected model, publish saved articles and link to them from the newest one. The technical sheet follows the selected article’s options."
                                )).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                    if workspace.canIncludeOmissions {
                        @Bindable var workspace = workspace
                        Toggle(isOn: $workspace.includeOmissions) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(text.blog(.includeOmissions))
                                Text(text.blog(.omissionsHint)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                        Divider()
                    }
                    if let draft = visibleDrafts.first(where: { $0.id == focused }),
                       let selection = workspace.choices[draft.id] {
                        options(draft, selection: selection)
                    } else {
                        Text(text.blog(.selectArticle)).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding()
            }
            .frame(minHeight: 180)
        }
    }

    private func options(_ draft: BlogPost, selection: BlogSelection) -> some View {
        let catalog = BlogCatalog(attempt: draft.attempt, locale: text.language.locale)
        return VStack(alignment: .leading, spacing: 10) {
            Text(draft.article.title).font(.headline)
            Toggle(text(.includePrintData), isOn: option(draft.id, \.includePrintData))
            if selection.includePrintData {
                Toggle(text(.includeEmptyFields), isOn: option(draft.id, \.includeEmpty, using: catalog))
                Toggle(text.blog(.moreReadings), isOn: option(draft.id, \.showReadings, using: catalog))
                Divider()
                ForEach(BlogCatalog.Group.allCases, id: \.self) { group in
                    let rows = catalog.visible(for: selection).filter { $0.group == group }
                    if !rows.isEmpty {
                        Text(group.label(locale: text.language.locale)).font(.subheadline.bold())
                        ForEach(rows) { row in
                            Toggle(isOn: option(draft.id, get: { !$0.omittedFields.contains(row.id) }) {
                                if $1 { $0.omittedFields.remove(row.id) } else { $0.omittedFields.insert(row.id) }
                            }) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.label)
                                    Text(row.value).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .toggleStyle(.checkbox)
    }

    private func option(_ id: UUID, _ key: WritableKeyPath<BlogSelection, Bool>, using catalog: BlogCatalog) -> Binding<Bool> {
        option(id, get: { $0[keyPath: key] }) { selection, value in
            let previous = Set(catalog.visible(for: selection).map(\.id))
            selection[keyPath: key] = value
            if value {
                selection.omittedFields.subtract(Set(catalog.visible(for: selection).map(\.id)).subtracting(previous))
            }
        }
    }

    private func option(_ id: UUID, _ key: WritableKeyPath<BlogSelection, Bool>) -> Binding<Bool> {
        option(id, get: { $0[keyPath: key] }) { selection, value in
            selection[keyPath: key] = value
            if value { selection.omittedFields.removeAll() }
        }
    }

    private func option(_ id: UUID, get: @escaping (BlogSelection) -> Bool,
                        set: @escaping (inout BlogSelection, Bool) -> Void) -> Binding<Bool> {
        Binding(get: { get(workspace.choices[id] ?? BlogSelection()) }, set: { newValue in
            guard var selection = workspace.choices[id] else { return }
            set(&selection, newValue)
            workspace.choices[id] = selection
            exported = false
        })
    }

    @ViewBuilder private var preview: some View {
        if busy {
            let label = text.blog(exporting ? .exporting : .buildingPreview)
            if let progress {
                ProgressView(value: Double(progress.done), total: Double(progress.total)) {
                    Text(label)
                } currentValueLabel: {
                    Text("\(progress.done) / \(progress.total)")
                }.frame(maxWidth: 280)
            } else {
                ProgressView(label)
            }
        } else if let edition = workspace.edition {
            BlogPreview(edition: edition)
        } else {
            ContentUnavailableView(text.blog(.preview), systemImage: "globe",
                                   description: Text(text.blog(.previewHint)))
        }
    }

    private var controls: some View {
        HStack {
            if exported { Label(text.blog(.exported), systemImage: "checkmark.circle") }
            Spacer()
            if busy { Button(text(.cancel)) { operation?.cancel() } }
            Button(text.blog(.preview)) {
                let languageText = text
                let options = preferences.editionOptions
                run {
                    try await workspace.render(text: languageText, options: options) { done, total in
                        await MainActor.run { progress = (done, total) }
                    }
                }
            }
            .disabled(workspace.choices.isEmpty || busy)
            Button(text.blog(.export)) { selectExportFolder() }
                .disabled(workspace.edition == nil || busy)
            Button(text.blog(.pages)) { pages = true }.disabled(busy)
        }
    }

    private func selectExportFolder() {
        let picker = NSOpenPanel()
        picker.canChooseFiles = false
        picker.canChooseDirectories = true
        picker.canCreateDirectories = true
        picker.prompt = text.blog(.export)
        picker.message = text.blog(.exportDestination)
        let name = NSTextField(string: "Filament-Lab-Blog")
        name.setAccessibilityLabel(text.blog(.exportName))
        name.widthAnchor.constraint(greaterThanOrEqualToConstant: 200).isActive = true
        let accessory = NSStackView(views: [NSTextField(labelWithString: text.blog(.exportName)), name])
        accessory.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        picker.accessoryView = accessory
        picker.isAccessoryViewDisclosed = true
        picker.begin { response in
            guard response == .OK, let parent = picker.url else { return }
            let folderName = name.stringValue
            exporting = true
            run {
                let edition = try workspace.currentEdition(text: text, options: preferences.editionOptions)
                let reserve = workspace.limits.diskReserveBytes
                let archive = workspace.store.blogStagingParent.resolvingSymlinksInPath()
                let task = Task.detached(priority: .userInitiated) {
                    let access = parent.startAccessingSecurityScopedResource()
                    defer { if access { parent.stopAccessingSecurityScopedResource() } }
                    let location = parent.resolvingSymlinksInPath()
                    guard !location.pathComponents.starts(with: archive.pathComponents) else { throw BlogError.workspace }
                    let folder = try BlogEdition.exportDestination(in: parent, named: folderName)
                    try await edition.export(to: folder, reserve: reserve) { done, total in
                        await MainActor.run { progress = (done, total) }
                    }
                }
                try await withTaskCancellationHandler(operation: { try await task.value }, onCancel: { task.cancel() })
                exported = true
            }
        }
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        busy = true
        exported = false
        progress = nil
        operation = Task {
            defer {
                busy = false
                exporting = false
                progress = nil
                operation = nil
            }
            do { try await action() }
            catch is CancellationError {}
            catch { issue = text.blogError(error) }
        }
    }
}

private struct ResizableBlogSheet: NSViewRepresentable {
    static let minimum = NSSize(width: 780, height: 575)

    func makeNSView(context: Context) -> NSView { SheetAnchor() }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class SheetAnchor: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let notifications = NotificationCenter.default
            notifications.removeObserver(self, name: NSWindow.willStartLiveResizeNotification, object: nil)
            guard let window else { return }
            notifications.addObserver(self, selector: #selector(applyMinimum),
                                      name: NSWindow.willStartLiveResizeNotification, object: window)
            // SwiftUI attaches the host to its sheet after mounting the content.
            DispatchQueue.main.async { [weak self] in
                guard let window = self?.window, window.sheetParent != nil else { return }
                window.styleMask.insert(.resizable)
                self?.applyMinimum()
            }
        }

        @objc private func applyMinimum() {
            guard let window, window.sheetParent != nil else { return }
            window.contentMinSize = minimum
        }
    }
}
