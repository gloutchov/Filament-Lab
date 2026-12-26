import SwiftUI
import UniformTypeIdentifiers
import FilamentLabCore
import FilamentLabStorage
import FilamentLabImport

struct EntrySheet: Identifiable {
    let id = UUID()
    let modelID: UUID?
    var model: PrintModel?
    var attempt: PrintAttempt?
    var photos: [PrintPhoto] = []
}

struct AttemptEditor: View {
    private let entry: EntrySheet
    private let models: [PrintModel]
    private let text: InterfaceText
    private let configuration: Configuration
    private let stage: URL
    private let save: (PrintModel, PrintAttempt, [PrintPhoto], [AttachmentDraft]) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selectedModel: UUID?
    @State private var draftModel = PrintModel()
    @State private var attempt: PrintAttempt
    @State private var measurements: [Measurement: String]
    @State private var knownDate: Bool
    @State private var chosenDate: Date
    @State private var photos: [PrintPhoto]
    @State private var importer: AttachmentImportState
    @State private var choosingPhotos = false
    @State private var loadingPhotos = false
    @State private var photoTask: Task<Void, Never>?
    @State private var issue: Error?

    init(entry: EntrySheet, models: [PrintModel], text: InterfaceText, configuration: Configuration,
         stage: URL, save: @escaping (PrintModel, PrintAttempt, [PrintPhoto], [AttachmentDraft]) throws -> Void) {
        self.entry = entry
        self.models = models
        self.text = text
        self.configuration = configuration
        self.stage = stage
        self.save = save
        let draft = entry.attempt ?? PrintAttempt(modelID: UUID())
        _attempt = State(initialValue: draft)
        _selectedModel = State(initialValue: entry.modelID)
        _knownDate = State(initialValue: draft.date != nil || entry.attempt == nil)
        _chosenDate = State(initialValue: draft.date ?? .now)
        _photos = State(initialValue: entry.photos)
        _importer = State(initialValue: AttachmentImportState(existing: draft.attachments ?? []))
        _measurements = State(initialValue: Dictionary(uniqueKeysWithValues: Measurement.allCases.compactMap { key in
            draft[keyPath: key.property].map {
                (key, $0.formatted(.number.precision(.fractionLength(0...8)).locale(text.language.locale)))
            }
        }))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "square.and.pencil").foregroundStyle(Color.accentColor)
                Text(entry.attempt == nil ? text(.newPrint) :
                        text(.editAttempt)).font(.title2.bold())
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            Divider()
            Form {
                modelSection
                attemptSection
                settingsSection
                photoSection
                AttachmentEditor(state: importer, text: text, stage: stage, limits: configuration.imports)
                Section(text(.observations)) {
                    TextField(text(.attemptNotes), text: $attempt.notes, axis: .vertical)
                        .lineLimit(3...7)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if let issue {
                    Text(text.error(issue)).font(.caption).foregroundStyle(.red)
                        .accessibilityLabel(text.error(issue))
                }
                Spacer()
                Button(text(.cancel), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(text(.save), action: persist)
                    .keyboardShortcut(.defaultAction)
                    .disabled(loadingPhotos || importer.busy || importer.needsConfirmation || (selectedModel == nil && draftModel.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
            .padding(16)
        }
        .frame(minWidth: 560, idealWidth: 640, minHeight: 470, idealHeight: 650)
        .fileImporter(isPresented: $choosingPhotos, allowedContentTypes: [.jpeg, .png, .heic, .heif, .tiff],
                      allowsMultipleSelection: true, onCompletion: importPhotos)
        .onDisappear { photoTask?.cancel(); importer.cancel() }
        .environment(\.locale, text.language.locale)
    }

    private var modelSection: some View {
        Section(text(.model)) {
            if let model = entry.model {
                LabeledContent(text(.model), value: model.title)
            } else {
                if !models.isEmpty {
                    Picker(text(.model), selection: $selectedModel) {
                        Text(text(.createAModel)).tag(nil as UUID?)
                        ForEach(models) { model in Text(model.title).tag(Optional(model.id)) }
                    }
                }
                if selectedModel == nil {
                    ModelFields(model: $draftModel, text: text)
                }
            }
        }
    }

    private var attemptSection: some View {
        Section(text(.printAttempt)) {
            Toggle(text(.knownDate), isOn: $knownDate)
            if knownDate {
                DatePicker(text(.date), selection: $chosenDate, displayedComponents: .date)
            }
            TextField(text(.printer), text: $attempt.printer)
            TextField(text(.material), text: $attempt.material)
            TextField(text(.filamentMaker), text: $attempt.filamentMaker)
            TextField(text(.color), text: $attempt.filamentColor)
            Picker(text(.outcome), selection: $attempt.outcome) {
                ForEach(PrintOutcome.allCases) { value in Text(text.outcome(value)).tag(value) }
            }
        }
    }

    private var settingsSection: some View {
        Section(text(.manuallyEnteredSettings)) {
            ForEach(Measurement.allCases) { measurement in
                TextField(text(measurement.label), text: Binding(
                    get: { measurements[measurement] ?? "" },
                    set: { measurements[measurement] = $0 }
                ))
            }
            TextField(text(.currency), text: $attempt.currency)
            Picker(text(.supports), selection: $attempt.supports) {
                Text(text(.unknownSupports)).tag(nil as Bool?)
                Text(text(.yes)).tag(Optional(true))
                Text(text(.no)).tag(Optional(false))
            }
        }
    }

    private var photoSection: some View {
        Section(text(.photos)) {
            ForEach(photos) { photo in
                HStack {
                    PhotoThumbnail(photo: photo, side: 46)
                    Text(text(.photo) + " \((photos.firstIndex(where: { $0.id == photo.id }) ?? 0) + 1)")
                    Spacer()
                    Button(role: .destructive) { photos.removeAll { $0.id == photo.id } } label: {
                        Label(text(.removePhoto), systemImage: "minus.circle")
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                }
            }
            Button { choosingPhotos = true } label: {
                Label(text(.addPhotos), systemImage: "photo.badge.plus")
            }
            .disabled(loadingPhotos || photos.count >= configuration.photosPerAttempt)
            if loadingPhotos { ProgressView().controlSize(.small) }
        }
    }

    private func persist() {
        do {
            let model = entry.model ?? models.first(where: { $0.id == selectedModel }) ?? draftModel
            var value = attempt
            value.modelID = model.id
            value.date = knownDate ? Calendar.current.startOfDay(for: chosenDate) : nil
            let format = FloatingPointFormatStyle<Double>.number.locale(text.language.locale)
            for key in Measurement.allCases {
                let input = measurements[key, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
                if input.isEmpty {
                    value[keyPath: key.property] = nil
                } else {
                    guard let number = try? format.parseStrategy.parse(input) else { throw ArchiveError.invalidEntry }
                    value[keyPath: key.property] = number
                }
            }
            try save(model, value, photos, importer.drafts)
            dismiss()
        } catch { issue = error }
    }

    private func importPhotos(_ result: Result<[URL], Error>) {
        do {
            let urls = try result.get()
            guard urls.count <= configuration.photosPerAttempt - photos.count else { throw ArchiveError.tooLarge }
            let configuration = configuration
            loadingPhotos = true
            photoTask = Task {
                defer { loadingPhotos = false }
                do {
                    let loaded = try await withThrowingTaskGroup(of: [PrintPhoto].self) { group in
                        group.addTask {
                            try urls.map {
                                try Task.checkCancellation()
                                return try PrintPhoto.read($0, configuration: configuration)
                            }
                        }
                        return try await group.next() ?? []
                    }
                    if !Task.isCancelled {
                        photos.append(contentsOf: loaded)
                        issue = nil
                    }
                } catch {
                    if !Task.isCancelled { issue = error }
                }
            }
        } catch { issue = error }
    }
}
