import SwiftUI
import FilamentLabCore
import FilamentLabStorage

struct AttemptJump: Equatable {
    let attemptID: UUID
    let token = UUID()
}

struct ModelDetail: View {
    let model: PrintModel
    let attempts: [PrintAttempt]
    let library: LibraryState
    let text: InterfaceText
    let jump: AttemptJump?
    let compare: () -> Void
    let add: () -> Void
    let editModel: () -> Void
    let deleteModel: () -> Void
    let editArticle: (PrintAttempt) -> Void
    let editAttempt: (PrintAttempt) -> Void

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    heading
                    metadata
                    Divider()
                    HStack {
                        Text(text(.printAttempts)).font(.headline)
                        Spacer()
                        Button(action: compare) {
                            Label(text.comparison(.open), systemImage: "rectangle.split.3x1")
                        }
                    }
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if attempts.isEmpty {
                            Text(text(.noAttemptsInThisView))
                                .foregroundStyle(.secondary)
                        }
                        ForEach(attempts) { value in
                            VStack(spacing: 0) {
                                AttemptRow(attempt: value, library: library, text: text, jump: jump,
                                           edit: { editAttempt(value) }, article: { editArticle(value) })
                                Divider()
                            }
                            .id(value.id)
                        }
                    }
                }
                .frame(maxWidth: 900, alignment: .leading)
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: jump, initial: true) {
                guard let id = jump?.attemptID, attempts.contains(where: { $0.id == id }) else { return }
                reader.scrollTo(id, anchor: .top)
            }
        }
    }

    private var heading: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: "cube").font(.title3).foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text(model.title).font(.largeTitle.bold()).textSelection(.enabled)
                if !model.subject.isEmpty { Text(model.subject).foregroundStyle(.secondary) }
                if model.archived {
                    Label(text(.archived), systemImage: "archivebox")
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if !model.archived {
                Button(action: add) { Label(text(.addAttempt), systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
            }
            Menu {
                Button(text(.editModelAction), action: editModel)
                Button(model.archived ? text(.restoreModel) :
                                        text(.archiveModel)) {
                    library.archive(model, to: !model.archived)
                }
                Divider()
                Button(text(.deleteModelAction), role: .destructive, action: deleteModel)
            } label: { Label(text(.modelActions), systemImage: "ellipsis.circle") }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 6) {
            field(.creator, model.creator)
            field(.source, model.source)
            field(.license, model.license)
            field(.tags, model.tags)
            if !model.notes.isEmpty { Text(model.notes).textSelection(.enabled) }
        }
    }

    @ViewBuilder private func field(_ title: InterfaceKey, _ value: String) -> some View {
        if !value.isEmpty {
            LabeledContent(text(title)) { Text(value).textSelection(.enabled) }
        }
    }
}

private struct AttemptRow: View {
    let attempt: PrintAttempt
    let library: LibraryState
    let text: InterfaceText
    let jump: AttemptJump?
    let edit: () -> Void
    let article: () -> Void
    @State private var expanded = false
    @State private var photos: [PrintPhoto] = []
    @State private var pendingDeletion: AttemptDeletion?
    @State private var confirmingDeletion = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) {
                field(.material, withSource(attempt.material, field: .attemptText(.material)))
                field(.filamentMaker, attempt.filamentMaker)
                field(.color, withSource(attempt.filamentColor, field: .attemptText(.color)))
                ForEach(Measurement.allCases) { key in
                    if let number = attempt[keyPath: key.property] {
                        let amount = number.formatted(.number.locale(text.language.locale))
                        let value = key == .cost ? [amount, attempt.currency].joined(separator: " ") : amount
                        field(key.label, withSource(value, field: .measurement(key)))
                    }
                }
                if let support = attempt.supports {
                    field(.supports, withSource(support ? text(.yes) : text(.no), field: .supports))
                }
                if !attempt.notes.isEmpty { Text(attempt.notes).textSelection(.enabled) }
                AttachmentDetails(attachments: attempt.attachments ?? [], attemptID: attempt.id, store: library.store, text: text)
                if !photos.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(photos) { photo in
                                VStack(alignment: .trailing, spacing: 4) {
                                    PhotoThumbnail(photo: photo, side: 125)
                                    if let store = library.store {
                                        OriginalDownloadButton(original: .photo(photo.id), attemptID: attempt.id,
                                                               store: store, text: text, iconOnly: true)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.top, 5)
            .padding(.bottom, 8)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(attempt.printer.isEmpty ? text(.unknownPrinter) :
                            withSource(attempt.printer, field: .attemptText(.printer)))
                        .font(.headline)
                    Text(withSource(text.printDate(attempt.date), field: .date))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if attempt.archived {
                    Image(systemName: "archivebox").accessibilityLabel(text(.archived))
                }
                Text(text.outcome(attempt.outcome))
                    .font(.callout.weight(.medium))
                    .foregroundStyle(attempt.outcome == .failed ? Color.red : Color.secondary)
                Button(text(.article), action: article)
                Menu {
                    Button(text(.editAttemptAction), action: edit)
                    Button(attempt.archived ? text(.restoreAttempt) :
                                              text(.archiveAttempt)) {
                        library.archive(attempt, to: !attempt.archived)
                    }
                    Divider()
                    Button(text(.deleteAttemptAction), role: .destructive, action: requestDeletion)
                } label: { Label(text(.attemptActions), systemImage: "ellipsis") }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
        .onChange(of: jump, initial: true) {
            if jump?.attemptID == attempt.id { expanded = true }
        }
        .onChange(of: expanded) { _, show in
            if show { loadPhotos() } else { photos = [] }
        }
        .onChange(of: library.revision) {
            if expanded { loadPhotos() }
        }
        .alert(text(.deleteAttemptTitle), isPresented: $confirmingDeletion, presenting: pendingDeletion) { deletion in
            Button(text(.cancel), role: .cancel) { pendingDeletion = nil }
            Button(text(.deleteAttempt), role: .destructive) {
                library.deleteAttempt(deletion)
                pendingDeletion = nil
            }
        } message: { deletion in
            let printer = deletion.attempt.printer.isEmpty ? text(.unknownPrinter) : deletion.attempt.printer
            Text(printer + " · " + text.printDate(deletion.attempt.date) + "\n\n" + text(.deleteAttemptMessage))
            if deletion.isInComparisonNote { Text(text.comparison(.detachNote)) }
        }
        .padding(.vertical, 11)
    }

    private func withSource(_ value: String, field: PrintParameter) -> String {
        guard let source = attempt.importedSettings?[field] else { return value }
        return value + " (" + text.importedSetting(source) + ")"
    }

    private func loadPhotos() {
        library.record { photos = try library.store?.photos(for: attempt.id) ?? [] }
    }

    private func requestDeletion() {
        library.record {
            guard let store = library.store else { throw ArchiveError.unavailable }
            pendingDeletion = try store.prepareAttemptDeletion(attempt.id)
            confirmingDeletion = true
        }
    }

    @ViewBuilder private func field(_ title: InterfaceKey, _ value: String) -> some View {
        if !value.isEmpty { LabeledContent(text(title), value: value) }
    }
}

struct PhotoThumbnail: View {
    let photo: PrintPhoto
    let side: CGFloat

    var body: some View {
        Group {
            if let image = photo.thumbnail(maxSize: Int(side * 2)) {
                Image(decorative: image, scale: 1)
                    .resizable().scaledToFit()
            } else {
                Image(systemName: "photo").foregroundStyle(.secondary)
            }
        }
        .frame(width: side, height: side)
        .background(.quaternary.opacity(0.35), in: .rect(cornerRadius: 6))
    }
}
