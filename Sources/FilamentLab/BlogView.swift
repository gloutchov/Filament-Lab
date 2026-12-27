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
        .onChange(of: preferences.authorURL) { _, _ in workspace.invalidate() }
        .onChange(of: text.language) { _, _ in workspace.invalidate() }
        .onChange(of: year) { _, _ in
            if !visibleDrafts.contains(where: { $0.id == focused }) { focused = visibleDrafts.first?.id }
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

    private var visibleDrafts: [BlogWorkspace.Draft] {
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
                            var choices = workspace.choices
                            for draft in visibleDrafts {
                                choices[draft.id] = select ? (choices[draft.id] ?? BlogSelection()) : nil
                            }
                            workspace.choices = choices
                            exported = false
                        }
                    ))
                    .toggleStyle(.checkbox)
                    .frame(maxWidth: .infinity, alignment: .leading).padding()
                    List(selection: $focused) {
                        ForEach(visibleDrafts) { draft in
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
                .frame(minHeight: 190)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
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

    private func options(_ draft: BlogWorkspace.Draft, selection: BlogSelection) -> some View {
        let catalog = BlogCatalog(attempt: draft.attempt, locale: text.language.locale)
        return VStack(alignment: .leading, spacing: 10) {
            Text(draft.article.title).font(.headline)
            Toggle(text(.includePrintData), isOn: option(draft.id, \.includePrintData))
            if selection.includePrintData {
                Toggle(text(.includeEmptyFields), isOn: option(draft.id, \.includeEmpty, using: catalog))
                Toggle(text.blog(.moreReadings), isOn: option(draft.id, \.showReadings, using: catalog))
                Divider()
                ForEach(catalog.visible(for: selection)) { row in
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
                    do { try await workspace.render(text: text, authorURL: preferences.authorURL) }
                    catch { issue = text.blogError(error) }
                }
            }
            .disabled(workspace.choices.isEmpty || busy)
            Button(text.blog(.export)) {
                do {
                    site = BlogSiteFile(edition: try workspace.currentEdition(text: text, authorURL: preferences.authorURL))
                    exporting = true
                } catch { issue = text.blogError(error) }
            }.disabled(workspace.edition == nil || busy)
            Button(text.blog(.pages)) { pages = true }.disabled(busy)
        }
    }
}
