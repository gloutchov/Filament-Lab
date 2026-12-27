import SwiftUI
import FilamentLabCore
import FilamentLabStorage
import FilamentLabPublishing

struct BlogView: View {
    let text: InterfaceText
    @State private var workspace: BlogWorkspace
    @State private var focused: UUID?
    @State private var busy = false
    @State private var issue: String?
    @State private var pages = false
    @State private var exporting = false
    @State private var site: BlogSiteFile?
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
                Button(text(.close)) { dismiss() }.keyboardShortcut(.cancelAction)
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
        .frame(minWidth: 780, idealWidth: 1040, minHeight: 575, idealHeight: 730)
        .interactiveDismissDisabled(busy)
        .onAppear {
            do {
                try workspace.load()
                focused = workspace.drafts.first?.id
            } catch { issue = text.error(error) }
        }
        .sheet(isPresented: $pages) { BlogPagesView(workspace: workspace, text: text) }
        .fileExporter(isPresented: $exporting, document: site, contentType: .folder,
                      defaultFilename: "Filament-Lab-Blog") { result in
            site = nil
            do { _ = try result.get(); exported = true }
            catch {
                if (error as? CocoaError)?.code != .userCancelled { issue = text.blogError(error) }
            }
        }
        .alert(text(.operationFailed), isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button(text(.close)) { issue = nil }
        } message: { Text(issue ?? "") }
    }

    private var composition: some View {
        VSplitView {
            if workspace.drafts.isEmpty {
                ContentUnavailableView(text.blog(.noArticles), systemImage: "doc.text")
                    .frame(minHeight: 140)
            } else {
                List(selection: $focused) {
                    Section(text.blog(.articles)) {
                        ForEach(workspace.drafts) { draft in
                            Toggle(draft.article.title, isOn: Binding(
                                get: { workspace.choices[draft.id] != nil },
                                set: { include in
                                    workspace.choices[draft.id] = include ? BlogSelection() : nil
                                    focused = draft.id
                                    exported = false
                                }
                            ))
                            .toggleStyle(.checkbox)
                            .tag(draft.id)
                        }
                    }
                }
                .frame(minHeight: 140)
            }

            ScrollView {
                if let draft = workspace.drafts.first(where: { $0.id == focused }),
                   let selection = workspace.choices[draft.id] {
                    options(draft, selection: selection)
                        .padding()
                } else {
                    Text(text.blog(.selectArticle)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding()
                }
            }
            .frame(minHeight: 180)
        }
    }

    private func options(_ draft: BlogWorkspace.Draft, selection: BlogSelection) -> some View {
        let catalog = BlogCatalog(attempt: draft.attempt, locale: text.language.locale)
        return VStack(alignment: .leading, spacing: 10) {
            Text(draft.article.title).font(.headline)
            if !draft.article.photos.isEmpty {
                DisclosureGroup(text.blog(.photos)) {
                    ForEach(Array(draft.article.photos.enumerated()), id: \.element.id) { index, photo in
                        Toggle(photo.caption.isEmpty ? "\(text.blog(.photo)) \(index + 1)" : photo.caption,
                               isOn: option(draft.id, get: { !$0.excludedPhotos.contains(photo.id) }) {
                            if $1 { $0.excludedPhotos.remove(photo.id) } else { $0.excludedPhotos.insert(photo.id) }
                        })
                    }
                }
            }
            Toggle(text(.includePrintData), isOn: option(draft.id, \.includePrintData))
            if selection.includePrintData {
                Toggle(text(.includeEmptyFields), isOn: option(draft.id, \.includeEmpty))
                Toggle(text.blog(.moreReadings), isOn: option(draft.id, \.showReadings))
                Divider()
                ForEach(catalog.visible(for: selection)) { row in
                    Toggle(isOn: option(draft.id, get: { $0.fields.contains(row.id) }) {
                        if $1 { $0.fields.insert(row.id) } else { $0.fields.remove(row.id) }
                    }) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.label)
                            Text(row.value).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .toggleStyle(.checkbox)
    }

    private func option(_ id: UUID, _ key: WritableKeyPath<BlogSelection, Bool>) -> Binding<Bool> {
        option(id, get: { $0[keyPath: key] }, set: { $0[keyPath: key] = $1 })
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
        if busy { ProgressView(text.blog(.buildingPreview)) }
        else if let edition = workspace.edition { BlogPreview(edition: edition) }
        else {
            ContentUnavailableView(text.blog(.preview), systemImage: "globe",
                                   description: Text(text.blog(.previewHint)))
        }
    }

    private var controls: some View {
        HStack {
            if exported { Label(text.blog(.exported), systemImage: "checkmark.circle") }
            Spacer()
            Button(text.blog(.preview)) {
                busy = true
                exported = false
                Task {
                    defer { busy = false }
                    do { try await workspace.render(text: text) }
                    catch { issue = text.blogError(error) }
                }
            }
            .disabled(workspace.choices.isEmpty || busy)
            Button(text.blog(.export)) {
                do {
                    site = BlogSiteFile(edition: try workspace.currentEdition(text: text))
                    exporting = true
                } catch { issue = text.blogError(error) }
            }.disabled(workspace.edition == nil || busy)
            Button(text.blog(.pages)) { pages = true }.disabled(busy)
        }
    }
}
